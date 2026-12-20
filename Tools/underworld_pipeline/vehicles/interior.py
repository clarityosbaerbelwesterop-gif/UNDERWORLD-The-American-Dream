"""Vehicle interior kit (T-VEH-02): front seats, rear bench, dashboard + instrument hood, steering
wheel + column, centre console, floor - one `Interior` object per LOD (fabric + trim slots).

Built AGAINST the sit contract of the shared animation library (characters/animations.py
SIT_*): the seat sockets are the H-points, so the seats, the wheel rim and the floor land where
the seated Jason / Marco actually are. `check_fit()` refuses a car whose cabin cannot hold that
pose (head through the roof, feet through the floor, wheel through the windscreen) - the profile
must change, not the character.

Axes: Blender, -Y forward, +X = left = driver side (LHD), +Z up (TD-004).
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

from underworld_pipeline import config
from underworld_pipeline.vehicles import build_vehicle as BV
from underworld_pipeline.vehicles import footwell
from underworld_pipeline.vehicles.mesh_cleanup import duplicate_face_indices


def _box(bm, center, size, rot=(0, 0, 0), bevel=0.02, segs=2):
    """BV._add_box with the bevel clamped to a quarter of the thinnest side (no zero-area faces)."""
    return BV._add_box(bm, center, size, rot=rot, bevel=min(bevel, 0.25 * min(size)), segs=segs)

# Hand/head targets from characters/animations.py. Its ankle target is NOT
# the underside of the skinned boot; those heights come from the sit survey.
SIT_HAND_Y, SIT_HAND_Z, SIT_HEAD_TOP = -0.36, 0.34, 0.83
GRIP = 0.08                      # wrist -> grip centre along the hand
HAND_DIR = Vector((0.0, -0.55, 0.83)).normalized()
WHEEL_R = 0.19


def wheel_frame(seat):
    """Centre, unit normal (towards the driver) and rim radius of the steering wheel."""
    sx, sy, sz = seat
    grip = Vector((sx, sy + SIT_HAND_Y, sz + SIT_HAND_Z)) + HAND_DIR * GRIP
    n = Vector((1, 0, 0)).cross(HAND_DIR)          # plane spanned by X and the grip tangent
    if n.y < 0:
        n = -n
    return grip, n.normalized(), WHEEL_R


def _z_on(gh, y, i0, i1):
    (ya, _wa, za), (yb, _wb, zb) = gh[i0], gh[i1]
    t = (y - ya) / (yb - ya) if abs(yb - ya) > 1e-6 else 0.0
    return za + max(0.0, min(1.0, t)) * (zb - za)


def cabin_from(stations, gh):
    """Cabin numbers from a body section list [(y, w_bot, w_belt, z_bot, z_belt)] and greenhouse
    [(y, half_w, z)]: opening (y0, y1), floor, roof, inner half width."""
    y0, y1 = gh[0][0], gh[-1][0]
    inside = [s for s in stations if y0 - 1e-6 <= s[0] <= y1 + 1e-6]
    near = inside or stations
    return dict(
        y0=y0, y1=y1,
        open_y1=max([s[0] for s in inside] or [y0]),
        floor_z=min(s[3] for s in near) + 0.06,          # rear deck datum above the sills
        belt_z=min(s[4] for s in near),
        roof_z=max(z for (_y, _w, z) in gh),
        half_w=min(s[2] for s in near) - 0.10,
    )


def check_fit(name, seat, cab, gh, pan):
    """Raises if the sit pose does not fit this cabin (see module doc)."""
    sx, sy, sz = seat
    errs = []
    roof_inner = cab["roof_z"] - 0.03
    if sz + SIT_HEAD_TOP > roof_inner - 0.01:
        errs.append(f"head top {sz + SIT_HEAD_TOP:.2f} > roof inner {roof_inner:.2f} - 0.01")
    gaps = {}
    for side, support, sole, tip in (("driver", "heel", .25362, .88002),
                                     ("passenger", "floor", .23795, .78520)):
        gap = sz - sole - pan[f"{side}_{support}"].high[1]
        gaps[side] = round(gap, 5)
        if not .001 <= gap <= .002:
            errs.append(f"{side} heel gap {gap:.5f} outside 1-2 mm")
        if pan[f"{side}_wall"].low[2] - (-sy + tip) < .002:
            errs.append(f"{side} toe too close to firewall")
    c, n, r = wheel_frame(seat)
    top = c + n.cross(Vector((1, 0, 0))).normalized() * r       # 12 o'clock
    if top.z < c.z:
        top = c - n.cross(Vector((1, 0, 0))).normalized() * r
    ws = _z_on(gh, top.y, 0, 1)
    if top.z > ws - 0.02:
        errs.append(f"wheel top z {top.z:.2f} > windscreen {ws:.2f} - 0.02 at y {top.y:.2f}")
    if errs:
        raise SystemExit(f"[INTERIOR] {name}: sit pose does not fit: " + "; ".join(errs))
    return {"head_clear_m": round(roof_inner - (sz + SIT_HEAD_TOP), 3),
            "sole_above_floor_m": gaps["driver"], "passenger_sole_above_floor_m": gaps["passenger"],
            "wheel_windscreen_clear_m": round(ws - top.z, 3)}


def _torus(bm, center, normal, R, r, nu=28, nv=8):
    n = Vector(normal).normalized()
    a = Vector((1, 0, 0)) if abs(n.x) < 0.9 else Vector((0, 1, 0))
    u = (a - n * a.dot(n)).normalized()
    v = n.cross(u)
    rings = []
    for i in range(nu):
        th = 2 * math.pi * i / nu
        radial = u * math.cos(th) + v * math.sin(th)
        c = Vector(center) + radial * R
        rings.append([bm.verts.new(c + (radial * math.cos(2 * math.pi * j / nv) + n * math.sin(2 * math.pi * j / nv)) * r)
                      for j in range(nv)])
    for i in range(nu):
        r0, r1 = rings[i], rings[(i + 1) % nu]
        for j in range(nv):
            bm.faces.new((r0[j], r1[j], r1[(j + 1) % nv], r0[(j + 1) % nv]))


def _cyl(bm, a, b, r, segs=10):
    a, b = Vector(a), Vector(b)
    d = b - a
    rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    m = Matrix.Translation((a + b) * 0.5) @ rot
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r, depth=d.length, matrix=m)


def _seat(bm, x, hy, hz, width, rear=False, max_top=None, floor_z=None):
    """Seat for an H-point at (x, hy, hz): cushion under the pelvis (sitting bones 12 cm below the
    hip joint, front raised 10 deg), backrest reclined 12 deg (= the seated spine), headrest."""
    top = hz - 0.12
    angle = math.radians(-10)
    before = set(bm.verts)
    _box(bm, (x, hy - 0.11, top - 0.065), (width, 0.56, 0.13), rot=(angle, 0, 0), bevel=0.03, segs=2)
    if floor_z is not None:
        # Taper the underside to the deck instead of pushing the cushion
        # through it. Preserve the tilted sitting surface and H-point.
        thickness = .13 / math.cos(angle)
        for v in set(bm.verts) - before:
            surface = top - .065 + thickness / 2 + (v.co.y - hy + .11) * math.tan(angle)
            ratio = min(1, (surface - floor_z - .001) / thickness)
            v.co.z = surface + (v.co.z - surface) * ratio
    tilt = math.radians(-12)
    h = 0.58 if rear else 0.64
    if max_top is not None:
        h = max(0.30, min(h, max_top - top))
    cy = hy + 0.13 + 0.06 + (h * 0.5) * math.tan(-tilt)
    _box(bm, (x, cy, top + h * 0.5), (width, 0.12, h), rot=(tilt, 0, 0), bevel=0.03, segs=2)
    if not rear:
        _box(bm, (x, hy + 0.13 + 0.07 + (h + 0.09) * math.tan(-tilt), top + h + 0.10), (0.26, 0.10, 0.19), rot=(tilt, 0, 0), bevel=0.03, segs=2)
        for sx in (-0.12, 0.12):
            _cyl(bm, (x + sx, hy + 0.20 + h * math.tan(-tilt), top + h - 0.02), (x + sx, hy + 0.22 + h * math.tan(-tilt), top + h + 0.03), 0.008, 6)


def _floor_mesh(pan):
    """One closed trim skin. Preserve the millimetre steps through triangulation."""
    bm = bmesh.new()
    verts = {}
    for quad in footwell.shell_quads(pan):
        for point in quad:
            if point not in verts:
                x, y, z = point
                verts[point] = bm.verts.new((x, -z, y))
        bm.faces.new([verts[p] for p in quad])
    bm.normal_update()
    bmesh.ops.dissolve_limit(bm, angle_limit=.001, verts=list(bm.verts), edges=list(bm.edges))
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    if any(not v.is_manifold for v in bm.verts) or any(not e.is_contiguous for e in bm.edges):
        raise ValueError("Footwell must be closed and consistently wound")
    for f in bm.faces:
        f.material_index = 1
    return bm


def triangulate_ngons(bm):
    """Triangulate faces above quads before glTF tangent generation."""
    ngons = [face for face in bm.faces if len(face.verts) > 4]
    if ngons:
        bmesh.ops.triangulate(bm, faces=ngons, quad_method='BEAUTY', ngon_method='BEAUTY')
    return len(ngons)


def _cleanup_mesh_faces(mesh, *, remove_isolated_triangles=False):
    """Remove duplicate faces and disconnected one-face LOD fragments before export."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    duplicate_ids = duplicate_face_indices(tuple(vertex.index for vertex in face.verts) for face in bm.faces)
    if __debug__ and os.environ.get("UW_FOOTWELL_SABOTAGE") == "duplicate":
        duplicate_ids = []
    if duplicate_ids:
        bmesh.ops.delete(bm, geom=[bm.faces[index] for index in duplicate_ids], context='FACES_ONLY')
    bm.faces.ensure_lookup_table()
    isolated_ids = [face.index for face in bm.faces
                    if remove_isolated_triangles and len(face.verts) == 3
                    and all(edge.is_boundary for edge in face.edges)]
    if __debug__ and os.environ.get("UW_FOOTWELL_SABOTAGE") == "boundary":
        isolated_ids = []
    if isolated_ids:
        bmesh.ops.delete(bm, geom=[bm.faces[index] for index in isolated_ids], context='FACES_ONLY')
    if duplicate_ids or isolated_ids:
        loose_edges = [edge for edge in bm.edges if not edge.link_faces]
        if loose_edges:
            bmesh.ops.delete(bm, geom=loose_edges, context='EDGES')
        loose_verts = [vertex for vertex in bm.verts if not vertex.link_edges]
        if loose_verts:
            bmesh.ops.delete(bm, geom=loose_verts, context='VERTS')
        bm.normal_update()
        bm.to_mesh(mesh)
        mesh.update()
    bm.free()
    if mesh.validate(verbose=False, clean_customdata=False):
        raise ValueError(f"{mesh.name}: mesh validation still requires a repair after interior face cleanup")
    return len(duplicate_ids), len(isolated_ids)


def _cabin_mesh(seat, cab, gh, rear_bench, pan):
    sx, sy, sz = seat
    hw = cab["half_w"]
    bm = bmesh.new()
    # --- fabric: seats ---------------------------------------------------------------
    for x in (sx, -sx):
        _seat(bm, x, sy, sz, 0.50, floor_z=cab["floor_z"])
    if rear_bench:
        ry = cab["open_y1"] - 0.30
        back_y = ry + 0.30
        bench_w = pan.get("bench", pan["deck"]).high[0] * 2
        _seat(bm, 0.0, ry, sz + 0.02, bench_w, rear=True, floor_z=cab["floor_z"],
              max_top=_z_on(gh, back_y, len(gh) - 2, len(gh) - 1) - 0.05)
    fabric = set(bm.faces)  # Bevel can reuse earlier face indices.
    # --- trim: dash, instrument hood, console, wheel, column ---------------------------
    d_rear = sy - 0.56                                     # rear face, 11 cm ahead of the knees
    depth = max(0.30, d_rear - (cab["y0"] - 0.04))
    d_top = min(cab["belt_z"], _z_on(gh, d_rear, 0, 1)) - 0.03
    d_bot = sz + 0.16          # shins pass under it
    _box(bm, (0.0, d_rear - depth * 0.5, (d_top + d_bot) * 0.5), (2 * hw, depth, d_top - d_bot), bevel=0.025, segs=2)
    # Stop the instrument brow inside the cowl (tightest: coupe, 92 mm).
    _box(bm, (sx, d_rear - .04, d_top + .025), (.42, .08, .05), bevel=.015, segs=1)
    _box(bm, (0.0, sy - 0.05, (cab["floor_z"] + sz - 0.02) * 0.5), (0.22, 0.70, sz - 0.02 - cab["floor_z"]), bevel=0.02, segs=1)
    c, n, r = wheel_frame(seat)
    _torus(bm, c, n, r, 0.017)
    _cyl(bm, c - n * 0.01, c - n * 0.07, 0.055, 14)                       # hub / airbag cover
    up = n.cross(Vector((1, 0, 0))).normalized()
    if up.z < 0:
        up = -up
    for d in (Vector((1, 0, 0)), Vector((-1, 0, 0)), -up):                   # 9, 3, 6 o'clock spokes
        _cyl(bm, c - n * 0.04 + d * 0.05, c - n * 0.01 + d * (r - 0.012), 0.012, 6)
    col_end = c - n * 0.34
    _cyl(bm, c - n * 0.06, col_end, 0.035, 10)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
        f.material_index = 0 if f in fabric else 1
    triangulate_ngons(bm)
    return bm


def _interior_object(cabin, floor, parent, materials, level, ratio, distances):
    name = f"Interior_LOD{level}" if level else "Interior"
    me = bpy.data.meshes.new(name)
    cabin.to_mesh(me)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = parent
    ob["uw_lod"] = level
    ob["uw_visibility_range"] = [float(distances[level]), float(distances[level + 1])]
    for mat in materials:
        me.materials.append(mat)
    if level:
        # Reserve the exact pan triangle count before simplifying the rest.
        me.calc_loop_triangles()
        budget = int(len(parent.data.loop_triangles) * ratio)
        dec = ob.modifiers.new("CabinOnly", "DECIMATE")
        dec.ratio = (budget - len(floor.faces) - 1) / len(me.loop_triangles)
        dec.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=dec.name)
    floor.from_mesh(ob.data)
    floor.to_mesh(ob.data)
    floor.free()
    removed_duplicates, removed_isolated = _cleanup_mesh_faces(ob.data, remove_isolated_triangles=bool(level))
    if removed_duplicates or removed_isolated:
        print(f"[INTERIOR] {name}: removed {removed_duplicates} duplicate faces, "
              f"{removed_isolated} isolated LOD triangles")
    BV._smart_uv(ob)
    ob.data.calc_loop_triangles()
    return ob


def build_interior(name, root, seat, stations, gh, m_fabric, m_trim, rear_bench=None):
    """Adds the `Interior` object and returns (object, fit report). `seat` = driver socket."""
    cab = cabin_from(stations, gh)
    sx, sy, sz = seat
    pan = footwell.cabin_pan((sx, sz, -sy), cab["floor_z"], -cab["open_y1"])
    fit = check_fit(name, seat, cab, gh, pan)
    if rear_bench is None:
        rear_bench = cab["open_y1"] - sy > 1.0
    # UWP recognises authored LOD children. Collapse only the furnishings:
    # a whole-object decimate folds the tray and the firewall into the boots.
    cfg = config.Config(os.path.join(config.HERE, "..", "..")).per_category("lods", "Vehicles")
    distances = [0, *cfg["distances_m"]]
    cabin = _cabin_mesh(seat, cab, gh, rear_bench, pan)
    floor = _floor_mesh(pan)
    materials = (m_fabric, m_trim)
    ob = None
    for level, ratio in enumerate([1, *cfg["ratios"]]):
        # At 60+ metres omit the pedal hardware, not the recess behind it.
        skin = floor.copy() if level < 2 else _floor_mesh({
            k: v for k, v in pan.items() if k not in ("driver_accelerator", "driver_brake", "driver_mount")})
        part = _interior_object(cabin, skin, ob if level else root, materials, level, ratio, distances)
        if not level:
            ob = part
    floor.free()
    cabin.free()
    fit.update({"rear_bench": bool(rear_bench), "wheel_centre": [round(v, 3) for v in wheel_frame(seat)[0]]})
    return ob, fit


def open_cabin_faces(y0, y1, sy0, sy1):
    """True if the body-loft top (lid) quad between stations sy0..sy1 lies inside the cabin."""
    return y0 - 1e-6 <= min(sy0, sy1) and max(sy0, sy1) <= y1 + 1e-6


def glass_material(name):
    """Tinted see-through automotive glass (alpha blend, double-sided, clear coat)."""
    m = BV._mat(name, (0.05, 0.07, 0.085, 1.0), roughness=0.03, metallic=0.0, coat=1.0, coat_rough=0.01)
    bsdf = next(nd for nd in m.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Alpha"].default_value = 0.5      # T-VEH-06: 0.34 read as no glass at all in game (fleet test bound < 0.6)
    if hasattr(m, "surface_render_method"):
        m.surface_render_method = "BLENDED"
    if hasattr(m, "blend_method"):
        try:
            m.blend_method = "BLEND"
        except (TypeError, AttributeError):
            pass
    m.use_backface_culling = False
    return m


def fabric_material(name):
    return BV._mat(name, (0.075, 0.072, 0.068, 1.0), roughness=0.88, metallic=0.0)
