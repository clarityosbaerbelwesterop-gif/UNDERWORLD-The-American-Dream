"""Weapon grammar (P5, T-WPN-01): the 9 combat.json weapons as multi-part, rigged assets.

Contract = REQ-GP02-PISTOL (Docs/Handoffs/REQ_WPN_Pistol_01.md), the same one WPN_Pistol_01 meets:
  * origin at the grip (where the hand socket sits), barrel along Blender -Y = Godot +Z, up +Z
  * separate part objects with engine names: Frame, Slide (bolt/pump/charging handle), Magazine
    (box mag / revolver cylinder / tube), Barrel, Trigger, Hammer
  * empties SOCKET_Grip, SOCKET_Muzzle (+ SOCKET_Eject on firearms)
  * a small rigid rig (WpnRoot + SlideBone/MagBone/TrigBone[/HammerBone]) with actions
    A_<id>_Fire / A_<id>_Reload / A_<id>_Empty; the reload length comes from combat.json
    (`reload_time`), so animation and gameplay cannot drift apart
Original designs only (no real manufacturer's gun is reproduced).
"""
import json
import math
import os

import bpy
from mathutils import Matrix, Vector

from .handheld_finishes import FINISHES

AX_Y = (math.pi / 2, 0, 0)          # cylinder axis -> Y (barrels, tubes, scopes)
FPS = 30


# ------------------------------------------------------------------ helpers
def _ycyl(P, y0, y1, r, z, mat, x=0.0, segs=14, r2=None):
    P.cyl((x, (y0 + y1) / 2, z), r, abs(y1 - y0), mat, segs=segs, rot=AX_Y, radius2=r2)


def _prism_yz(P, outline, half_x, mat, bevel=0.0):
    """Flat part: polygon in the YZ plane (list of (y, z), CCW seen from +X) extruded +-half_x."""
    import bmesh as _bm
    area = sum(outline[i][0] * outline[(i + 1) % len(outline)][1] - outline[(i + 1) % len(outline)][0] * outline[i][1]
               for i in range(len(outline)))
    if area < 0:                       # make it CCW seen from +X so every face points outward
        outline = outline[::-1]
    before = set(P.bm.faces)
    L = [P.bm.verts.new((-half_x, y, z)) for (y, z) in outline]
    R = [P.bm.verts.new((half_x, y, z)) for (y, z) in outline]
    P.bm.faces.new(R)
    P.bm.faces.new(L[::-1])
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        P.bm.faces.new((L[i], L[j], R[j], R[i]))
    new = [f for f in P.bm.faces if f not in before]
    if bevel > 0:
        edges = list({e for f in new for e in f.edges})
        _bm.ops.bevel(P.bm, geom=edges, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        new = [f for f in P.bm.faces if f not in before]
    P._tag(new, mat)


def _trigger_guard(P, y_front, y_back, z_top, z_bot, mat):
    P.tube([(0, y_back, z_top), (0, y_back + 0.004, z_bot + 0.006), (0, (y_front + y_back) / 2, z_bot),
            (0, y_front, z_bot + 0.004), (0, y_front, z_top)], 0.003, mat, segs=6)


def _combat(repo_root, wid):
    try:
        with open(os.path.join(repo_root, "GodotProject", "Data", "Content", "combat.json"), encoding="utf-8") as f:
            return json.load(f)["weapons"].get(wid, {})
    except (OSError, KeyError, ValueError):
        return {}


def rig_and_sockets(P, objs, muzzle, eject=None, bones=None, actions=None):
    """Sockets + rigid rig. bones: {bone: (part, head, tail)}; actions: {suffix: (frames, {bone: [(f, delta)]})}."""
    sc = bpy.context.scene
    socks = [("SOCKET_Grip", (0, 0, 0)), ("SOCKET_Muzzle", muzzle)] + ([("SOCKET_Eject", eject)] if eject else [])
    for sname, loc in socks:
        s = bpy.data.objects.new(sname, None)
        s.empty_display_type, s.empty_display_size = "ARROWS", 0.03
        sc.collection.objects.link(s)
        s.parent, s.location = P.root, loc
    if not bones:
        return
    arm_d = bpy.data.armatures.new("WeaponRig")
    arm = bpy.data.objects.new("WeaponRig", arm_d)
    sc.collection.objects.link(arm)
    arm.parent = P.root
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    # every bone points along +Y with roll 0, so bone space == armature space: bone-parented parts
    # keep an identity local rotation (TRANSFORM_ROTATION) and the actions' deltas stay world-aligned
    rb = arm_d.edit_bones.new("WpnRoot")
    rb.head, rb.tail, rb.roll = (0, 0, 0), (0, 0.05, 0), 0.0
    for b, (_part, head, _tail) in bones.items():
        eb = arm_d.edit_bones.new(b)
        eb.head, eb.tail, eb.roll, eb.parent = head, (head[0], head[1] + 0.02, head[2]), 0.0, rb
    bpy.ops.object.mode_set(mode="OBJECT")
    # T-WPN-03: rigid parts are BONE-PARENTED, not skinned. With an Armature modifier the glTF
    # export (export_apply) baked the active action's pose into the mesh while the skin bound to the
    # rest pose - hammer/trigger rendered as a stretched bar in Godot. Bone children become
    # BoneAttachment3D in Godot and follow the actions rigidly.
    bpy.context.view_layer.update()
    for b, (part, _h, _t) in bones.items():
        ob = objs.get(part)
        if ob is None:
            continue
        mw = ob.matrix_world.copy()
        ob.parent = arm
        ob.parent_type = "BONE"
        ob.parent_bone = b
        bpy.context.view_layer.update()
        ob.matrix_world = mw
    arm.animation_data_create()
    for suffix, (frame_end, keys) in (actions or {}).items():
        act = bpy.data.actions.new(f"A_{P.name}_{suffix}")
        act.use_fake_user = True
        arm.animation_data.action = act
        for b, kfs in keys.items():
            pb = arm.pose.bones[b]
            R3 = pb.bone.matrix_local.to_3x3()
            for fr, delta in kfs:
                pb.location = R3.inverted() @ Vector(delta)
                pb.keyframe_insert("location", frame=fr, group=b)
            pb.location = (0, 0, 0)
        act.use_frame_range = True
        act.frame_start, act.frame_end = 0, frame_end
        act["loop"] = False
    first = next(iter(actions)) if actions else None
    if first:
        arm.animation_data.action = bpy.data.actions[f"A_{P.name}_{first}"]
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
    sc.frame_set(0)                                    # export in the rest pose (frame 0 of every action)


def _std_actions(reload_s, slide_travel, mag_out, extra_fire=None, pump_after=False):
    rf = max(12, int(round(reload_s * FPS)))
    fire = {"SlideBone": [(0, (0, 0, 0)), (1, (0, slide_travel, 0)), (3, (0, 0, 0))],
            "TrigBone": [(0, (0, 0, 0)), (1, (0, 0.005, 0)), (3, (0, 0, 0))]}
    if pump_after:                                    # pump: shot, then rack back and forward
        fire = {"TrigBone": [(0, (0, 0, 0)), (1, (0, 0.005, 0)), (3, (0, 0, 0))],
                "SlideBone": [(0, (0, 0, 0)), (6, (0, 0, 0)), (11, (0, slide_travel, 0)), (16, (0, 0, 0))]}
    if extra_fire:
        fire.update(extra_fire)
    fire_end = max(k[-1][0] for k in fire.values())
    a, b = int(rf * 0.2), int(rf * 0.35)
    c, d = int(rf * 0.6), int(rf * 0.72)
    reload = {"MagBone": [(0, (0, 0, 0)), (a, (0, 0, 0)), (b, mag_out), (c, mag_out), (d, (0, 0, 0)), (rf, (0, 0, 0))],
              "SlideBone": [(0, (0, 0, 0)), (int(rf * 0.8), (0, 0, 0)), (int(rf * 0.86), (0, slide_travel, 0)),
                            (int(rf * 0.92), (0, 0, 0)), (rf, (0, 0, 0))]}
    empty = {"SlideBone": [(0, (0, slide_travel, 0)), (2, (0, slide_travel, 0))]}
    return {"Fire": (fire_end, fire), "Reload": (rf, reload), "Empty": (2, empty)}


# ------------------------------------------------------------------ firearms
def _spline(pts, sub=5):
    """Closed Catmull-Rom through (y, z) points -> smooth outline (hero silhouettes, T-WPN-03)."""
    out = []
    n = len(pts)
    for i in range(n):
        p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        for k in range(sub):
            t = k / sub
            t2, t3 = t * t, t * t * t
            q = tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                             + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in (0, 1))
            if not out or math.dist(q, out[-1]) > 4e-4:        # no near-duplicate points (zero-area faces)
                out.append(q)
    if len(out) > 2 and math.dist(out[0], out[-1]) <= 4e-4:
        out.pop()
    return out


def _plate(P, outline, x_center, half_x, mat, bevel=0.0):
    """_prism_yz shifted to x_center (side plates, inlays)."""
    mk = P.mark()
    _prism_yz(P, outline, half_x, mat, bevel=bevel)
    P.transform_since(mk, lambda v: v + Vector((x_center, 0, 0)))


def _fluted_cylinder(P, y0, y1, R, z, flutes, depth, mat, segs=72):
    """Revolver cylinder along Y with `flutes` concave flutes between the chambers."""
    import bmesh as _bm
    before = set(P.bm.faces)
    rings = []
    for y in (y0, y1):
        ring = []
        for k in range(segs):
            a = math.tau * k / segs
            f = max(0.0, math.cos(flutes * (a + math.pi / flutes))) ** 6     # flute centred between chambers
            r = R - depth * f
            ring.append(P.bm.verts.new((math.cos(a) * r, y, z + math.sin(a) * r)))
        rings.append(ring)
    a, b = rings
    for k in range(segs):
        j = (k + 1) % segs
        P.bm.faces.new((a[k], a[j], b[j], b[k]))
    P.bm.faces.new(a[::-1])
    P.bm.faces.new(b)
    new = [f for f in P.bm.faces if f not in before]
    _bm.ops.recalc_face_normals(P.bm, faces=new)
    for f in new:
        f.smooth = True
    P._tag(new, mat)


# ------------------------------------------------------------------ T-WPN-04 detail library
def _rail(P, y0, y1, z, width, mat, x=0.0, up=True):
    """Picatinny-style rail along Y between y0 (front, more negative) and y1: base + real teeth
    (10 mm pitch, 5.3 mm crowns) so the bake gets the real rhythm, not a flat bar."""
    base_h = 0.006
    zc = z + (base_h / 2 if up else -base_h / 2)
    P.box((x, (y0 + y1) / 2, zc), (width * 0.78, abs(y1 - y0), base_h), mat, bevel=0.0006)
    n = int(abs(y1 - y0) / 0.01)
    for i in range(n):
        yy = min(y0, y1) + 0.005 + i * 0.01
        P.box((x, yy, z + (base_h + 0.0015 if up else -base_h - 0.0015)), (width, 0.0053, 0.003), mat, bevel=0.0004)


def _slotted_handguard(P, y0, y1, R, z, mat, inner_mat, sides=8, slot=0.030, gap=0.007, skip_top=True):
    """Free-float handguard: dark inner tube + `sides` flat panels split into segments; the gaps
    between segments read as machined slots (no boolean needed)."""
    _ycyl(P, y0, y1, R * 0.82, z, inner_mat, segs=sides)
    L = abs(y1 - y0)
    for k in range(sides):
        a = math.tau * (k + 0.5) / sides
        nx, nz = math.cos(a), math.sin(a)
        if skip_top and nz > 0.9:
            continue
        w = 2 * R * math.tan(math.pi / sides) * 1.02
        slotted = abs(nz) < 0.75                       # side panels get the slots
        segs = max(1, int(L / (slot + gap))) if slotted else 1
        seg_len = (L - (segs - 1) * gap) / segs if slotted else L
        for i in range(segs):
            yc = min(y0, y1) + seg_len / 2 + i * (seg_len + gap)
            mk = P.mark()
            P.box((0, yc, 0), (w, seg_len if slotted else L, 0.0035), mat, bevel=0.0005)
            ang = a - math.pi / 2
            def rot(v, ang=ang, nx=nx, nz=nz):
                x2 = v.x * math.cos(ang) - v.z * math.sin(ang)
                z2 = v.x * math.sin(ang) + v.z * math.cos(ang)
                return Vector((x2 + nx * R, v.y, z2 + nz * R + z))
            P.transform_since(mk, rot)
            if not slotted:
                break


def _flash_hider(P, y0, length, r, z, mat, prongs=4):
    """Prong flash hider: collar + `prongs` tines with gaps (muzzle end at y0 - length)."""
    _ycyl(P, y0, y0 - length * 0.35, r, z, mat, segs=14)
    for k in range(prongs):
        a = math.tau * k / prongs + math.pi / prongs
        cx, cz = math.cos(a) * r * 0.78, math.sin(a) * r * 0.78
        P.box((cx, y0 - length * 0.675, z + cz), (r * 0.55, length * 0.65, r * 0.55), mat, bevel=0.0006)


def _curved_mag(P, top_y, top_z, depth, curve, width, mat, base_mat, length=0.062, ribs=3):
    """Curved box magazine: stacked trapezoid slices following an arc, side ribs, base plate."""
    n = 6
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        za, zb = top_z - depth * t0, top_z - depth * t1
        ya, yb = top_y - curve * t0 * t0, top_y - curve * t1 * t1
        _prism_yz(P, [(ya, za), (ya - length, za), (yb - length, zb), (yb, zb)], width / 2, mat, bevel=0.0008)
    # continuous raised ribs following the curve, both sides
    for rk in range(ribs):
        f = (rk + 1) / (ribs + 1)
        for side in (-1, 1):
            pts = []
            for i in range(1, n):
                t = i / n
                pts.append((side * (width / 2 + 0.0008), top_y - curve * t * t - length * f, top_z - depth * t))
            P.tube(pts, 0.0014, mat, segs=5)
    yb = top_y - curve
    zb = top_z - depth
    P.box((0, yb - length / 2 - 0.002, zb - 0.005), (width + 0.006, length + 0.012, 0.01), base_mat, bevel=0.002)


def _pistol_grip(P, top_y, top_z, mat, h=0.105, rake=0.30, w=0.030):
    """Raked pistol grip with finger groove and palm swell (spline outline, rounded edges)."""
    k = math.tan(rake)
    pts = [(top_y - 0.004, top_z), (top_y + 0.036, top_z), (top_y + 0.040 + k * h * 0.5, top_z - h * 0.5),
           (top_y + 0.040 + k * h, top_z - h), (top_y + 0.006 + k * h, top_z - h - 0.004),
           (top_y + 0.002 + k * h * 0.66, top_z - h * 0.66), (top_y - 0.004 + k * h * 0.45, top_z - h * 0.45),
           (top_y + 0.001 + k * h * 0.25, top_z - h * 0.25)]
    _prism_yz(P, _spline(pts, 4), w / 2, mat, bevel=0.0025)


def _knob(P, center, r, depth, mat, axis="x", segs=14):
    rot = {"x": (0, math.pi / 2, 0), "y": AX_Y, "z": (0, 0, 0)}[axis]
    P.cyl(center, r, depth, mat, segs=segs, rot=rot)


def _red_dot(P, y, z, mat, lens_mat):
    """Tube red-dot on a cantilever riser: riser, tube body with hood, turrets, lens."""
    P.box((0, y, z + 0.008), (0.026, 0.05, 0.016), mat, bevel=0.0015)            # riser (clamps the rail)
    P.box((0.0145, y, z + 0.004), (0.004, 0.03, 0.010), mat, bevel=0.0008)        # clamp knob plate
    _knob(P, (0.018, y, z + 0.004), 0.0045, 0.004, mat)
    _ycyl(P, y + 0.026, y - 0.03, 0.0155, z + 0.034, mat, segs=18)               # tube
    _ycyl(P, y - 0.03, y - 0.042, 0.018, z + 0.034, mat, segs=18)                # objective bell
    _ycyl(P, y + 0.026, y + 0.034, 0.017, z + 0.034, mat, segs=18)               # ocular ring
    _knob(P, (0.0185, y - 0.002, z + 0.034), 0.008, 0.008, mat)                  # windage
    _knob(P, (0, y - 0.002, z + 0.053), 0.008, 0.008, mat, axis="z")             # elevation
    P.cyl((0, y - 0.0425, z + 0.034), 0.016, 0.0015, lens_mat, segs=18, rot=AX_Y)
    P.cyl((0, y + 0.0345, z + 0.034), 0.014, 0.0015, lens_mat, segs=18, rot=AX_Y)


def revolver(P, repo_root):
    """Hero double-action .357 revolver, 6" vent-rib barrel with full underlug, fluted cylinder,
    engraved side plates, ebony grip with gold-inlaid scrollwork, gold hammer/trigger/latch
    (T-WPN-03, original design - no real manufacturer's gun, no third-party engraving motif)."""
    P.part("Frame")
    frame = _spline([(0.036, 0.073), (0.000, 0.074), (-0.040, 0.074), (-0.060, 0.072), (-0.064, 0.060), (-0.064, 0.034),
                     (-0.058, 0.024), (-0.036, 0.019), (-0.004, 0.019), (0.022, 0.022), (0.036, 0.032), (0.044, 0.050),
                     (0.046, 0.064)], sub=4)
    _prism_yz(P, frame, 0.0105, "steel_bright", bevel=0.0012)
    side = _spline([(0.006, 0.064), (0.034, 0.065), (0.041, 0.050), (0.034, 0.030), (0.006, 0.027), (0.000, 0.045)], sub=4)
    for sx in (-1, 1):
        _plate(P, side, sx * 0.0109, 0.0005, "steel_engraved", bevel=0.0002)              # engraved side plates
        for (yy, zz) in ((0.010, 0.058), (0.030, 0.056), (0.020, 0.032)):                 # gold plate screws
            P.cyl((sx * 0.0116, yy, zz), 0.0018, 0.0012, "gold", segs=10, rot=(0, math.pi / 2, 0))
    P.box((0.0118, 0.004, 0.050), (0.003, 0.010, 0.006), "gold", bevel=0.0008)              # cylinder release latch
    grip = _spline([(0.044, 0.032), (0.022, 0.022), (0.016, 0.002), (0.011, -0.018), (0.018, -0.036), (0.013, -0.055),
                    (0.020, -0.075), (0.028, -0.092), (0.052, -0.096), (0.062, -0.062), (0.059, -0.020), (0.053, 0.012)], sub=5)
    _prism_yz(P, grip, 0.0165, "grip_engraved", bevel=0.004)
    P.cyl((0.0, 0.037, -0.030), 0.0045, 0.0345, "gold", segs=14, rot=(0, math.pi / 2, 0))     # grip medallions
    _trigger_guard(P, -0.034, 0.004, 0.021, -0.012, "steel_bright")
    P.part("Barrel")
    _ycyl(P, -0.062, -0.212, 0.0105, 0.058, "steel_bright", segs=24)
    _ycyl(P, -0.212, -0.216, 0.0105, 0.058, "steel_bright", segs=24, r2=0.0088)              # recessed crown
    _ycyl(P, -0.2155, -0.2165, 0.0046, 0.058, "gunmetal", segs=14)                          # bore
    P.box((0, -0.137, 0.046), (0.015, 0.150, 0.016), "steel_bright", bevel=0.003)            # full underlug
    _ycyl(P, -0.062, -0.212, 0.0078, 0.040, "steel_bright", segs=18)
    for k in range(8):                                                                        # ventilated rib
        y = -0.068 - k * 0.0185
        P.box((0, y - 0.006, 0.0695), (0.0095, 0.012, 0.004), "steel_bright", bevel=0.0006)
    P.box((0, -0.140, 0.0725), (0.0095, 0.150, 0.0018), "steel_bright")                       # rib top
    P.box((0, -0.204, 0.077), (0.0028, 0.010, 0.009), "steel_bright", bevel=0.0005)         # front sight blade
    P.box((0, -0.204, 0.0795), (0.0030, 0.004, 0.003), "paint_red")                          # sight insert
    P.box((0, 0.028, 0.0755), (0.010, 0.010, 0.004), "gunmetal", bevel=0.0008)              # rear sight
    P.part("Magazine")                                                                         # fluted cylinder
    _fluted_cylinder(P, -0.013, -0.056, 0.0205, 0.047, 6, 0.0032, "steel_bright")
    for k in range(6):
        a = k * math.tau / 6
        _ycyl(P, -0.0555, -0.0565, 0.0045, 0.047 + 0.0122 * math.sin(a), "gunmetal", x=0.0122 * math.cos(a), segs=10)
    _ycyl(P, -0.0125, -0.009, 0.0065, 0.047, "steel_bright", segs=14)                       # ratchet hub
    P.part("Hammer")                     # body inside the frame + spur curving back over the grip
    _prism_yz(P, _spline([(0.028, 0.058), (0.040, 0.056), (0.046, 0.066), (0.052, 0.074), (0.059, 0.079), (0.061, 0.084),
                          (0.053, 0.085), (0.043, 0.080), (0.034, 0.076), (0.028, 0.068)], sub=3), 0.0045, "gold", bevel=0.0004)
    P.part("Trigger")                    # wide, smooth-faced curved blade
    _prism_yz(P, _spline([(-0.002, 0.021), (-0.010, 0.016), (-0.016, 0.006), (-0.016, -0.004), (-0.010, -0.008),
                          (-0.006, -0.002), (-0.006, 0.008), (0.002, 0.018)], sub=3), 0.0040, "gold", bevel=0.0004)
    P.col_box((0, -0.07, 0.0), (0.04, 0.28, 0.18))
    c = _combat(repo_root, P.name)
    acts = _std_actions(float(c.get("reload_time", 2.4)), 0.0, (-0.03, 0.0, 0.0))
    acts["Fire"][1]["HammerBone"] = [(0, (0, 0, 0)), (1, (0, 0.012, -0.006)), (3, (0, 0, 0))]
    acts["Fire"][1].pop("SlideBone")
    acts["Reload"][1].pop("SlideBone")
    acts["Empty"] = (2, {"HammerBone": [(0, (0, 0, 0)), (2, (0, 0, 0))]})
    return dict(muzzle=(0, -0.216, 0.058), eject=(0.02, -0.034, 0.047),
                bones={"MagBone": ("Magazine", (0, -0.034, 0.047), (0, -0.054, 0.047)),
                       "TrigBone": ("Trigger", (0, -0.006, 0.01), (0, -0.006, -0.01)),
                       "HammerBone": ("Hammer", (0, 0.04, 0.07), (0, 0.04, 0.09))}, actions=acts)


def smg(P, repo_root):
    """Hero 9 mm SMG (T-WPN-04, original design): railed upper with a rounded nose, polymer lower
    with flared mag well, short slotted handguard, compensator, flip-up sights, folding skeleton
    stock, side charging handle, straight 30-rd magazine with ribs."""
    P.part("Frame")
    upper = [(0.066, 0.048), (0.066, 0.090), (-0.120, 0.090), (-0.128, 0.082), (-0.130, 0.056), (-0.122, 0.048)]
    _prism_yz(P, upper, 0.0165, "anodized", bevel=0.0012)
    _rail(P, -0.120, 0.064, 0.090, 0.021, "anodized")
    lower = [(0.066, 0.048), (0.066, 0.014), (0.044, 0.000), (-0.032, 0.000), (-0.040, -0.020), (-0.092, -0.024),
             (-0.096, -0.010), (-0.096, 0.048)]
    _prism_yz(P, lower, 0.0158, "polymer", bevel=0.0012)
    P.box((0, -0.066, -0.021), (0.034, 0.060, 0.006), "polymer", bevel=0.0012)                         # mag-well flare
    P.tube([(0, 0.004, -0.001), (0, 0.004, -0.019), (0, -0.016, -0.022), (0, -0.030, -0.018), (0, -0.032, -0.001)], 0.003, "polymer", segs=8)
    _pistol_grip(P, 0.004, 0.002, "polymer_grip", h=0.098, rake=0.26)
    P.box((-0.0175, 0.028, 0.030), (0.002, 0.014, 0.004), "anodized", bevel=0.0005)                    # selector
    P.box((0.0172, -0.002, 0.070), (0.0016, 0.040, 0.014), "polymer")                                   # ejection port
    P.box((-0.019, -0.060, 0.074), (0.006, 0.012, 0.010), "steel_bright", bevel=0.0012)                # side charging knob
    P.box((-0.0172, -0.040, 0.074), (0.0012, 0.062, 0.004), "polymer")                                  # charging slot
    _slotted_handguard(P, -0.128, -0.236, 0.022, 0.071, "parkerized", "polymer", slot=0.022, gap=0.006)
    _rail(P, -0.236, -0.128, 0.090, 0.021, "anodized")
    for y, h in ((0.050, 0.020), (-0.222, 0.024)):                                                       # flip-up sights
        P.box((0, y, 0.096 + h / 2), (0.018, 0.012, h), "anodized", bevel=0.0012)
        P.box((0, y, 0.096 + h + 0.002), (0.006, 0.006, 0.006), "steel_bright", bevel=0.0008)
    # folding skeleton stock (two struts + butt plate + hinge)
    P.box((0, 0.072, 0.066), (0.030, 0.012, 0.040), "anodized", bevel=0.002)                           # hinge block
    for zz in (0.080, 0.040):
        P.tube([(0, 0.078, zz), (0, 0.230, zz + (0.004 if zz > 0.06 else -0.006))], 0.0055, "anodized", segs=8)
    P.box((0, 0.236, 0.054), (0.036, 0.012, 0.090), "rubber", bevel=0.003)
    P.part("Barrel")
    _ycyl(P, -0.128, -0.262, 0.0085, 0.071, "parkerized", segs=14)
    _ycyl(P, -0.262, -0.298, 0.0125, 0.071, "parkerized", segs=14)                                     # compensator
    for k in range(3):
        P.box((0, -0.270 - k * 0.010, 0.0835), (0.008, 0.004, 0.004), "polymer")                         # ports
    P.part("Magazine")
    _curved_mag(P, -0.044, 0.010, 0.150, 0.010, 0.022, "polymer", "polymer", length=0.036, ribs=2)
    P.part("Slide")                                                                                    # bolt carrier (visible in port)
    P.box((0.0155, -0.002, 0.070), (0.002, 0.034, 0.010), "steel_bright", bevel=0.0006)
    P.part("Trigger")
    _prism_yz(P, _spline([(-0.006, 0.004), (-0.012, -0.012), (-0.010, -0.019), (-0.004, -0.010), (-0.002, 0.004)], 3), 0.0028, "steel_bright")
    P.col_box((0, -0.03, -0.02), (0.06, 0.56, 0.27))
    c = _combat(repo_root, P.name)
    return dict(muzzle=(0, -0.300, 0.071), eject=(0.022, -0.002, 0.07),
                bones={"SlideBone": ("Slide", (0.0155, -0.002, 0.070), (0.0155, 0.018, 0.070)),
                       "MagBone": ("Magazine", (0, -0.062, -0.02), (0, -0.062, -0.06)),
                       "TrigBone": ("Trigger", (0, -0.008, 0.0), (0, -0.008, -0.02))},
                actions=_std_actions(float(c.get("reload_time", 2.0)), 0.03, (0.0, -0.01, -0.17)))


def shotgun(P, repo_root):
    """Hero 12-gauge pump (T-WPN-04, original design): polished blued receiver with ejection and
    loading ports, ventilated rib + bead, tube magazine with cap, grooved walnut forend on action
    bars, walnut stock with comb, wrist and rubber pad, sling swivels."""
    P.part("Frame")
    rec = [(0.022, 0.030), (0.022, 0.086), (-0.010, 0.094), (-0.186, 0.094), (-0.190, 0.084), (-0.190, 0.030),
           (-0.150, 0.026), (-0.020, 0.026)]
    _prism_yz(P, rec, 0.0205, "blued", bevel=0.0018)
    P.box((0.0205, -0.090, 0.066), (0.0014, 0.070, 0.022), "polymer")                                  # ejection port
    P.box((0, -0.105, 0.025), (0.028, 0.110, 0.0016), "polymer")                                       # loading port
    P.box((0, -0.050, 0.020), (0.022, 0.090, 0.012), "blued", bevel=0.0015)                             # trigger plate
    P.tube([(0, 0.000, 0.016), (0, 0.000, -0.004), (0, -0.022, -0.008), (0, -0.044, -0.004), (0, -0.046, 0.016)], 0.0032, "blued", segs=8)
    P.cyl((0, -0.010, 0.092), 0.0045, 0.004, "steel_bright", segs=12)                                    # tang safety
    # walnut stock: narrow wrist behind the receiver, comb dropping below the rib line, heel/toe
    stock = _spline([(0.022, 0.086), (0.080, 0.070), (0.200, 0.062), (0.352, 0.058), (0.366, 0.052),
                     (0.366, -0.070), (0.350, -0.076), (0.200, -0.030), (0.110, -0.004), (0.070, 0.004),
                     (0.040, -0.002), (0.022, 0.028)], 4)
    _prism_yz(P, stock, 0.0200, "wood_stock", bevel=0.004)
    _plate(P, _spline([(0.030, 0.064), (0.075, 0.058), (0.078, 0.012), (0.034, 0.024)], 3), 0.0, 0.0212, "wood_stock", bevel=0.001)  # wrist checkering panel
    P.box((0, 0.372, -0.009), (0.042, 0.014, 0.134), "rubber", bevel=0.004)                             # recoil pad
    P.cyl((0, 0.300, -0.052), 0.004, 0.006, "steel_bright", segs=10)                                     # sling swivel stud
    P.part("Barrel")
    _ycyl(P, -0.190, -0.720, 0.0118, 0.072, "blued", segs=18)
    for k in range(18):                                                                                 # ventilated rib posts
        P.box((0, -0.205 - k * 0.029, 0.0855), (0.004, 0.006, 0.004), "blued")
    P.box((0, -0.455, 0.0895), (0.009, 0.512, 0.0025), "blued", bevel=0.0005)
    P.sphere((0, -0.712, 0.093), 0.0026, "steel_bright", segs=8, rings=4)                                # bead
    P.part("Magazine")
    _ycyl(P, -0.190, -0.640, 0.0112, 0.045, "blued", segs=16)
    _ycyl(P, -0.640, -0.662, 0.0128, 0.045, "blued", segs=16)                                           # cap
    P.cyl((0, -0.654, 0.031), 0.004, 0.006, "steel_bright", segs=10)                                     # front swivel
    P.part("Slide")                                                                                    # grooved walnut forend
    for k in range(9):
        y0 = -0.340 - k * 0.020
        _ycyl(P, y0, y0 - 0.015, 0.0225, 0.048, "wood_stock", segs=16)
        _ycyl(P, y0 - 0.015, y0 - 0.020, 0.0205, 0.048, "wood_stock", segs=16)
    for x in (-0.009, 0.009):
        P.box((x, -0.265, 0.040), (0.003, 0.150, 0.004), "blued")                                         # action bars
    P.part("Trigger")
    _prism_yz(P, _spline([(-0.016, 0.018), (-0.022, 0.002), (-0.020, -0.004), (-0.014, 0.004), (-0.012, 0.018)], 3), 0.003, "steel_bright")
    P.col_box((0, -0.17, 0.02), (0.06, 1.12, 0.2))
    c = _combat(repo_root, P.name)
    return dict(muzzle=(0, -0.722, 0.072), eject=(0.023, -0.09, 0.07),
                bones={"SlideBone": ("Slide", (0, -0.42, 0.048), (0, -0.44, 0.048)),
                       "MagBone": ("Magazine", (0, -0.6, 0.045), (0, -0.62, 0.045)),
                       "TrigBone": ("Trigger", (0, -0.016, 0.012), (0, -0.016, -0.008))},
                actions=_std_actions(float(c.get("reload_time", 3.0)), 0.085, (0.0, 0.0, 0.0), pump_after=True))


def rifle(P, repo_root):
    """Hero 5.56 carbine (T-WPN-04, original design): two-piece anodised receiver with forward assist,
    ejection port + dust cover, brass deflector, full-length toothed top rail, free-float slotted
    handguard in flat dark earth, pinned gas block, 4-prong flash hider, cantilever red-dot,
    stippled raked grip, adjustable stock with cheek weld + rubber pad, curved ribbed 30-rd magazine."""
    P.part("Frame")
    # lower receiver (spline side profile): rear take-down lug, trigger housing, flared mag well
    # crisp machined outlines (polygons + small bevel): Catmull-Rom rounded the receiver into a blob
    lower = [(0.074, 0.050), (0.074, 0.016), (0.062, 0.004), (0.040, 0.000), (0.004, 0.000), (-0.050, 0.000),
             (-0.056, -0.010), (-0.060, -0.030), (-0.130, -0.034), (-0.132, -0.026), (-0.126, 0.050)]
    _prism_yz(P, lower, 0.016, "anodized", bevel=0.0012)
    _plate(P, [(-0.062, 0.040), (-0.122, 0.040), (-0.124, -0.026), (-0.064, -0.026)], 0.0, 0.0170, "anodized", bevel=0.0008)  # mag-well bevel panels
    P.box((0, -0.095, -0.031), (0.036, 0.074, 0.006), "anodized", bevel=0.0012)                          # flared mag-well lip
    # integral trigger guard (sweep) + selector, mag release, bolt catch
    P.tube([(0, 0.004, -0.001), (0, 0.004, -0.020), (0, -0.020, -0.024), (0, -0.046, -0.022), (0, -0.050, -0.004)], 0.0032, "anodized", segs=8)
    P.cyl((-0.0172, 0.030, 0.030), 0.0045, 0.003, "anodized", segs=12, rot=(0, math.pi / 2, 0))
    P.box((-0.019, 0.022, 0.030), (0.002, 0.016, 0.0045), "anodized", bevel=0.0006)                  # selector lever
    P.cyl((0.0172, -0.038, 0.022), 0.0042, 0.003, "steel_bright", segs=12, rot=(0, math.pi / 2, 0))  # mag release
    P.box((-0.0172, -0.040, 0.040), (0.003, 0.018, 0.010), "anodized", bevel=0.0008)                # bolt catch
    _pistol_grip(P, 0.004, 0.002, "polymer_grip")
    # upper receiver: body, forward assist, ejection port, dust cover, brass deflector
    upper = [(0.076, 0.050), (0.076, 0.092), (-0.136, 0.092), (-0.136, 0.058), (-0.130, 0.050)]
    _prism_yz(P, upper, 0.0165, "anodized", bevel=0.0012)
    P.box((0, -0.050, 0.050), (0.026, 0.150, 0.006), "anodized", bevel=0.0008)                           # receiver seam / pivot band
    _rail(P, -0.134, 0.076, 0.092, 0.021, "anodized")
    _ycyl(P, 0.034, 0.010, 0.0062, 0.074, "anodized", x=0.019, segs=12)                              # forward assist
    _knob(P, (0.0205, 0.036, 0.074), 0.0068, 0.006, "steel_bright", axis="y")
    P.box((0.0172, -0.032, 0.072), (0.0016, 0.052, 0.016), "polymer")                                # open ejection port (dark)
    P.box((0.0186, -0.032, 0.064), (0.0012, 0.056, 0.006), "anodized", bevel=0.0004)                 # dust cover (open, hinged low)
    _plate(P, [(0.006, 0.090), (-0.004, 0.090), (-0.002, 0.066), (0.008, 0.066)], 0.020, 0.003, "anodized", bevel=0.0008)  # deflector
    # buffer tube + stock with cheek weld, sling points, adjustment lever, rubber pad
    _ycyl(P, 0.076, 0.300, 0.0145, 0.072, "anodized", segs=16)
    for yy in (0.18, 0.20, 0.22, 0.24, 0.26):
        P.box((0, yy, 0.0575), (0.006, 0.003, 0.003), "parkerized")                                    # position notches
    # stock: body around the tube, cheek riser on top, angled lower strut, hollow-looking side recess
    P.box((0, 0.232, 0.072), (0.036, 0.130, 0.040), "cerakote_fde", bevel=0.005)                       # tube housing
    _prism_yz(P, [(0.178, 0.094), (0.296, 0.104), (0.304, 0.096), (0.300, 0.086), (0.186, 0.084)], 0.0175, "cerakote_fde", bevel=0.003)  # cheek riser
    _prism_yz(P, [(0.262, 0.056), (0.302, 0.060), (0.304, -0.040), (0.290, -0.046), (0.252, 0.030)], 0.0175, "cerakote_fde", bevel=0.003)  # butt strut
    _plate(P, [(0.205, 0.084), (0.262, 0.084), (0.262, 0.060), (0.205, 0.060)], 0.0, 0.0182, "polymer", bevel=0.001)  # side recess
    P.box((0, 0.310, 0.030), (0.040, 0.010, 0.150), "rubber", bevel=0.003)                            # butt pad
    P.box((0, 0.205, 0.050), (0.010, 0.030, 0.008), "anodized", bevel=0.001)                          # lever
    P.cyl((0.021, 0.272, 0.070), 0.0055, 0.004, "steel_bright", segs=12, rot=(0, math.pi / 2, 0))    # QD sling cup
    # handguard (free float) with continued top rail
    _slotted_handguard(P, -0.136, -0.420, 0.026, 0.074, "cerakote_fde", "polymer")
    _rail(P, -0.420, -0.136, 0.092, 0.021, "anodized")
    _rail(P, -0.410, -0.300, 0.048, 0.021, "anodized", up=False)                                      # bottom rail for a grip
    _red_dot(P, -0.030, 0.1005, "anodized", "lens")
    P.part("Barrel")
    _ycyl(P, -0.136, -0.522, 0.0092, 0.074, "parkerized", segs=16)
    P.box((0, -0.432, 0.074), (0.026, 0.020, 0.024), "parkerized", bevel=0.002)                        # gas block (exposed)
    for yy in (-0.426, -0.438):
        _knob(P, (0.0, yy, 0.084), 0.0018, 0.03, "steel_bright", axis="x")                            # taper pins
    _flash_hider(P, -0.522, 0.048, 0.0115, 0.074, "parkerized")
    P.part("Magazine")
    _curved_mag(P, -0.058, 0.016, 0.170, 0.046, 0.024, "anodized", "polymer")
    P.part("Slide")                                                                                    # T charging handle
    P.box((0, 0.084, 0.096), (0.012, 0.024, 0.006), "anodized", bevel=0.0008)
    P.box((0, 0.098, 0.096), (0.040, 0.008, 0.008), "anodized", bevel=0.0015)
    P.part("Trigger")
    _prism_yz(P, _spline([(-0.006, 0.004), (-0.012, -0.012), (-0.010, -0.020), (-0.004, -0.010), (-0.002, 0.004)], 3), 0.0028, "steel_bright")
    P.col_box((0, -0.12, 0.0), (0.06, 0.95, 0.32))
    c = _combat(repo_root, P.name)
    return dict(muzzle=(0, -0.570, 0.074), eject=(0.02, -0.032, 0.072),
                bones={"SlideBone": ("Slide", (0, 0.090, 0.096), (0, 0.110, 0.096)),
                       "MagBone": ("Magazine", (0, -0.088, -0.03), (0, -0.098, -0.07)),
                       "TrigBone": ("Trigger", (0, -0.008, -0.004), (0, -0.008, -0.02))},
                actions=_std_actions(float(c.get("reload_time", 2.4)), 0.06, (0.0, 0.03, -0.20)))


def sniper(P, repo_root):
    """Hero bolt-action precision rifle (T-WPN-04, original design): OD chassis with adjustable cheek
    riser and butt, round action with a scope rail, 5-25x scope (sunshade, three turrets, throw
    lever, ringed mounts), fluted heavy barrel, ported brake, detachable box mag, folded bipod."""
    P.part("Frame")
    # modern skeleton chassis: forend + action bed, vertical grip, top strip, lower strip, butt
    forend = [(-0.420, 0.064), (-0.020, 0.064), (0.040, 0.050), (0.040, 0.018), (-0.010, 0.010), (-0.420, 0.034)]
    _prism_yz(P, forend, 0.0235, "cerakote_od", bevel=0.003)
    _pistol_grip(P, 0.010, 0.012, "polymer_grip", h=0.100, rake=0.10, w=0.032)
    _prism_yz(P, [(0.040, 0.050), (0.300, 0.060), (0.300, 0.036), (0.040, 0.030)], 0.0175, "cerakote_od", bevel=0.003)   # top strip
    _prism_yz(P, [(0.060, -0.046), (0.290, -0.062), (0.290, -0.040), (0.070, -0.026)], 0.0160, "cerakote_od", bevel=0.003)  # lower strip
    _prism_yz(P, [(0.040, 0.020), (0.060, 0.020), (0.074, -0.046), (0.052, -0.046)], 0.0160, "cerakote_od", bevel=0.002)    # grip-to-lower brace
    _prism_yz(P, [(0.280, 0.064), (0.304, 0.064), (0.304, -0.066), (0.280, -0.066)], 0.0200, "cerakote_od", bevel=0.003)   # butt frame
    for y in (0.170, 0.250):                                                                           # cheek riser posts
        P.cyl((0, y, 0.068), 0.0035, 0.016, "steel_bright", segs=10)
    P.box((0, 0.210, 0.081), (0.034, 0.140, 0.012), "cerakote_od", bevel=0.004)                         # cheek riser
    P.box((0, 0.312, -0.001), (0.044, 0.014, 0.130), "rubber", bevel=0.004)                             # butt pad
    P.box((0, 0.230, -0.074), (0.012, 0.040, 0.018), "anodized", bevel=0.002)                           # rear monopod
    _rail(P, -0.400, -0.120, 0.034, 0.021, "anodized", up=False)                                        # bipod rail
    P.tube([(0, 0.004, -0.001), (0, 0.004, -0.018), (0, -0.020, -0.022), (0, -0.044, -0.018), (0, -0.046, -0.001)], 0.0032, "anodized", segs=8)
    _ycyl(P, 0.060, -0.170, 0.0185, 0.082, "anodized", segs=20)                                         # action
    _rail(P, -0.170, 0.058, 0.101, 0.021, "anodized")
    # scope 5-25x: rings, tube, objective bell + sunshade, ocular, turrets, throw lever
    for y in (0.010, -0.110):
        P.box((0, y, 0.120), (0.030, 0.018, 0.028), "anodized", bevel=0.002)
        _ycyl(P, y + 0.009, y - 0.009, 0.020, 0.150, "anodized", segs=20)
    _ycyl(P, 0.080, -0.200, 0.0152, 0.150, "anodized", segs=24)
    _ycyl(P, -0.200, -0.260, 0.0152, 0.150, "anodized", segs=24, r2=0.027)
    _ycyl(P, -0.260, -0.330, 0.027, 0.150, "anodized", segs=24)                                         # sunshade
    _ycyl(P, 0.080, 0.130, 0.020, 0.150, "anodized", segs=24)                                           # ocular
    for k in range(8):
        _ycyl(P, 0.088 + k * 0.004, 0.090 + k * 0.004, 0.0212, 0.150, "anodized", segs=24)              # diopter ribs
    P.cyl((0, -0.050, 0.178), 0.012, 0.024, "anodized", segs=20)                                         # elevation turret
    P.cyl((0.027, -0.050, 0.150), 0.011, 0.020, "anodized", segs=20, rot=(0, math.pi / 2, 0))           # windage
    P.cyl((-0.025, -0.050, 0.150), 0.009, 0.016, "anodized", segs=20, rot=(0, math.pi / 2, 0))          # parallax
    P.box((0.020, 0.118, 0.150), (0.016, 0.006, 0.004), "anodized", bevel=0.001)                         # throw lever
    P.cyl((0, -0.331, 0.150), 0.025, 0.002, "lens", segs=24, rot=AX_Y)
    P.cyl((0, 0.131, 0.150), 0.018, 0.002, "lens", segs=24, rot=AX_Y)
    # folded bipod
    P.box((0, -0.380, 0.024), (0.034, 0.030, 0.016), "anodized", bevel=0.002)
    for x in (-0.010, 0.010):
        P.tube([(x, -0.390, 0.018), (x, -0.560, 0.030)], 0.0055, "anodized", segs=8)
        P.tube([(x, -0.560, 0.030), (x, -0.600, 0.032)], 0.0045, "rubber", segs=8)
    P.part("Barrel")
    _fluted_cylinder(P, -0.420, -0.760, 0.0128, 0.082, 6, 0.0022, "parkerized", segs=48)
    _ycyl(P, -0.170, -0.420, 0.0135, 0.082, "parkerized", segs=20)
    _ycyl(P, -0.760, -0.830, 0.0150, 0.082, "parkerized", segs=16)                                       # brake
    for k in range(3):
        for x in (-0.0152, 0.0152):
            P.box((x, -0.775 - k * 0.018, 0.082), (0.004, 0.010, 0.016), "polymer")                      # ports
    P.part("Magazine")
    P.box((0, -0.066, 0.004), (0.028, 0.070, 0.050), "anodized", bevel=0.002)
    P.box((0, -0.066, -0.024), (0.032, 0.074, 0.008), "polymer", bevel=0.002)
    P.part("Slide")                                                                                    # bolt + handle + knob
    _ycyl(P, 0.064, 0.030, 0.008, 0.096, "steel_bright", segs=14)
    P.tube([(0.012, 0.040, 0.090), (0.040, 0.044, 0.066)], 0.0042, "steel_bright", segs=8)
    P.sphere((0.044, 0.045, 0.062), 0.010, "polymer_grip", segs=12, rings=8)
    P.part("Trigger")
    _prism_yz(P, _spline([(-0.006, 0.004), (-0.012, -0.012), (-0.010, -0.019), (-0.004, -0.010), (-0.002, 0.004)], 3), 0.0028, "steel_bright")
    P.col_box((0, -0.24, 0.05), (0.08, 1.2, 0.26))
    c = _combat(repo_root, P.name)
    return dict(muzzle=(0, -0.832, 0.082), eject=(0.02, -0.03, 0.09),
                bones={"SlideBone": ("Slide", (0.03, 0.044, 0.07), (0.03, 0.064, 0.07)),
                       "MagBone": ("Magazine", (0, -0.066, -0.01), (0, -0.066, -0.04)),
                       "TrigBone": ("Trigger", (0, -0.008, 0.004), (0, -0.008, -0.014))},
                actions=_std_actions(float(c.get("reload_time", 3.2)), 0.07, (0.0, 0.0, -0.09), pump_after=True))


# ------------------------------------------------------------------ melee + throwables
def knife(P, repo_root):
    """Hero fixed-blade combat knife (T-WPN-05, original design): clip-point blade with a thick
    spine, primary bevel and fuller, finger choil, double guard, stippled handle with palm swell,
    pommel with lanyard hole."""
    P.part("Frame")
    # blade: spine plate (thick) + bevel plates thinning to the edge + fuller groove
    blade = _spline([(-0.066, 0.016), (-0.150, 0.016), (-0.196, 0.012), (-0.236, 0.001), (-0.212, -0.006),
                     (-0.150, -0.014), (-0.078, -0.015), (-0.072, -0.008), (-0.066, -0.010)], 4)
    _prism_yz(P, blade, 0.0012, "knife_blade", bevel=0.0003)
    _plate(P, [(-0.068, 0.0155), (-0.150, 0.0155), (-0.150, 0.004), (-0.068, 0.004)], 0.0, 0.0024, "knife_guard", bevel=0.0005)  # spine
    for sx in (-1, 1):
        _plate(P, [(-0.084, 0.0085), (-0.168, 0.0085), (-0.168, 0.0055), (-0.084, 0.0055)], sx * 0.0013, 0.0004, "knife_groove")  # fuller
    # guard + handle + pommel
    _prism_yz(P, _spline([(-0.058, 0.026), (-0.066, 0.026), (-0.066, -0.030), (-0.058, -0.034), (-0.054, -0.012), (-0.056, 0.012)], 3), 0.010, "knife_guard", bevel=0.0012)
    handle = _spline([(-0.056, 0.014), (-0.010, 0.016), (0.030, 0.019), (0.058, 0.016), (0.060, -0.016), (0.030, -0.020),
                      (0.004, -0.015), (-0.020, -0.019), (-0.040, -0.015), (-0.056, -0.016)], 4)
    _prism_yz(P, handle, 0.0125, "knife_grip", bevel=0.004)
    P.box((0, 0.068, 0.0), (0.026, 0.016, 0.034), "knife_guard", bevel=0.003)                     # pommel
    P.tube([(0.0, 0.076 + 0.006 * math.cos(t), 0.006 * math.sin(t)) for t in [k * math.tau / 12 for k in range(13)]], 0.0016, "steel_bright", segs=5)
    P.col_box((0, -0.08, 0.0), (0.04, 0.32, 0.06))
    return dict(muzzle=(0, -0.236, 0.0))


def bat(P, repo_root):
    """Ash baseball bat 0.84 m with taped handle; origin at the hands."""
    import mathutils
    P.part("Frame")
    mk = P.mark()
    P.lathe([(0.0, -0.1), (0.022, -0.098), (0.024, -0.09), (0.014, -0.082), (0.0125, 0.05), (0.016, 0.25),
             (0.031, 0.5), (0.033, 0.7), (0.03, 0.735), (0.0, 0.74)], "bat_ash", segs=16)
    P.transform_since(mk, lambda co: mathutils.Vector((co.x, -co.z, co.y)))
    mk = P.mark()
    P.lathe([(0.0136, -0.08), (0.0136, 0.1)], "bat_tape", segs=16, cap_top=False, cap_bottom=False)
    P.transform_since(mk, lambda co: mathutils.Vector((co.x, -co.z, co.y)))
    P.col_box((0, -0.32, 0.0), (0.07, 0.85, 0.07))
    return dict(muzzle=(0, -0.74, 0.0))


def grenade(P, repo_root):
    """Hero fragmentation grenade (T-WPN-05, original design): OD ovoid body with segmented frag
    grooves, threaded neck, chrome fuze head with striker, spoon (Trigger part), split pin + ring."""
    P.part("Frame")
    # ovoid body as stacked rings with a groove every other band (frag pattern)
    prof = [(0.0, -0.036)]
    bands = 9
    for i in range(1, bands):
        t = i / bands
        z = -0.036 + 0.070 * t
        r = 0.033 * math.sin(math.pi * (0.06 + 0.88 * t)) ** 0.8
        prof.append((r * (0.93 if i % 2 == 0 else 1.0), z))
    prof.append((0.0, 0.034))
    P.lathe(prof, "cerakote_od", segs=24)
    P.cyl((0, 0, 0.038), 0.0105, 0.010, "anodized", segs=16)                                            # neck
    P.cyl((0, 0, 0.049), 0.0125, 0.014, "steel_bright", segs=16)                                         # fuze head
    P.cyl((0, 0, 0.058), 0.0060, 0.006, "steel_bright", segs=12)
    P.tube([(0.012, 0, 0.051), (0.024, 0.0, 0.051)], 0.0022, "steel_bright", segs=6)                    # pin
    P.tube([(0.024 + 0.009 * math.cos(a), 0.009 * math.sin(a), 0.051) for a in [k * math.tau / 14 for k in range(15)]], 0.0016, "steel_bright", segs=5)
    P.part("Trigger")                                                                                   # spoon
    P.tube([(0.0, 0.0, 0.060), (-0.013, 0.0, 0.060), (-0.031, 0.0, 0.036), (-0.037, 0.0, 0.0), (-0.033, 0.0, -0.026)], 0.0045, "cerakote_od", segs=6)
    P.col_box((0, 0, 0.005), (0.07, 0.07, 0.1))
    return dict(muzzle=(0, 0, 0.06))


def molotov(P, repo_root):
    """Glass bottle with fuel and a soaked rag fuse."""
    P.part("Frame")
    P.lathe([(0.0, -0.11), (0.036, -0.108), (0.038, -0.1), (0.038, 0.04), (0.03, 0.065), (0.013, 0.085), (0.013, 0.12),
             (0.015, 0.122), (0.015, 0.128), (0.0, 0.129)], "glass_bottle", segs=16)
    P.tube([(0.0, 0.0, 0.125), (0.004, -0.004, 0.15), (0.012, -0.01, 0.17), (0.02, -0.022, 0.16), (0.024, -0.03, 0.13)], 0.008, "rag", segs=7)
    P.label((0.0, -0.0385, -0.03), (0.05, 0.06), "label:BottleLabel:SUNDOWN|f4e6c0|6b2a12|128x160")
    P.col_box((0, 0, 0.01), (0.08, 0.08, 0.26))
    return dict(muzzle=(0.024, -0.03, 0.13), hero=False)   # glass + fuel need alpha blending: no atlas bake


WEAPONS = {
    "WPN_Revolver_01": revolver,
    "WPN_SMG_01": smg,
    "WPN_Shotgun_01": shotgun,
    "WPN_Rifle_01": rifle,
    "WPN_Sniper_01": sniper,
    "WPN_Knife_01": knife,
    "WPN_Bat_01": bat,
    "WPN_Grenade_01": grenade,
    "WPN_Molotov_01": molotov,
}


def build_weapons(repo_root, only=None, cache_dir=None):
    from . import kit
    # Weapon-specific material registrations stay in the weapon generator. The
    # shared LA prop kit remains owned by the environment lane.
    kit.MATERIALS.update({
        "bat_ash": ("gen:ash", (0.74, 0.53, 0.32), 0.40, 0.0, 0.0, 0.65),
        "bat_tape": ("gen:tape", (0.14, 0.13, 0.12), 0.08, 0.0, 0.0, 0.85),
        "knife_grip": ("gen:stipple", (0.16, 0.17, 0.16), 0.04, 0.0, 0.0, 1.0),
        "knife_blade": ("gen:satin", (0.80, 0.81, 0.83), 0.12, 1.0, 0.0, 0.6),
        "knife_guard": ("gen:oxide", (0.29, 0.30, 0.32), 0.09, 0.85, 0.0, 0.6),
        "knife_groove": ("gen:oxide", (0.20, 0.21, 0.23), 0.09, 0.80, 0.0, 0.4),
    })
    kit.GENERATED.update(FINISHES)
    cache_dir = cache_dir or os.environ.get("UWP_CACHE") or os.path.join(repo_root, ".cache", "uwp_sources")
    names = list(WEAPONS) if not only else [n.strip() for n in only.split(",")]
    bad = [n for n in names if n not in WEAPONS]
    if bad:
        raise SystemExit(f"[WEAPONS] unknown id(s): {bad}; known: {sorted(WEAPONS)}")
    out = []
    for n in names:
        P = kit.Prop(n, "Weapons", cache_dir)
        spec = WEAPONS[n](P, repo_root)
        hero = spec.pop("hero", True) and os.environ.get("UWP_HERO_BAKE", "1") != "0"
        bevel = spec.pop("bevel_w", 0.0007)

        def _before(P_, objs, spec=spec, hero=hero, bevel=bevel):
            if hero:   # T-WPN-03: hero-pistol method (HP bevel bake, edge wear, AO -> one D/N/ORM material)
                from ..bake.hero_bake import hero_bake
                hero_bake(P_.name, objs, out_size=1024, bevel_w=bevel)
            rig_and_sockets(P_, objs, **spec)
        out.append(P.finish(repo_root, ground=False, before_save=_before))
    return out
