"""Run with UWP_PYTHON. Set UW_FOOTWELL_DIR to the measure_footwell.gd dump for the fleet.

UW_FOOTWELL_SABOTAGE=wall|slab|arch restores the wall, thickens the floor
or widens the passenger tray. Only applies to this offline check.
"""
import os
from pathlib import Path
import sys
import tempfile
import unittest

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from underworld_pipeline.vehicles.footwell import Box, panels


# Pin the complete imported meshes used for this study. A changed vehicle or
# boot needs a new survey; a truncated file or a lower LOD must not pass.
BODY_TRIANGLES = {'Sedan': 3896, 'Police': 3896, 'Taxi_NY': 3896,
                  'Muscle': 3920, 'Pickup': 3992, 'Van': 3144}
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


def perturb(inserts, driver, wall_z):
    mode = os.getenv('UW_FOOTWELL_SABOTAGE') if __debug__ else None
    if driver and mode == 'wall':
        low, high = inserts['wall']
        inserts['wall'] = Box((*low[:2], wall_z), (*high[:2], wall_z + .040))
    if mode == 'slab':
        key = 'heel' if driver else 'floor'
        (x, _, z), high = inserts[key]
        inserts[key] = Box((x, high[1] - .060, z), high)
    if not driver and mode == 'arch':
        (x, y, z), high = inserts['floor']
        inserts['floor'] = Box((x - .010, y, z), high)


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
            np.testing.assert_allclose(wall, (-end[0], end[1], seat[2] + .820), atol=.0001)
            shoes = np.concatenate([sample[3:] for sample in samples]).reshape(-1, 3, 3)
            inserts = panels(tuple(seat), end[1], driver=driver)
            old_wall = Box(tuple(wall), (end[0], seat[1] + .16, wall[2] + .04))
            old_floor = Box((-end[0], end[1] - .060, seat[2] + .442), tuple(end))
            if driver:
                # Independent local cuts at the outer step and opposite arch.
                # The full-volume checks below also cover the spaces in between.
                x, y, z = seat
                underside = surface_at(body, (x + .211, y, z + .700), 1, -1)
                flank = surface_at(body, (0, y - .242, z + .680), 0, -1)
                print(f'{name} body_triangles={len(body)} floor_body_y={underside*1000:.2f} mm '
                      f'passenger_body_x={flank*1000:.2f} mm')
            original = (separation(body, old_floor) < 0, separation(body, old_wall) < 0)
            perturb(inserts, driver, wall[2])
            # Include the entire box and the volume up to the seat height and
            # centreline to guard against a detached panel outside the body.
            shell = {}
            boot = {}
            for part, box in inserts.items():
                (x0, y0, z0), (x1, y1, z1) = box
                volume = Box((min(0, x0), y0, z0), (max(0, x1), max(y1, seat[1]), z1))
                shell[part] = separation(body, volume)
                boot[part] = separation(shoes, box)
            # Bound each moving shoe against the complete body incl. arches.
            # Aggregating frames here could hide a lifted heel in one sample.
            heel = inserts['heel' if driver else 'floor']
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
                right = inserts['right'].high[0] if driver else heel.low[0]
                left = inserts['left'].low[0] if driver else heel.high[0]
                edge = min(edge, bounds.low[0] - right, left - bounds.high[0],
                           bounds.low[2] - heel.low[2], inserts['wall'].low[2] - bounds.high[2])
                x, y, z = vertices[vertices[:, 1].argmin()]
                if not (heel.low[0] < x < heel.high[0] and heel.low[2] < z < heel.high[2]
                        and .001 <= y - heel.high[1] <= .002):
                    raise ValueError(f'{name} {role} {label} sample {i}: heel outside 1–2 mm support')
            yield name, role, shell, boot, edge, original_hits, original


class FootwellTest(unittest.TestCase):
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
            for box in [*driver.values(), *passenger.values()]:
                self.assertAlmostEqual(min(np.subtract(box.high, box.low)), .003)
            self.assertAlmostEqual(driver['heel'].high[1], y - .255)
            self.assertAlmostEqual(driver['toe'].high[1], y - .243)
            self.assertAlmostEqual(passenger['floor'].high[1], y - .239)
            self.assertAlmostEqual(driver['wall'].low[2], z + .890)
            self.assertAlmostEqual(passenger['wall'].low[2], z + .820)
            self.assertEqual(passenger['floor'].high[0], driver['centre'].low[0])
            for parts, order in [(driver, ['rear', 'heel', 'step', 'toe', 'extension', 'wall']),
                                 (passenger, ['rear', 'floor', 'wall'])]:
                for a, b in zip(order, order[1:]):
                    self.assertEqual(parts[a].high[2], parts[b].low[2])
                    for axis in (0, 1):
                        self.assertLess(max(parts[a].low[axis], parts[b].low[axis]),
                                        min(parts[a].high[axis], parts[b].high[axis]))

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

    @unittest.skipUnless(os.getenv('UW_FOOTWELL_DIR'), 'Run the Godot survey first')
    def test_imported_cars(self):
        results = list(survey(Path(os.environ['UW_FOOTWELL_DIR'])))
        self.assertEqual(len(results), 12)
        for car, role, shell, shoes, edge, original_hits, original in results:
            with self.subTest(car=car, role=role):
                worst = min((k for k in shell if not k.startswith('shoe_')), key=shell.get)
                print(f'{car} {role} old_wall_hits={original_hits}/6 panel/body {worst}={shell[worst]*1000:.2f} mm '
                      f'shoe/body L={shell["shoe_L"]*1000:.2f} R={shell["shoe_R"]*1000:.2f} mm '
                      f'shoe/panel={min(shoes.values())*1000:.2f} mm wall={shoes["wall"]*1000:.2f} mm '
                      f'tray_margin={edge*1000:.2f} mm')
                # Reference geometry must still reproduce the original defects.
                self.assertEqual(original, (True, car == 'VH_Van_01'), 'old floor / firewall vs body')
                self.assertEqual(original_hits, 6 if role == 'driver' else 0)
                self.assertGreaterEqual(min(shell.values()), .002, f'body: {min(shell, key=shell.get)}')
                self.assertGreaterEqual(min(shoes.values()), .001, f'shoe: {min(shoes, key=shoes.get)}')
                self.assertGreaterEqual(edge, .002, 'boot projection vs tray edges')


if __name__ == '__main__':
    unittest.main()
