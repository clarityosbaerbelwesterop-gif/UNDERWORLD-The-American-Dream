"""Run with UWP_PYTHON.

Set UW_FOOTWELL_ASSET_ROOT to check exported vehicle GLBs. Set UW_FOOTWELL_DIR
to the measure_footwell.gd dump to run the imported-cabin clearance checks.

UW_FOOTWELL_SABOTAGE=wall|slab|arch alters the production panel profiles.
The duplicate mode is tested through the vehicle generator by run_tests.sh.
"""
import json
import os
from pathlib import Path
import struct
import sys
import tempfile
import unittest

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from underworld_pipeline.vehicles.footwell import Box, cabin_pan, panels, shell_quads
from underworld_pipeline.vehicles.mesh_cleanup import duplicate_face_indices


# Pin the complete imported meshes used for this study. A changed vehicle or
# boot needs a new survey; a truncated file or a lower LOD must not pass.
BODY_TRIANGLES = {'Sedan': 3896, 'Police': 3896, 'Taxi_NY': 3896,
                  'Muscle': 3920, 'Pickup': 3992, 'Van': 3144}
INTERIOR_TRIANGLES = {
    'VH_Sedan_01': (1504, 742, 284),
    'VH_Police_01': (1504, 742, 284),
    'VH_Taxi_NY_01': (1504, 742, 284),
    'VH_Muscle_01': (1528, 754, 290),
    'VH_Pickup_01': (1392, 686, 262),
    'VH_Van_01': (1388, 684, 262),
}
PROFILE = {
    # |half width|, rear deck Y, back and front of the original full slab.
    'Sedan': (.83, .30, -1.36, .92), 'Police': (.83, .30, -1.36, .92), 'Taxi_NY': (.83, .30, -1.36, .92),
    'Muscle': (.85, .24, -1.42, .60), 'Pickup': (.88, .48, -.78, 1.15), 'Van': (.90, .40, -2.70, 2.0),
}
BOOT_TRIANGLES = 2400  # Both boots per pose.


def separation(triangles, box):
    """Conservative clearance in metres by the triangle/AABB separating axis test.

    Test box axes, then triangle normal and 9 edge cross products within 5 cm.
    A positive projection is a lower bound on Euclidean distance. Zero or a
    negative value indicates contact; it is not a measured penetration depth.
    """
    low, high = np.asarray(box, dtype=float)
    half = (high - low) * .5
    relative = triangles - (high + low) * .5
    gap = np.maximum(relative.min(axis=1) - half, -relative.max(axis=1) - half).max(axis=1)
    near = gap < .05
    if near.any():
        p = relative[near]
        edges = np.roll(p, -1, axis=1) - p
        normal = np.cross(edges[:, 0], edges[:, 1])[:, None, :]
        crosses = np.cross(edges[:, :, None, :], np.eye(3)).reshape(len(p), 9, 3)
        axes = np.concatenate((normal, crosses), axis=1)
        length = np.linalg.norm(axes, axis=2, keepdims=True)
        axes /= np.where(length > 1e-12, length, 1)
        dots = np.einsum('nac,nvc->nav', axes, p)
        r = np.abs(axes) @ half
        projected = np.maximum(dots.min(axis=2), -dots.max(axis=2)) - r
        projected[length[..., 0] <= 1e-12] = -np.inf
        gap[near] = np.maximum(gap[near], projected.max(axis=1))
    return float(gap.min())


def surface_at(triangles, point, axis, direction):
    """First shell coordinate on an axis ray from the cabin (barycentric cut)."""
    # Project onto the other two axes to find the triangles covering this point.
    other = [i for i in range(3) if i != axis]
    a, b, c = triangles.transpose(1, 0, 2)
    ab, ac = b - a, c - a
    edges = np.stack((ab[:, other], ac[:, other]), axis=2)
    valid = np.abs(np.linalg.det(edges)) > 1e-12
    offset = (point - a)[valid][:, other]
    uv = np.linalg.solve(edges[valid], offset[..., None])[..., 0]
    inside = (uv.min(axis=1) >= -1e-8) & (uv.sum(axis=1) <= 1 + 1e-8)
    coords = a[valid, axis] + uv[:, 0] * ab[valid, axis] + uv[:, 1] * ac[valid, axis]
    hits = coords[inside & ((coords - point[axis]) * direction > 0)]
    if not len(hits):
        raise ValueError(f'No body surface from {point} on axis {axis} in direction {direction}')
    return min(hits) if direction > 0 else max(hits)


def read_points(path, count):
    if path.stat().st_size != count * 3 * 4:
        raise ValueError(f'Expected {count} xyz triples: {path}')
    data = np.fromfile(path, dtype='<f4').astype(float).reshape(count, 3)
    if not np.isfinite(data).all():
        raise ValueError(f'Invalid LOD0 dump: {path}')
    return data


def read_glb(path):
    raw = path.read_bytes()
    if len(raw) < 28 or raw[:4] != b'glTF' or struct.unpack_from('<I', raw, 4)[0] != 2:
        raise ValueError(f'Not a glTF 2.0 GLB: {path}')
    n, kind = struct.unpack_from('<II', raw, 12)
    if kind != 0x4E4F534A:
        raise ValueError(f'Missing GLB JSON chunk: {path}')
    doc = json.loads(raw[20:20 + n])
    offset = 20 + n
    size, kind = struct.unpack_from('<II', raw, offset)
    if kind != 0x004E4942:
        raise ValueError(f'Missing GLB binary chunk: {path}')
    return doc, raw[offset + 8:offset + 8 + size]


def glb_meshes(path):
    """Return each generated node's mesh triangles, materials, attributes and node data."""
    doc, binary = read_glb(path)

    def accessor(index):
        a = doc['accessors'][index]
        view = doc['bufferViews'][a['bufferView']]
        n = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4}[a['type']]
        dtype = {5123: '<u2', 5125: '<u4', 5126: '<f4'}[a['componentType']]
        width = np.dtype(dtype).itemsize * n
        step = view.get('byteStride', width)
        start = view.get('byteOffset', 0) + a.get('byteOffset', 0)
        out = np.ndarray((a['count'], n), dtype=dtype, buffer=binary, offset=start, strides=(step, np.dtype(dtype).itemsize))
        return out.astype(float, copy=True)

    result = {}
    for node in doc['nodes']:
        if node.get('name') not in ('Body', 'Body_LOD1', 'Body_LOD2',
                                    'Frame', 'Frame_LOD1', 'Frame_LOD2',
                                    'Interior', 'Interior_LOD1', 'Interior_LOD2'):
            continue
        if 'mesh' not in node:
            raise ValueError(f"{node['name']} has no mesh")
        mesh = doc['meshes'][node['mesh']]
        triangles = []
        materials = {}
        attributes = []
        for primitive in mesh['primitives']:
            if primitive.get('mode', 4) != 4 or 'indices' not in primitive:
                raise ValueError(f"{node['name']} is not an indexed triangle mesh")
            indices = accessor(primitive['indices']).reshape(-1).astype(np.int64)
            points = accessor(primitive['attributes']['POSITION'])
            attributes.append(set(primitive.get('attributes', {})))
            if len(indices) % 3 or not len(indices):
                raise ValueError(f"{node['name']} has incomplete or empty triangles")
            tri = points[indices].reshape(-1, 3, 3)
            triangles.extend(tri)
            mat = primitive.get('material', -1)
            mat_name = doc.get('materials', [{}])[mat].get('name', '') if mat >= 0 else ''
            materials[mat_name] = materials.get(mat_name, 0) + len(tri)
        result[node['name']] = (np.asarray(triangles, dtype=float), materials, node, attributes)
    return result


def duplicate_triangle_count(triangles):
    keys = [tuple(sorted(tuple(float(x) for x in np.round(vertex, 7)) for vertex in face))
            for face in triangles]
    return len(keys) - len(set(keys))


def open_boundary_edge_count(triangles):
    from collections import Counter
    edges = Counter()
    for triangle in np.round(triangles, 7):
        points = [tuple(float(x) for x in point) for point in triangle]
        for a, b in ((0, 1), (1, 2), (2, 0)):
            edges[tuple(sorted((points[a], points[b])))] += 1
    return sum(count == 1 for count in edges.values())


def foot_samples(samples, seat_x):
    # Each shoe is entirely on one side of the H-point in both measured clips.
    # Reject triangles straddling the split rather than dropping any vertices.
    for i, sample in enumerate(samples):
        triangles = sample[3:].reshape(-1, 3, 3)
        sides = triangles[:, :, 0] > seat_x
        if (sides.any(axis=1) != sides.all(axis=1)).any():
            raise ValueError('Shoe triangle straddles the seat axis')
        for label, mask in [('L', sides[:, 0]), ('R', ~sides[:, 0])]:
            if not mask.any():
                raise ValueError(f'Missing shoe {label} in sample {i}')
            yield label, i, triangles[mask]


def survey(folder):
    for model, count in BODY_TRIANGLES.items():
        name = f'VH_{model}_01'
        body = read_points(folder / f'{name}_body.f32', 3 * count).reshape(-1, 3, 3)
        for role in ('driver', 'passenger'):
            driver = role == 'driver'
            samples = [read_points(folder / f'{name}_sit_{role}_{i}.f32', 3 + 3 * BOOT_TRIANGLES)
                       for i in range(3)]
            seat, end, wall = samples[0][:3]
            for sample in samples[1:]:
                np.testing.assert_allclose(sample[:3], samples[0][:3], atol=.0001)
            shoes = np.concatenate([sample[3:] for sample in samples]).reshape(-1, 3, 3)
            half, floor_y, rear_z, front_z = PROFILE[model]
            wall_front = seat[2] + (.890 if driver else .820)
            np.testing.assert_allclose(wall[2], wall_front, atol=.0002)
            pan_seat = (abs(seat[0]), seat[1], seat[2])
            inserts = cabin_pan(pan_seat, floor_y, rear_z)
            # The old slab was a full cabin AABB. The measured boot triangles
            # below independently reproduce the driver/firewall collision.
            old_wall = Box((-half, floor_y, seat[2] + .820),
                           (half, seat[1] + .160, seat[2] + .860))
            role_parts = {k: v for k, v in inserts.items() if k.startswith(('driver_', 'passenger_'))}
            if driver:
                # Independent local cuts at the outer step and opposite arch.
                # The full-volume checks below also cover the spaces in between.
                x, y, z = seat
                underside = surface_at(body, (x + .211, y, z + .700), 1, -1)
                flank = surface_at(body, (0, y - .242, z + .680), 0, -1)
                print(f'{name} body_triangles={len(body)} floor_body_y={underside*1000:.2f} mm '
                      f'passenger_body_x={flank*1000:.2f} mm')
            # Include the entire box and the volume up to the seat height and
            # centreline to guard against a detached panel outside the body.
            shell = {}
            boot = {}
            for part, box in role_parts.items():
                (x0, y0, z0), (x1, y1, z1) = box
                volume = Box((min(0, x0), y0, z0), (max(0, x1), max(y1, seat[1]), z1))
                shell[part] = separation(body, volume)
                boot[part] = separation(shoes, box)
            # Bound each moving shoe against the complete body incl. arches.
            # Aggregating frames here could hide a lifted heel in one sample.
            heel = role_parts['driver_heel' if driver else 'passenger_floor']
            original_hits = 0
            edge = np.inf
            for label, i, foot in foot_samples(samples, seat[0]):
                vertices = foot.reshape(-1, 3)
                bounds = Box(tuple(vertices.min(axis=0)), tuple(vertices.max(axis=0)))
                key = 'shoe_' + label
                shell[key] = min(shell.get(key, np.inf), separation(body, bounds))
                original_hits += separation(foot, old_wall) < 0
                # Keep the whole boot over the tray, including the narrower
                # extension. A gap to a panel alone cannot detect overhang.
                right = role_parts['driver_right'].high[0] if driver else heel.low[0]
                left = role_parts['driver_left'].low[0] if driver else heel.high[0]
                edge = min(edge, bounds.low[0] - right, left - bounds.high[0],
                           bounds.low[2] - heel.low[2], role_parts['driver_wall' if driver else 'passenger_wall'].low[2] - bounds.high[2])
                x, y, z = vertices[vertices[:, 1].argmin()]
                if not (heel.low[0] <= x <= heel.high[0] and heel.low[2] < z < heel.high[2]
                        and .001 <= y - heel.high[1] <= .002):
                    raise ValueError(f'{name} {role} {label} sample {i}: heel outside 1–2 mm support')
            yield name, role, shell, boot, edge, original_hits


class FootwellTest(unittest.TestCase):
    def test_duplicate_face_indices(self):
        # Same triangle in reverse order still occupies the same surface.
        faces = [(0, 1, 2), (0, 2, 3), (2, 1, 0), (4, 5, 6), (6, 5, 4)]
        found = duplicate_face_indices(faces)
        self.assertEqual(found, [2, 4])
        self.assertEqual(len(faces) - len(found), 3)

    def test_triangle_interior_and_clearance(self):
        face = np.array([[[-3., 0, -2], [3., 0, -2], [0, 0, 3]]])
        self.assertLess(separation(face, Box((-.2, -.1, -.2), (.2, .1, .2))), 0)
        self.assertAlmostEqual(separation(face, Box((-.2, .004, -.2), (.2, .1, .2))), .004)

    def test_sloped_surface(self):
        # Overlapping axis-aligned bounds; only the oblique plane separates them.
        face = np.array([[[-1., 1., 0.], [1., -1., -1.], [1., -1., 1.]]])
        box = Box((.003, .003, -.1), (.12, .12, .1))
        self.assertAlmostEqual(separation(face, box), .006 / np.sqrt(2))

    def test_interior_cut(self):
        near = np.array([[-1., 1., 0.], [1., -1., -1.], [1., -1., 1.]])
        body = np.array([near - [0, 2, 0], near, near + [0, 2, 0]])
        self.assertAlmostEqual(surface_at(body, (.2, 0, 0), 1, -1), -.2)
        self.assertAlmostEqual(surface_at(body, (.2, 0, 0), 1, 1), 1.8)
        with self.assertRaises(ValueError):
            surface_at(body, (.2, 0, 2), 1, 1)

    def test_edge_separates_corner(self):
        # Plane intersects box. Only the diagonal edge excludes its corner.
        face = np.array([[[0., 0., 0.], [1., 0., 0.], [0., 1., 0.]]])
        box = Box((.51, .51, -.1), (.71, .71, .1))
        self.assertAlmostEqual(separation(face, box), .02 / np.sqrt(2))
        touching = Box((.5, .5, -.1), (.71, .71, .1))
        self.assertAlmostEqual(separation(face, touching), 0)

    def test_panel_dimensions(self):
        for x, y, z, floor in [(.42, .52, .10, .30), (.42, .46, -.26, .24),
                               (.44, .78, .30, .48), (.46, .80, 1.10, .40)]:
            driver = panels((x, y, z), floor, driver=True)
            passenger = panels((-x, y, z), floor, driver=False)
            hardware = {'accelerator': .008, 'brake': .012, 'mount': .020}
            for key, box in [*driver.items(), *passenger.items()]:
                self.assertAlmostEqual(min(np.subtract(box.high, box.low)), hardware.get(key, .003))
            self.assertAlmostEqual(driver['heel'].high[1], y - .255)
            self.assertAlmostEqual(driver['toe'].high[1], y - .243)
            self.assertAlmostEqual(passenger['floor'].high[1], y - .239)
            self.assertAlmostEqual(driver['wall'].low[2], z + .890)
            self.assertAlmostEqual(passenger['wall'].low[2], z + .820)
            self.assertAlmostEqual(passenger['floor'].low[0], -x - .240)
            self.assertEqual(passenger['floor'].high[0], driver['centre'].low[0])
            for parts, order in [(driver, ['rear', 'heel', 'step', 'toe', 'extension', 'wall']),
                                 (passenger, ['rear', 'floor', 'wall'])]:
                for a, b in zip(order, order[1:]):
                    self.assertEqual(parts[a].high[2], parts[b].low[2])
                    for axis in (0, 1):
                        self.assertLess(max(parts[a].low[axis], parts[b].low[axis]),
                                        min(parts[a].high[axis], parts[b].high[axis]))

    def test_joined_shell_is_manifold(self):
        from collections import Counter
        for x, y, z, floor, aft in [(.42, .52, .10, .30, -.95),
                                    (.42, .46, -.26, .24, -1.411),
                                    (.44, .78, .30, .48, 0),
                                    (.46, .80, 1.10, .40, -2.55)]:
            boxes = cabin_pan((x, y, z), floor, aft)
            edges = Counter(tuple(sorted((a, b))) for quad in shell_quads(boxes)
                            for a, b in zip(quad, quad[1:] + quad[:1]))
            self.assertTrue(edges)
            self.assertTrue(set(edges.values()) <= {2}, Counter(edges.values()))

    def test_wrong_seat_or_floor(self):
        for seat, floor in [((-.42, .52, .1), .30), ((.42, .52, -.1), .30),
                            ((.42, .52, .1), .29), ((.42, .52, np.nan), .30)]:
            with self.assertRaises(ValueError):
                panels(seat, floor, driver=True)

    def test_incomplete_input(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'body.f32'
            np.zeros((3, 3), dtype='<f4').tofile(path)
            with self.assertRaises(ValueError):
                read_points(path, 6)
            np.full((3, 3), np.nan, dtype='<f4').tofile(path)
            with self.assertRaises(ValueError):
                read_points(path, 3)
        sample = np.zeros((6, 3))
        with self.assertRaises(ValueError):
            list(foot_samples([sample], 0))
        sample[3, 0] = 1
        with self.assertRaises(ValueError):
            list(foot_samples([sample], 0))

    @unittest.skipUnless(os.getenv('UW_FOOTWELL_ASSET_ROOT'), 'Export the six vehicle profiles first')
    def test_exported_vehicle_mesh_cleanup(self):
        asset_root = Path(os.environ['UW_FOOTWELL_ASSET_ROOT'])
        names = ('Frame', 'Frame_LOD1', 'Frame_LOD2',
                 'Interior', 'Interior_LOD1', 'Interior_LOD2')
        for vehicle, lod_counts in INTERIOR_TRIANGLES.items():
            glb_path = asset_root / vehicle / f'{vehicle}.glb'
            meshes = glb_meshes(glb_path)
            for mesh_name in names:
                with self.subTest(vehicle=vehicle, mesh=mesh_name):
                    self.assertIn(mesh_name, meshes)
                    triangles, _materials, _node, attributes = meshes[mesh_name]
                    self.assertTrue(np.isfinite(triangles).all())
                    self.assertTrue(all('TANGENT' in primitive for primitive in attributes),
                                    f'{vehicle} {mesh_name}: tangent data missing')
                    if mesh_name.startswith('Interior_LOD'):
                        self.assertEqual(duplicate_triangle_count(triangles), 0,
                                         f'{vehicle} {mesh_name}: duplicate triangles remain')
                        self.assertEqual(open_boundary_edge_count(triangles), 0,
                                         f'{vehicle} {mesh_name}: open boundary edges remain')
            self.assertEqual(tuple(len(meshes[f'Interior{suffix}'][0])
                                   for suffix in ('', '_LOD1', '_LOD2')),
                             lod_counts, f'{vehicle}: LOD triangle counts')

    @unittest.skipUnless(os.getenv('UW_FOOTWELL_DIR'), 'Run the Godot survey first')
    def test_imported_cars(self):
        results = list(survey(Path(os.environ['UW_FOOTWELL_DIR'])))
        self.assertEqual(len(results), 12)
        for car, role, shell, shoes, edge, original_hits in results:
            with self.subTest(car=car, role=role):
                worst = min((k for k in shell if not k.startswith('shoe_')), key=shell.get)
                panel_gap = min(shoes.values()) * 1000
                print(f'{car} {role} old_firewall_hits={original_hits}/6 '
                      f'panel/body {worst}={shell[worst]*1000:.2f} mm '
                      f'shoe/body L={shell["shoe_L"]*1000:.2f} R={shell["shoe_R"]*1000:.2f} mm '
                      f'shoe/panel={panel_gap:.2f} mm '
                      f'tray_margin={edge*1000:.2f} mm')
                self.assertEqual(original_hits, 6 if role == 'driver' else 0)
                self.assertGreaterEqual(min(shell.values()), .002, f'body: {min(shell, key=shell.get)}')
                self.assertGreaterEqual(min(shoes.values()), .001, f'shoe: {min(shoes, key=shoes.get)}')
                self.assertGreaterEqual(edge, .002, 'boot projection vs tray edges')

    @unittest.skipUnless(os.getenv('UW_FOOTWELL_DIR'), 'Run the Godot survey first')
    def test_generated_lods_against_panel_and_shoe_geometry(self):
        folder = Path(os.environ['UW_FOOTWELL_DIR'])
        asset_root = Path(os.getenv('UW_FOOTWELL_ASSET_ROOT', 'Assets/Vehicles'))
        min_panel_body_mm = {'VH_Sedan_01': 6.1, 'VH_Police_01': 6.1, 'VH_Taxi_NY_01': 6.1,
                             'VH_Muscle_01': 3.4, 'VH_Pickup_01': 13.0, 'VH_Van_01': 2.7}
        for model, lod0_count in BODY_TRIANGLES.items():
            name = f'VH_{model}_01'
            meshes = glb_meshes(asset_root / name / f'{name}.glb')
            for mesh_name in ('Body', 'Body_LOD1', 'Body_LOD2',
                              'Frame', 'Frame_LOD1', 'Frame_LOD2',
                              'Interior', 'Interior_LOD1', 'Interior_LOD2'):
                self.assertIn(mesh_name, meshes, f'{name}: missing {mesh_name}')
                tri, _materials, _node, attributes = meshes[mesh_name]
                self.assertGreater(len(tri), 0, f'{name}: empty {mesh_name}')
                self.assertTrue(np.isfinite(tri).all(), f'{name}: non-finite {mesh_name}')
                if mesh_name in ('Frame', 'Frame_LOD1', 'Frame_LOD2',
                                 'Interior', 'Interior_LOD1', 'Interior_LOD2'):
                    self.assertTrue(all('TANGENT' in attrs for attrs in attributes),
                                    f'{name} {mesh_name}: tangent data missing')
                if mesh_name.startswith('Interior_LOD'):
                    self.assertEqual(duplicate_triangle_count(tri), 0,
                                     f'{name} {mesh_name}: duplicate triangles remain')
                    self.assertEqual(open_boundary_edge_count(tri), 0,
                                     f'{name} {mesh_name}: open boundary edges remain')
            self.assertEqual(len(meshes['Body'][0]), lod0_count, name)
            self.assertEqual(tuple(len(meshes[f'Interior{suffix}'][0])
                                   for suffix in ('', '_LOD1', '_LOD2')),
                             INTERIOR_TRIANGLES[name], f'{name} interior triangle counts')
            for level, limit in ((1, .5), (2, .2)):
                _tri, materials, node, _attributes = meshes[f'Interior_LOD{level}']
                total = sum(materials.values())
                self.assertLessEqual(total, len(meshes['Interior'][0]) * limit + 1,
                                     f'{name} Interior LOD{level}: {total} > {limit:.0%} of LOD0')
                self.assertGreaterEqual(len(materials), 2,
                                        f'{name} Interior LOD{level}: seats or floor material missing')
                self.assertEqual(node.get('extras', {}).get('uw_lod'), level, name)
                self.assertEqual(node.get('extras', {}).get('uw_visibility_range'),
                                 [[25.0, 60.0], [60.0, 200.0]][level - 1], name)
            for role, driver in (('driver', True), ('passenger', False)):
                samples = [read_points(folder / f'{name}_sit_{role}_{i}.f32',
                                       3 + 3 * BOOT_TRIANGLES) for i in range(3)]
                seat, end = samples[0][:2]
                _half, floor_y, aft_z, _front_z = PROFILE[model]
                parts = cabin_pan((abs(seat[0]), seat[1], seat[2]), floor_y, aft_z)
                shoes = np.concatenate([s[3:] for s in samples]).reshape(-1, 3, 3)
                heel = parts['driver_heel' if driver else 'passenger_floor']
                for level in ('', '_LOD1', '_LOD2'):
                    body = meshes['Body' + level][0]
                    with self.subTest(car=name, seat=role, body='Body' + level):
                        shell_gaps = {key: separation(body, box) for key, box in parts.items()}
                        worst = min(shell_gaps, key=shell_gaps.get)
                        self.assertGreaterEqual(shell_gaps[worst] * 1000,
                                                min_panel_body_mm[name] - 0.15,
                                                f'{worst} -> {name} Body{level}: {shell_gaps[worst] * 1000:.2f} mm')
                        for side in ('L', 'R'):
                            feet = [foot for label, _i, foot in foot_samples(samples, seat[0]) if label == side]
                            points = np.concatenate(feet).reshape(-1, 3)
                            boot = Box(tuple(points.min(axis=0)), tuple(points.max(axis=0)))
                            self.assertGreaterEqual(separation(body, boot), -1e-6,
                                                    f'{name} {role} {side} shoe -> Body{level}')
                driver_panels = panels((abs(seat[0]), seat[1], seat[2]),
                                       PROFILE[model][1], driver=True)
                for label, sample, foot in foot_samples(samples, seat[0]):
                    vertices = foot.reshape(-1, 3)
                    x, y, z = vertices[vertices[:, 1].argmin()]
                    with self.subTest(car=name, seat=role, shoe=label, sample=sample):
                        self.assertTrue(heel.low[0] <= x <= heel.high[0])
                        self.assertTrue(heel.low[2] < z < heel.high[2])
                        self.assertAlmostEqual(y - heel.high[1], .00138 if driver else .00105, delta=.00065)
                        for key, minimum in [('accelerator', .001), ('brake', .001)]:
                            if driver:
                                self.assertGreaterEqual(separation(foot, driver_panels[key]), minimum,
                                                        f'{name} {label} -> {key}')


if __name__ == '__main__':
    unittest.main()
