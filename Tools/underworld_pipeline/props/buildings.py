"""Building grammar (P3, T-BLDG-01): LA facades from a few rules instead of hand-placed boxes.

Grammar (Houdini/Geometry-Nodes style, plain bmesh):
  building = footprint (w x d) + floors (n x h) + per-wall bays
  wall     = outer face with real openings (reveals of `depth`), filled by glass/door/roll-up
             quads set back in the reveal, sills under windows
  floor    = string course band at every floor line (reads as storeys at distance)
  roof     = flat gravel slab + parapet + cap | hip roof with clay tiles | barrel vault
  extras   = awnings, fire escapes, balconies + railings, signs (label atlas), rooftop units
Front = -Y (TD-004). No interiors: buildings are closed volumes, the glass is dark.
Every name and brand is invented for UNDERWORLD.
"""
import math

from mathutils import Vector

TAU = math.tau


# ------------------------------------------------------------------ frame helpers
def _frame(side, w, d):
    """(origin, normal, length) of a wall seen from outside; u runs to the viewer's right."""
    return {
        "front": ((-w / 2, -d / 2, 0.0), (0, -1, 0), w),
        "right": ((w / 2, -d / 2, 0.0), (1, 0, 0), d),
        "back": ((w / 2, d / 2, 0.0), (0, 1, 0), w),
        "left": ((-w / 2, d / 2, 0.0), (-1, 0, 0), d),
    }[side]


def _P(origin, normal):
    o, n = Vector(origin), Vector(normal).normalized()
    up = Vector((0, 0, 1))
    u = up.cross(n).normalized()
    return (lambda uu, vv, dd=0.0: o + u * uu + up * vv - n * dd), u, n


def _yaw(u):
    return math.atan2(u.y, u.x)


def bays(length, n, win_w, margin=None):
    """Centres of n evenly spaced bays along a wall."""
    m = margin if margin is not None else (length - n * win_w) / (n + 1)
    step = (length - 2 * m - win_w) / max(1, n - 1) if n > 1 else 0
    return [m + win_w / 2 + i * step for i in range(n)] if n > 1 else [length / 2]


def facade(Pb, side, w, d, height, mat, openings, depth=0.22, reveal="concrete_wall", sills=True):
    """openings: [(u0, u1, v0, v1, kind)], kind in glass|door|rollup|store|curtain|dark|open (no fill)."""
    origin, normal, length = _frame(side, w, d)
    Pb.wall(origin, normal, length, height, mat, [o[:4] for o in openings], reveal_mat=reveal, depth=depth)
    P, u, n = _P(origin, normal)
    fills = {"glass": "window_glass", "store": "window_glass", "door": "metal_dark", "rollup": "rollup_door",
             "curtain": "curtain_glass", "dark": "metal_dark", "wood_door": "wood",
             "shop": "store_glass"}                           # T-OW-19: panes of a shop one can walk into
    for (u0, u1, v0, v1, kind) in openings:
        dd = depth - 0.01
        if kind == "open":                                 # T-LOOK-07: a real walk-through doorway
            continue
        Pb.quad(P(u0, v0, dd), P(u1, v0, dd), P(u1, v1, dd), P(u0, v1, dd), fills[kind])
        if kind == "glass" and sills:
            c = P((u0 + u1) / 2, v0 - 0.035, -0.04)
            Pb.box(tuple(c), (u1 - u0 + 0.12, 0.10, 0.07), "concrete" if reveal == "concrete" else "concrete_wall", rot=(0, 0, _yaw(u)))
        if kind in ("glass", "store", "shop"):             # mullion
            if u1 - u0 > 1.6:
                for k in range(1, int((u1 - u0) / 1.2) + 1):
                    um = u0 + (u1 - u0) * k / (int((u1 - u0) / 1.2) + 1)
                    c = P(um, (v0 + v1) / 2, dd - 0.03)
                    Pb.box(tuple(c), (0.05, 0.05, v1 - v0), "metal_dark", rot=(0, 0, _yaw(u)))
            if kind == "glass" and v1 - v0 > 1.3:
                c = P((u0 + u1) / 2, v0 + (v1 - v0) * 0.62, dd - 0.03)
                Pb.box(tuple(c), (u1 - u0, 0.05, 0.05), "metal_dark", rot=(0, 0, _yaw(u)))
    return P, u, n, length


def band(Pb, w, d, z, mat, proud=0.05, h=0.14, sides=("front", "right", "back", "left")):
    """String course / cornice band around the building at height z."""
    for s in sides:
        origin, normal, length = _frame(s, w, d)
        P, u, n = _P(origin, normal)
        c = P(length / 2, z, -proud / 2)
        # butt joints: two overlapping bands share faces, and those showed as black corners (T-LOOK-13)
        over = 2 * proud if s in ("front", "back") else 0.0
        Pb.box(tuple(c), (length + over, proud, h), mat, rot=(0, 0, _yaw(u)))


def flat_roof(Pb, w, d, h, parapet=0.9, wall_mat="concrete_wall", cap="concrete_wall"):
    Pb.quad((-w / 2, -d / 2, h), (w / 2, -d / 2, h), (w / 2, d / 2, h), (-w / 2, d / 2, h), "roof_gravel")
    t = 0.22
    for (cx, cy, sx, sy) in ((0, -d / 2 + t / 2, w, t), (0, d / 2 - t / 2, w, t), (-w / 2 + t / 2, 0, t, d - 2 * t), (w / 2 - t / 2, 0, t, d - 2 * t)):
        Pb.box((cx, cy, h + parapet / 2), (sx, sy, parapet), wall_mat)
        Pb.box((cx, cy, h + parapet + 0.04), (sx + 0.06, sy + (0.06 if sx > sy else -0.06), 0.08), cap)      # butt joints, see band()


def hip_roof(Pb, w, d, h, rise, overhang=0.55, mat="roof_tiles"):
    W, D = w + 2 * overhang, d + 2 * overhang
    rx = max(0.0, W / 2 - D / 2)
    z1 = h + rise
    Pb.quad((-W / 2, -D / 2, h), (W / 2, -D / 2, h), (rx, 0, z1), (-rx, 0, z1), mat)
    Pb.quad((W / 2, D / 2, h), (-W / 2, D / 2, h), (-rx, 0, z1), (rx, 0, z1), mat)
    _tri(Pb, (W / 2, -D / 2, h), (W / 2, D / 2, h), (rx, 0, z1), mat)
    _tri(Pb, (-W / 2, D / 2, h), (-W / 2, -D / 2, h), (-rx, 0, z1), mat)
    Pb.quad((-W / 2, D / 2, h - 0.01), (W / 2, D / 2, h - 0.01), (W / 2, -D / 2, h - 0.01), (-W / 2, -D / 2, h - 0.01), "plaster_white")  # soffit
    for (cx, cy, sx, sy) in ((0, -D / 2, W, 0.04), (0, D / 2, W, 0.04), (-W / 2, 0, 0.04, D), (W / 2, 0, 0.04, D)):
        Pb.box((cx, cy, h - 0.08), (sx, sy, 0.18), "metal_dark")                                         # fascia


def _tri(Pb, a, b, c, mat):
    before = set(Pb.bm.faces)
    Pb.bm.faces.new([Pb.bm.verts.new(Vector(p)) for p in (a, b, c)])
    Pb._tag(Pb._new_faces(before), mat)


def awning(Pb, P, u, u0, u1, z, depth=1.4, drop=0.45, mat="canvas"):
    a, b = P(u0 - 0.1, z, 0.0), P(u1 + 0.1, z, 0.0)
    c, d_ = P(u1 + 0.1, z - drop, -depth), P(u0 - 0.1, z - drop, -depth)
    Pb.quad(tuple(d_), tuple(c), tuple(b), tuple(a), mat)               # top (seen from above/front)
    Pb.quad(tuple(a), tuple(b), tuple(c), tuple(d_), mat)               # underside
    Pb.box(tuple(P((u0 + u1) / 2, z - drop - 0.12, -depth)), (u1 - u0 + 0.2, 0.02, 0.25), mat, rot=(0, 0, _yaw(u)))  # valance


def sign(Pb, P, u, uc, z, w, h, label, proud=0.08, mat="metal_dark"):
    Pb.box(tuple(P(uc, z, -proud / 2)), (w, proud, h), mat, rot=(0, 0, _yaw(u)))
    Pb.label(tuple(P(uc, z, -proud - 0.004)), (w * 0.94, h * 0.86), label, rot=(0, 0, _yaw(u)))


def railing(Pb, pts, h=1.0, mat="metal_dark", post_every=1.5):
    top = [(x, y, z + h) for (x, y, z) in pts]
    Pb.tube(top, 0.022, mat, segs=6)
    Pb.tube([(x, y, z + h * 0.5) for (x, y, z) in pts], 0.012, mat, segs=4)
    for (a, b) in zip(pts, pts[1:]):
        A, B = Vector(a), Vector(b)
        n = max(1, int((B - A).length / post_every))
        for k in range(n + 1):
            p = A.lerp(B, k / n)
            Pb.tube([tuple(p), (p.x, p.y, p.z + h)], 0.02, mat, segs=6, closed_ends=False)


def fire_escape(Pb, P, u, uc, floors, floor_h, width=3.0, depth=1.1):
    yaw = _yaw(u)
    for f in range(1, floors):
        z = f * floor_h
        c = P(uc, z, -depth / 2)
        Pb.box(tuple(c), (width, depth, 0.05), "metal_dark", rot=(0, 0, yaw))
        a, b = P(uc - width / 2, z, -depth), P(uc + width / 2, z, -depth)
        a2, b2 = P(uc - width / 2, z, 0), P(uc + width / 2, z, 0)
        railing(Pb, [tuple(a2), tuple(a), tuple(b), tuple(b2)], h=0.95, post_every=1.0)
        if f < floors - 1:                                     # stair to the next landing
            s0, s1 = P(uc - width / 2 + 0.4, z + 0.05, -depth / 2), P(uc + width / 2 - 0.4, z + floor_h, -depth / 2)
            mid = (s0 + s1) / 2
            ln = (s1 - s0).length
            pitch = math.atan2(s1.z - s0.z, (Vector((s1.x, s1.y, 0)) - Vector((s0.x, s0.y, 0))).length)
            Pb.box(tuple(mid), (ln, 0.6, 0.04), "metal_dark", rot=(0, -pitch, yaw))
    # drop ladder from the first landing
    Pb.tube([tuple(P(uc + width / 2 - 0.3, floor_h, -depth + 0.1)), tuple(P(uc + width / 2 - 0.3, 2.3, -depth + 0.1))], 0.018, "metal_dark", segs=6)
    Pb.tube([tuple(P(uc + width / 2 - 0.75, floor_h, -depth + 0.1)), tuple(P(uc + width / 2 - 0.75, 2.3, -depth + 0.1))], 0.018, "metal_dark", segs=6)


def rooftop_unit(Pb, x, y, z, s=1.0):
    Pb.box((x, y, z + 0.5 * s), (1.6 * s, 1.1 * s, 1.0 * s), "metal_dark", bevel=0.03)
    Pb.cyl((x + 0.35 * s, y, z + 1.0 * s + 0.02), 0.38 * s, 0.04, "metal_dark", segs=14)


def water_tank(Pb, x, y, z):
    for a in range(4):
        ang = a * TAU / 4 + TAU / 8
        Pb.box((x + math.cos(ang) * 0.9, y + math.sin(ang) * 0.9, z + 1.0), (0.14, 0.14, 2.0), "metal_dark")
    Pb.cyl((x, y, z + 2.9), 1.3, 1.8, "wood", segs=16)
    Pb.cyl((x, y, z + 4.05), 1.35, 0.5, "metal_dark", segs=16, radius2=0.2)


# ------------------------------------------------------------------ buildings
def _into(thick):
    """Depth of a wall collider's centre: thin legacy plates sit on the facade, real walls behind it."""
    return -thick / 2 if thick < 0.1 else thick / 2


def _room(Pb, w, d, t, z0, z1, openings, wall="concrete_wall", floor="concrete_wall", ceil="concrete_wall"):
    """T-OW-19: inner faces of a walkable ground floor (walls with the same openings as the facades,
    floor, ceiling). openings: {side: [(u0, u1, v0, v1, kind)]} in facade metres."""
    xi, yi = w / 2 - t, d / 2 - t
    for side in ("front", "right", "back", "left"):
        origin, normal, ln = _frame(side, w, d)
        P, _u, _n = _P(origin, normal)
        ops = [o for o in openings.get(side, []) if o[4] in ("shop", "open")]
        us = sorted({t, ln - t, *[min(max(c, t), ln - t) for o in ops for c in o[:2]]})
        vs = sorted({z0, z1, *[min(max(c, z0), z1) for o in ops for c in o[2:4]]})
        for a, b in zip(us, us[1:]):
            for c, e in zip(vs, vs[1:]):
                cu, cv = (a + b) / 2, (c + e) / 2
                if not any(o[0] < cu < o[1] and o[2] < cv < o[3] for o in ops):
                    Pb.quad(P(b, c, t), P(a, c, t), P(a, e, t), P(b, e, t), wall)
        for o in ops:                                   # door sill: fills the wall depth, 3 cm proud of the facade
            if o[4] == "open":
                Pb.box(tuple(P((o[0] + o[1]) / 2, z0 / 2, t / 2 - 0.015)), (o[1] - o[0], t + 0.03, z0), floor, rot=(0, 0, _yaw(_u)))
    Pb.quad((-xi, -yi, z0), (xi, -yi, z0), (xi, yi, z0), (-xi, yi, z0), floor)
    Pb.quad((-xi, -yi, z1), (-xi, yi, z1), (xi, yi, z1), (xi, -yi, z1), ceil)


def _glass_leaf(Pb, x, y, width, height, z0, side=1):
    """Shop door leaf standing open: a steel frame swung 90 degrees into the room at jamb x."""
    s, fr = 0.05, "metal_dark"
    for (cy, cz, sy, sz) in ((s / 2, height / 2, s, height), (width - s / 2, height / 2, s, height),
                             (width / 2, s, width, 2 * s), (width / 2, height - s / 2, width, s), (width / 2, 1.02, width, 0.06)):
        Pb.box((x - side * 0.03, y + cy, z0 + cz), (0.04, sy, sz), fr)
    Pb.box((x - side * 0.07, y + width - 0.12, z0 + 1.1), (0.03, 0.03, 0.5), fr)            # pull handle


def _shell_cols(Pb, w, d, h, t, z0, z1, openings):
    """Collision of a walkable shop: walls with real door gaps, panes, floor slab, everything above."""
    for side in ("front", "right", "back", "left"):
        ops = openings.get(side, [])
        cut = [(o[0], o[1], o[2] if o[4] == "shop" else 0.0, o[3], "glass") for o in ops if o[4] in ("shop", "open")]
        _bldg_wall_cols(Pb, side, w, d, h, h, 1, cut, thick=t)
        P, u, _n = _P(*_frame(side, w, d)[:2])
        for o in ops:
            if o[4] == "shop":
                Pb.col_box(tuple(P((o[0] + o[1]) / 2, (o[2] + o[3]) / 2, t / 2)), (o[1] - o[0], t, o[3] - o[2]), rot=(0, 0, _yaw(u)))
    Pb.col_slab((w, d), z0)
    Pb.col_box((0, 0, (z1 + h) / 2), (w - 2 * t, d - 2 * t, h - z1))


def _bldg_wall_cols(Pb, side, w, d, h, fh, nf, openings, off=(0.0, 0.0, 0.0), thick=0.08):
    """Solid-wall colliders for one wall, skipping see-through openings (glass/store/curtain)
    and colliding opaque ones (door/rollup/wood_door). Decomposes the wall into horizontal
    bands split at every opening edge, then into solid segments between openings, so rays
    pass through glazing but hit brick/concrete. Never creates a box above the roof. `off`
    shifts the whole wall (e.g. a kiosk sitting behind a canopy)."""
    origin, normal, ln = _frame(side, w, d)
    origin = (origin[0] + off[0], origin[1] + off[1], origin[2] + off[2])
    P, u, n = _P(origin, normal)
    yaw = _yaw(u)
    see_through = ("glass", "store", "curtain")
    opps = sorted([o for o in openings if o[4] in see_through], key=lambda o: (o[2], o[0]))
    opaque = [o for o in openings if o[4] not in see_through]
    for (u0, u1, v0, v1, _k) in opaque:
        c = P((u0 + u1) / 2, (v0 + v1) / 2, -thick / 2)
        Pb.col_box(tuple(c), (u1 - u0, thick, v1 - v0), rot=(0, 0, yaw))
    if not opps:
        c = P(ln / 2, h / 2, _into(thick))
        Pb.col_box(tuple(c), (ln, thick, h), rot=(0, 0, yaw))
        return
    v_edges = sorted(set([0.0, h] + [v for (_, _, v0, v1, _) in opps for v in (v0, v1)]))
    for i in range(len(v_edges) - 1):
        zb, zt = v_edges[i], v_edges[i + 1]
        if zt <= zb:
            continue
        band_opps = sorted([(u0, u1) for (u0, u1, v0, v1, _) in opps if v0 <= zb and v1 >= zt])
        segs = [(0.0, ln)]
        for (a, b) in band_opps:
            new = []
            for (s0, s1) in segs:
                if b <= s0 or a >= s1:
                    new.append((s0, s1))
                else:
                    if s0 < a:
                        new.append((s0, a))
                    if b < s1:
                        new.append((b, s1))
            segs = new
        for (s0, s1) in segs:
            if s1 - s0 < 0.05:
                continue
            c = P((s0 + s1) / 2, (zb + zt) / 2, _into(thick))
            Pb.col_box(tuple(c), (s1 - s0, thick, zt - zb), rot=(0, 0, yaw))


def apartment_4f(Pb):
    """4-storey brick walk-up, 16 x 12 m, fire escape, lobby, water tank (East Hollow)."""
    w, d, fh, nf = 16.0, 12.0, 3.1, 4
    h = fh * nf
    ops = []
    for f in range(nf):
        z = f * fh
        for uc in bays(w, 5, 1.2):
            if f == 0 and abs(uc - w / 2) < 1.0:
                ops.append((uc - 0.8, uc + 0.8, 0.15, 2.6, "door"))
            else:
                ops.append((uc - 0.6, uc + 0.6, z + 0.9, z + 2.5, "glass"))
    P, u, n, L = facade(Pb, "front", w, d, h, "brick", ops)
    for side, ln in (("right", d), ("left", d), ("back", w)):
        o2 = [(uc - 0.6, uc + 0.6, f * fh + 0.9, f * fh + 2.5, "glass") for f in range(nf) for uc in bays(ln, 4 if ln > 13 else 3, 1.2)]
        facade(Pb, side, w, d, h, "brick", o2)
    for f in range(1, nf):
        band(Pb, w, d, f * fh, "concrete_wall", proud=0.04, h=0.12)
    band(Pb, w, d, h - 0.3, "concrete_wall", proud=0.18, h=0.35)                 # cornice
    fire_escape(Pb, P, u, w * 0.30, nf, fh, width=3.4)
    awning(Pb, P, u, w / 2 - 1.1, w / 2 + 1.1, 3.0, depth=1.2, drop=0.3, mat="paint_green")
    sign(Pb, P, u, w / 2, 3.35, 2.2, 0.35, "label:AptName:THE CALLOWAY|f1e6c8|2b2b2b|512x96")
    flat_roof(Pb, w, d, h, parapet=0.8, wall_mat="brick")
    water_tank(Pb, 3.5, 2.0, h)
    rooftop_unit(Pb, -4.0, 1.5, h)
    rooftop_unit(Pb, -1.5, 3.0, h, 0.8)
    # Colliders on opaque visible wall surfaces only: solid wall segments below/above window
    # openings and between them, per wall, never through glass (see-through) and never above
    # the parapet. A single box would fill every window opening -> invisible walls behind glass.
    _bldg_wall_cols(Pb, "front", w, d, h, fh, nf,
                    [(uc - 0.8, uc + 0.8, 0.15, 2.6, "door") if f == 0 and abs(uc - w / 2) < 1.0
                     else (uc - 0.6, uc + 0.6, f * fh + 0.9, f * fh + 2.5, "glass")
                     for f in range(nf) for uc in bays(w, 5, 1.2)])
    for side in ("right", "left", "back"):
        ln = d if side in ("right", "left") else w
        _bldg_wall_cols(Pb, side, w, d, h, fh, nf,
                        [(uc - 0.6, uc + 0.6, f * fh + 0.9, f * fh + 2.5, "glass")
                         for f in range(nf) for uc in bays(ln, 4 if ln > 13 else 3, 1.2)])


def motel(Pb):
    """Two-storey motel, 30 x 9 m: room doors on an open gallery, stair, pole sign."""
    w, d, fh = 30.0, 9.0, 3.0
    h = 2 * fh
    rooms = 8
    rw = w / rooms
    ops = []
    for f in range(2):
        for r in range(rooms):
            u0 = r * rw
            ops.append((u0 + 0.5, u0 + 1.4, f * fh + 0.05, f * fh + 2.2, "door"))
            ops.append((u0 + 1.9, u0 + 3.3, f * fh + 0.95, f * fh + 2.2, "glass"))
    P, u, n, L = facade(Pb, "front", w, d, h, "stucco_cream", ops, reveal="concrete")
    for side, ln in (("right", d), ("left", d)):
        facade(Pb, side, w, d, h, "stucco_cream", [(ln / 2 - 0.7, ln / 2 + 0.7, f * fh + 1.0, f * fh + 2.1, "glass") for f in range(2)], reveal="concrete")
    facade(Pb, "back", w, d, h, "stucco_cream", [(uc - 0.4, uc + 0.4, f * fh + 1.5, f * fh + 2.2, "glass") for f in range(2) for uc in bays(w, rooms, 0.8)], reveal="concrete")
    # gallery slab + railing + posts
    gd = 1.8
    Pb.box((0, -d / 2 - gd / 2, fh), (w + 0.4, gd, 0.2), "concrete")
    railing(Pb, [(-w / 2 - 0.2, -d / 2 - gd, fh + 0.1), (w / 2 + 0.2, -d / 2 - gd, fh + 0.1)], h=1.0, mat="paint_white", post_every=2.0)
    for k in range(rooms + 1):
        Pb.box((-w / 2 + k * rw, -d / 2 - gd + 0.1, fh / 2), (0.18, 0.18, fh), "paint_white")
    Pb.box((0, -d / 2 - gd / 2, h + 0.05), (w + 0.6, gd + 0.4, 0.12), "paint_white")          # roof overhang
    # stair at the right end
    s0, s1 = Vector((w / 2 + 1.0, -d / 2 - 0.8, 0.0)), Vector((w / 2 + 1.0, -d / 2 + 3.5, fh))
    mid = (s0 + s1) / 2
    Pb.box(tuple(mid), (1.1, (s1 - s0).length, 0.15), "concrete", rot=(math.atan2(fh, 4.3), 0, 0))
    for r in range(rooms):
        for f in range(2):
            num = (f + 1) * 100 + r + 1
            Pb.label(tuple(P(r * rw + 0.95, f * fh + 2.35, -0.006)), (0.3, 0.14), f"label:Room{num}:{num}|2b2b2b|e8dcc0|128x64")
    band(Pb, w, d, h - 0.2, "paint_white", proud=0.12, h=0.3)
    flat_roof(Pb, w, d, h, parapet=0.5, wall_mat="stucco_cream", cap="paint_white")
    # pole sign
    Pb.cyl((-w / 2 - 2.5, -d / 2 - 3.5, 4.5), 0.18, 9.0, "metal_dark", segs=12)
    Pb.box((-w / 2 - 2.5, -d / 2 - 3.5, 8.6), (3.6, 0.4, 1.8), "paint_red", bevel=0.05)
    Pb.label((-w / 2 - 2.5, -d / 2 - 3.705, 8.6), (3.4, 1.6), "label:MotelSign:SUNNY DAYS\\nMOTEL|ffe9a8|b22412|512x256")
    Pb.box((-w / 2 - 2.5, -d / 2 - 3.5, 7.3), (2.4, 0.3, 0.6), "metal_dark")
    Pb.label((-w / 2 - 2.5, -d / 2 - 3.655, 7.3), (2.3, 0.5), "label:Vacancy:VACANCY|ff4fa0|1a0a12|512x112")
    Pb.col_box((0, 0, h / 2), (w, d, h + 0.5))
    Pb.col_box((0, -d / 2 - gd / 2, fh), (w + 0.4, gd, 0.2))
    Pb.col_box((-w / 2 - 2.5, -d / 2 - 3.5, 4.5), (0.4, 0.4, 9.0))


def gas_station(Pb):
    """Kiosk 10 x 8 m + canopy 16 x 10 m on 4 columns + 2 pump islands + price sign."""
    kw, kd, kh = 10.0, 8.0, 4.0
    ky = 6.0                                                   # kiosk sits behind the canopy
    ops = [(1.0, 4.2, 0.4, 3.0, "store"), (4.6, 6.2, 0.05, 2.6, "door"), (6.6, 9.0, 0.4, 3.0, "store")]
    # kiosk walls via a shifted frame: build with an offset footprint
    def fr(side):
        o, nrm, ln = _frame(side, kw, kd)
        return (o[0], o[1] + ky, o[2]), nrm, ln
    for side, opl, mat in (("front", ops, "stucco_sand"), ("right", [(3.0, 4.2, 1.2, 2.4, "glass")], "stucco_sand"),
                           ("back", [], "stucco_sand"), ("left", [], "stucco_sand")):
        o, nrm, ln = fr(side)
        Pb.wall(o, nrm, ln, kh, mat, [x[:4] for x in opl], reveal_mat="paint_white", depth=0.2)
        P, u, n = _P(o, nrm)
        for (u0, u1, v0, v1, kind) in opl:
            fill = {"store": "window_glass", "door": "window_glass", "glass": "window_glass"}[kind]
            Pb.quad(P(u0, v0, 0.19), P(u1, v0, 0.19), P(u1, v1, 0.19), P(u0, v1, 0.19), fill)
        if side == "front":
            sign(Pb, P, u, kw / 2, kh - 0.45, 6.0, 0.6, "label:KioskSign:FOOD MART  -  ICE  -  COLD DRINKS|ffffff|0e4a7a|1024x112")
    Pb.quad((-kw / 2, ky - kd / 2, kh), (kw / 2, ky - kd / 2, kh), (kw / 2, ky + kd / 2, kh), (-kw / 2, ky + kd / 2, kh), "roof_gravel")
    Pb.box((0, ky, kh + 0.25), (kw + 0.2, kd + 0.2, 0.5), "paint_white")
    # canopy
    cw, cd, ch = 16.0, 10.0, 5.2
    Pb.box((0, -4.0, ch + 0.35), (cw, cd, 0.7), "paint_white", bevel=0.04)
    Pb.label((0, -4.0 - cd / 2 - 0.005, ch + 0.35), (6.0, 0.6), "label:CanopyBrand:COASTLINE FUEL|ffffff|c2461b|1024x112")
    Pb.quad((-cw / 2, -4.0 + cd / 2, ch - 0.002), (cw / 2, -4.0 + cd / 2, ch - 0.002), (cw / 2, -4.0 - cd / 2, ch - 0.002), (-cw / 2, -4.0 - cd / 2, ch - 0.002), "light_panel")
    for x in (-5.0, 5.0):
        for y in (-7.0, -1.0):
            Pb.box((x, y, ch / 2), (0.45, 0.45, ch), "paint_white", bevel=0.02)
    # pump islands
    for x in (-5.0, 5.0):
        Pb.box((x, -4.0, 0.1), (1.2, 5.0, 0.2), "concrete", bevel=0.03)
        for y in (-5.4, -2.6):
            Pb.box((x, y, 0.95), (0.75, 0.5, 1.5), "paint_white", bevel=0.03)
            Pb.box((x, y - 0.255, 1.25), (0.5, 0.01, 0.35), "window_glass")
            Pb.label((x, y - 0.256, 1.62), (0.6, 0.18), f"label:Pump{int(x)}{int(y * 10)}:COASTLINE|ffffff|c2461b|256x64")
            Pb.tube([(x + 0.38, y, 1.2), (x + 0.55, y - 0.2, 0.7), (x + 0.42, y - 0.3, 1.0)], 0.02, "metal_dark", segs=6)
        Pb.box((x, -7.6, 0.45), (0.3, 0.3, 0.9), "paint_white")                          # bollards
        Pb.box((x, -0.4, 0.45), (0.3, 0.3, 0.9), "paint_white")
    # price sign
    Pb.cyl((9.5, -9.5, 3.0), 0.15, 6.0, "metal_dark", segs=12)
    Pb.box((9.5, -9.5, 6.3), (2.2, 0.35, 2.4), "paint_white", bevel=0.04)
    Pb.label((9.5, -9.68, 6.3), (2.0, 2.2), "label:PriceSign:COASTLINE\\nREG  4.19\\nPLUS 4.39\\nDIESEL 4.59|1a1a1a|f4f1e6|256x320")
    # kiosk: solid walls only, skipping glazing (store/glass) but colliding the opaque door;
    # the kiosk sits at y=ky behind the canopy.
    _kiosk_ops = [(1.0, 4.2, 0.4, 3.0, "store"), (4.6, 6.2, 0.05, 2.6, "door"), (6.6, 9.0, 0.4, 3.0, "store")]
    for side, opl in (("front", _kiosk_ops), ("right", [(3.0, 4.2, 1.2, 2.4, "glass")]),
                      ("back", []), ("left", [])):
        _bldg_wall_cols(Pb, side, kw, kd, kh, 4.0, 1, opl, off=(0.0, ky, 0.0))
    # pump islands: thin base at ground (matches the drawn 0.2 m slab) + pump bodies up to
    # 2.4 m. A tall box over the thin island base would be an invisible wall above it.
    for x in (-5.0, 5.0):
        Pb.col_box((x, -4.0, 0.2), (1.2, 5.0, 0.2))
        for y in (-5.4, -2.6):
            Pb.col_box((x, y, 1.65), (0.75, 0.5, 1.5))
    Pb.col_box((0, -4.0, ch + 0.35), (cw, cd, 0.7))              # canopy roof (high, no street rays)
    Pb.col_box((9.5, -9.5, 3.0), (0.3, 0.3, 6.0))                  # price-sign pole


def warehouse(Pb):
    """M01 delivery warehouse 30 x 20 x 8 m: corrugated shell, loading dock, 3 roll-up doors."""
    w, d, h = 30.0, 20.0, 8.0
    dock_h = 1.2
    ops = []
    for uc in bays(w, 3, 3.6):
        ops.append((uc - 1.8, uc + 1.8, dock_h, dock_h + 3.6, "rollup"))
    ops.append((w - 2.2, w - 1.1, 0.05, 2.2, "door"))
    for uc in bays(w, 6, 2.4):
        ops.append((uc - 1.2, uc + 1.2, h - 1.7, h - 0.8, "glass"))
    P, u, n, L = facade(Pb, "front", w, d, h, "corrugated", ops, depth=0.25, reveal="metal_dark", sills=False)
    for side, ln in (("right", d), ("left", d), ("back", w)):
        facade(Pb, side, w, d, h, "corrugated",
               [(uc - 1.2, uc + 1.2, h - 1.7, h - 0.8, "glass") for uc in bays(ln, 4 if ln > 25 else 3, 2.4)], depth=0.2, reveal="metal_dark", sills=False)
    band(Pb, w, d, 1.0, "concrete_wall", proud=0.06, h=2.0)                           # concrete plinth
    Pb.box((0, -d / 2 - 1.6, dock_h / 2), (w - 4.0, 3.2, dock_h), "concrete", bevel=0.04)    # dock
    for uc in bays(w, 3, 3.6):                                                    # dock bumpers
        for du in (-1.6, 1.6):
            c = P(uc + du, dock_h - 0.35, 3.2 + 0.08)
            Pb.box(tuple(c), (0.25, 0.16, 0.45), "metal_dark")
    Pb.box((w / 2 - 1.0, -d / 2 - 2.5, 0.6), (1.2, 1.6, 1.2), "concrete")         # steps (end)
    sign(Pb, P, u, w / 2, h - 2.6, 8.0, 1.0, "label:WarehouseSign:HOLLOW FREIGHT & STORAGE|ffffff|1f3d5c|1024x128")
    for uc in bays(w, 3, 3.6):
        Pb.label(tuple(P(uc, dock_h + 3.9, -0.005)), (0.9, 0.35), f"label:Bay{int(uc)}:BAY {bays(w, 3, 3.6).index(uc) + 1}|111111|e6c014|128x64")
        Pb.box(tuple(P(uc, dock_h + 4.1, -0.25)), (0.5, 0.3, 0.18), "metal_dark", rot=(0, 0, _yaw(u)))     # dock light
    flat_roof(Pb, w, d, h, parapet=0.6, wall_mat="corrugated", cap="metal_dark")
    for x in (-8.0, 0.0, 8.0):
        rooftop_unit(Pb, x, 3.0, h, 1.2)
    Pb.col_box((0, 0, h / 2 + 0.3), (w, d, h + 0.6))
    Pb.col_box((0, -d / 2 - 1.6, dock_h / 2), (w - 4.0, 3.2, dock_h))


def hangar(Pb):
    """Private airfield hangar 30 x 26 m, barrel-vault roof (rise 6 m on 6 m walls), sliding doors."""
    w, d, hw, rise = 30.0, 26.0, 6.0, 5.0
    seg = 16
    arc = [(-w / 2 + w * k / seg, hw + rise * (1 - (2 * k / seg - 1) ** 2)) for k in range(seg + 1)]
    for (x0, z0), (x1, z1) in zip(arc, arc[1:]):                                    # vault (outside, +Z-ish normal)
        Pb.quad((x0, d / 2, z0), (x0, -d / 2, z0), (x1, -d / 2, z1), (x1, d / 2, z1), "corrugated")
    door = (2.0, w - 2.0, 0.0, hw - 0.4)
    P, u, n, L = facade(Pb, "front", w, d, hw, "corrugated", [door + ("rollup",)], depth=0.35, reveal="metal_dark", sills=False)
    for side in ("right", "left"):
        o, nrm, ln = _frame(side, w, d)
        facade(Pb, side, w, d, hw, "corrugated", [(uc - 1.0, uc + 1.0, 3.6, 4.8, "glass") for uc in bays(ln, 4, 2.0)], depth=0.2, reveal="metal_dark", sills=False)
    facade(Pb, "back", w, d, hw, "corrugated", [(w / 2 - 0.6, w / 2 + 0.6, 0.05, 2.2, "door")], depth=0.2, reveal="metal_dark", sills=False)
    for y, flip in ((-d / 2, False), (d / 2, True)):                                # gable (arc) walls
        for (x0, z0), (x1, z1) in zip(arc, arc[1:]):
            if abs(z0 - hw) < 1e-6 or abs(z1 - hw) < 1e-6:          # end segments are triangles
                top = (x1, y, z1) if abs(z0 - hw) < 1e-6 else (x0, y, z0)
                tri = [(x0, y, hw), (x1, y, hw), top]
                _tri(Pb, *(tri[::-1] if flip else tri), "corrugated")
                continue
            if flip:
                Pb.quad((x1, y, hw), (x0, y, hw), (x0, y, z0), (x1, y, z1), "corrugated")
            else:
                Pb.quad((x0, y, hw), (x1, y, hw), (x1, y, z1), (x0, y, z0), "corrugated")
    sign(Pb, P, u, w / 2, hw + 2.0, 9.0, 1.1, "label:HangarSign:SAN ARDO AIRFIELD  -  HANGAR 3|ffffff|263a26|1024x128")
    for k in range(5):                                                               # door rails/panels
        c = P(door[0] + (door[1] - door[0]) * (k + 0.5) / 5, (hw - 0.4) / 2, 0.33)
        Pb.box(tuple(c), (0.06, 0.08, hw - 0.4), "metal_dark", rot=(0, 0, _yaw(u)))
    Pb.box(tuple(P(w / 2, hw - 0.2, -0.1)), (w, 0.25, 0.25), "metal_dark", rot=(0, 0, _yaw(u)))
    # No global closed box: the sliding gate stays open. Colliders only on solid visible
    # surfaces: side walls (minus glazing) and back wall (minus the door), plus the front-wall
    # sections beside and above the gate. The gate opening (u 2..28, z 0..hw) stays open, and
    # the barrel roof is not collided (no street-level rays reach it).
    _bldg_wall_cols(Pb, "right", w, d, hw, 6.0, 1,
                    [(uc - 1.0, uc + 1.0, 3.6, 4.8, "glass") for uc in bays(d, 4, 2.0)])
    _bldg_wall_cols(Pb, "left", w, d, hw, 6.0, 1,
                    [(uc - 1.0, uc + 1.0, 3.6, 4.8, "glass") for uc in bays(d, 4, 2.0)])
    _bldg_wall_cols(Pb, "back", w, d, hw, 6.0, 1,
                    [(w / 2 - 0.6, w / 2 + 0.6, 0.05, 2.2, "door")])
    origin, normal, ln = _frame("front", w, d)
    Pf, uf, nf = _P(origin, normal)
    yawf = _yaw(uf)
    thick = 0.08
    for (s0, s1, z0, z1) in ((0.0, 2.0, 0.0, hw), (w - 2.0, w, 0.0, hw), (0.0, w, hw - 0.4, hw)):
        if s1 - s0 < 0.05 or z1 - z0 < 0.05:
            continue
        c = Pf((s0 + s1) / 2, (z0 + z1) / 2, -thick / 2)
        Pb.col_box(tuple(c), (s1 - s0, thick, z1 - z0), rot=(0, 0, yawf))


def office_downtown(Pb):
    """8-storey office block 20 x 20 m: concrete frame, ribbon curtain glass, glass lobby, penthouse."""
    w, d, fh, nf = 20.0, 20.0, 3.6, 8
    h = fh * nf
    for side in ("front", "right", "back", "left"):
        ops = []
        for f in range(nf):
            z = f * fh
            if f == 0:
                if side == "front":
                    ops += [(1.0, 8.2, 0.3, 3.3, "store"), (8.6, 11.4, 0.05, 3.0, "door"), (11.8, 19.0, 0.3, 3.3, "store")]
                else:
                    ops += [(1.0, 19.0, 0.6, 3.2, "store")]
            else:
                ops.append((0.7, w - 0.7, z + 0.85, z + 3.25, "curtain"))
        P, u, n, L = facade(Pb, side, w, d, h, "concrete_wall", ops, depth=0.3, reveal="concrete", sills=False)
        if side == "front":
            frontP, front_u = P, u
    for f in range(1, nf):
        band(Pb, w, d, f * fh + 0.42, "concrete_wall", proud=0.12, h=0.84)
    Pb.box(tuple(frontP(w / 2, 3.6, -1.2)), (5.0, 2.4, 0.25), "metal_dark", rot=(0, 0, _yaw(front_u)))          # entrance canopy
    sign(Pb, frontP, front_u, w / 2, 4.15, 6.0, 0.6, "label:OfficeSign:ONE HOLLOW PLAZA|e8e8e8|1b1b1b|1024x112", proud=0.05)
    flat_roof(Pb, w, d, h, parapet=1.1, wall_mat="concrete_wall")
    Pb.box((2.0, 3.0, h + 1.8), (8.0, 6.0, 3.6), "concrete_wall", bevel=0.05)                                     # penthouse
    Pb.box((2.0, 3.0, h + 3.65), (8.3, 6.3, 0.1), "concrete_wall")
    Pb.cyl((-5.0, 5.0, h + 4.5), 0.08, 9.0, "metal_dark", segs=8)                                               # antenna
    rooftop_unit(Pb, -5.5, -4.0, h, 1.4)
    rooftop_unit(Pb, 6.0, -5.0, h, 1.4)
    Pb.col_box((0, 0, h / 2 + 0.55), (w, d, h + 1.1))


def villa_crestmont(Pb):
    """Crestmont Hills villa (Sam): 2 floors, white plaster, clay hip roof, balcony, garage."""
    w, d, fh = 18.0, 12.0, 3.3
    h = 2 * fh
    front = [(1.2, 4.8, 0.05, 2.6, "rollup"),                  # garage
             (6.2, 8.0, 0.05, 2.7, "wood_door"), (8.8, 11.6, 0.6, 2.8, "store"), (12.6, 16.8, 0.6, 2.8, "store"),
             (1.6, 4.4, fh + 0.9, fh + 2.6, "glass"), (6.0, 11.8, fh + 0.05, fh + 2.8, "store"), (13.0, 16.4, fh + 0.9, fh + 2.6, "glass")]
    P, u, n, L = facade(Pb, "front", w, d, h, "plaster_white", front, depth=0.25, reveal="concrete")
    for side, ln in (("right", d), ("left", d)):
        facade(Pb, side, w, d, h, "plaster_white", [(uc - 0.8, uc + 0.8, f * fh + 0.9, f * fh + 2.5, "glass") for f in range(2) for uc in bays(ln, 2, 1.6)], reveal="concrete")
    facade(Pb, "back", w, d, h, "plaster_white", [(2.0, 16.0, 0.05, 2.8, "store")] + [(uc - 1.0, uc + 1.0, fh + 0.9, fh + 2.6, "glass") for uc in bays(w, 4, 2.0)], reveal="concrete")
    band(Pb, w, d, fh, "plaster_white", proud=0.06, h=0.18)
    # balcony over the entrance with glass rail
    Pb.box(tuple(P(8.9, fh, -0.9)), (6.4, 1.8, 0.22), "plaster_white", rot=(0, 0, _yaw(u)))
    Pb.box(tuple(P(8.9, fh + 0.6, -1.78)), (6.4, 0.03, 1.0), "window_glass", rot=(0, 0, _yaw(u)))
    Pb.tube([tuple(P(5.7, fh + 1.12, -1.78)), tuple(P(12.1, fh + 1.12, -1.78))], 0.025, "metal_dark", segs=6)
    for uu in (6.0, 11.8):                                                                      # entrance columns
        Pb.cyl(tuple(P(uu, fh / 2, -1.6)), 0.16, fh, "plaster_white", segs=14)
    hip_roof(Pb, w, d, h, rise=2.6)
    Pb.box((5.0, 2.0, h + 1.6), (0.9, 0.7, 2.2), "plaster_white")                               # chimney
    Pb.box(tuple(P(3.0, 0.1, -3.0)), (3.8, 6.0, 0.2), "concrete", rot=(0, 0, _yaw(u)))           # driveway
    Pb.label(tuple(P(7.1, 2.9, -0.006)), (0.4, 0.14), "label:HouseNo:1408|2b2b2b|e4ddd0|128x48")
    Pb.col_box((0, 0, h / 2 + 0.8), (w, d, h + 1.6))


def liquor_store(Pb):
    """Corner liquor store 12 x 10 x 4.6 m: storefront with security bars, awning, roof sign.
    T-OW-19: the door stands open and the ground floor is a real room; the shop fittings are
    SM_LA_Int_LiquorStore (props/interiors.py), streamed in near the player."""
    w, d, h, t, fz, cz = 12.0, 10.0, 4.6, 0.22, 0.16, 3.4
    ops = [(0.8, 4.6, 0.6, 3.0, "shop"), (5.1, 6.9, fz, 2.6, "open"), (7.4, 11.2, 0.6, 3.0, "shop")]
    side_ops = [(1.0, 4.0, 0.6, 2.6, "shop")]
    P, u, n, L = facade(Pb, "front", w, d, h, "stucco_peach", ops, depth=t)
    facade(Pb, "right", w, d, h, "stucco_peach", side_ops, depth=t)
    _room(Pb, w, d, t, fz, cz, {"front": ops, "right": side_ops})
    _glass_leaf(Pb, 0.9, -d / 2 + 0.02, 0.88, 2.4, fz)
    _glass_leaf(Pb, -0.9, -d / 2 + 0.02, 0.88, 2.4, fz, side=-1)
    facade(Pb, "back", w, d, h, "stucco_peach", [(w - 2.0, w - 1.0, 0.05, 2.2, "door")])
    facade(Pb, "left", w, d, h, "stucco_peach", [])
    for (u0, u1, v0, v1, k) in ops:                                     # security bars on the shop windows
        if k == "shop":
            nb = int((u1 - u0) / 0.16)
            for b in range(1, nb):
                uu = u0 + (u1 - u0) * b / nb
                Pb.box(tuple(P(uu, (v0 + v1) / 2, -0.03)), (0.02, 0.02, v1 - v0), "metal_dark", rot=(0, 0, _yaw(u)))
            Pb.box(tuple(P((u0 + u1) / 2, v1 - 0.05, -0.03)), (u1 - u0, 0.03, 0.04), "metal_dark", rot=(0, 0, _yaw(u)))
    awning(Pb, P, u, 0.6, 11.4, 3.55, depth=1.3, drop=0.5, mat="paint_red")
    sign(Pb, P, u, w / 2, 4.15, 7.5, 0.7, "label:LiquorSign:VEGA LIQUOR & DELI|fff2c2|7a1010|1024x112")
    # side mural panel
    o, nrm, ln = _frame("left", w, d)
    Pl, ul, nl = _P(o, nrm)
    Pb.label(tuple(Pl(ln / 2, 2.4, -0.006)), (7.0, 2.6), "label:Mural:COLD BEER\\nLOTTO  -  ATM  -  ICE|f6d36b|1d3f73|512x192", rot=(0, 0, _yaw(ul)))
    flat_roof(Pb, w, d, h, parapet=0.7, wall_mat="stucco_peach", cap="paint_white")
    Pb.box((0, -d / 2 + 0.11, h + 1.3), (5.0, 0.22, 1.2), "stucco_peach")                         # stepped parapet
    rooftop_unit(Pb, 2.5, 2.5, h)
    _shell_cols(Pb, w, d, h, t, fz, cz, {"front": ops, "right": side_ops})


def shop_stucco(Pb):
    """T-LOOK-07: the most placed LA infill (113 placements). Two-storey stucco 'taxpayer' block,
    shop below and flats above. 10 x 8 x 7.2 m like the v0 kit box it replaces (same footprint,
    pivot and front -Y), so every placement upgrades without moving. T-OW-19: the shop floor is a real
    room behind an open 1.5 m door; fittings = SM_LA_Int_Cleaners, streamed in near the player."""
    w, d, h, fl, t, fz, cz = 10.0, 8.0, 7.2, 3.6, 0.24, 0.16, 3.3
    shop = [(0.45, 3.85, 0.55, 3.0, "shop"), (4.25, 5.75, fz, 2.65, "open"), (6.15, 9.55, 0.55, 3.0, "shop")]
    upper = [(uc - 0.62, uc + 0.62, fl + 0.95, fl + 2.55, "glass") for uc in bays(w, 4, 1.24)]
    P, u, n, L = facade(Pb, "front", w, d, h, "stucco_sand", shop + upper, depth=t)
    _room(Pb, w, d, t, fz, cz, {"front": shop})
    _glass_leaf(Pb, 0.75, -d / 2 + 0.02, 1.4, 2.4, fz)
    facade(Pb, "right", w, d, h, "stucco_sand", [(uc - 0.6, uc + 0.6, fl + 0.95, fl + 2.45, "glass") for uc in bays(d, 2, 1.2)])
    back = [(1.2, 2.2, 0.05, 2.2, "door")] + [(uc - 0.6, uc + 0.6, fl + 0.95, fl + 2.45, "glass") for uc in bays(w, 3, 1.2)]
    facade(Pb, "back", w, d, h, "stucco_sand", back)
    facade(Pb, "left", w, d, h, "stucco_sand", [])
    yaw = _yaw(u)
    for (u0, u1, v0, v1, k) in shop:                                   # bulkheads under the glass
        if k == "shop":
            Pb.box(tuple(P((u0 + u1) / 2, v0 / 2, -0.03)), (u1 - u0 + 0.24, 0.06, v0), "metal_dark", rot=(0, 0, yaw))   # was brick: the slot is the store glass now
    for uc in (0.22, 4.1, 5.9, 9.78):                                  # shopfront pilasters
        Pb.box(tuple(P(uc, fl / 2, -0.05)), (0.36, 0.10, fl), "concrete_wall", rot=(0, 0, yaw))
    _lintels(Pb, P, u, upper, "concrete_wall")
    band(Pb, w, d, fl, "concrete_wall", proud=0.07, h=0.2)             # string course = floor line
    band(Pb, w, d, h - 0.18, "concrete_wall", proud=0.16, h=0.32)      # cornice under the parapet
    awning(Pb, P, u, 0.3, 9.7, 3.38, depth=1.25, drop=0.42, mat="canvas")
    sign(Pb, P, u, w / 2, 3.98, 6.4, 0.62, "label:ShopSign:MARISOL CLEANERS & TAILOR|fff4d6|1f4e5a|1024x112")
    uc = bays(w, 4, 1.24)[1]                                           # window AC unit, flat 1B
    Pb.box(tuple(P(uc, fl + 1.12, -0.2)), (0.66, 0.40, 0.42), "metal_dark", bevel=0.02, rot=(0, 0, yaw))
    Pb.tube([(w / 2 - 0.14, -d / 2 - 0.09, 0.15), (w / 2 - 0.14, -d / 2 - 0.09, h + 0.25)], 0.045, "metal_dark", segs=8)
    o, nrm, ln = _frame("right", w, d)                                 # meter box on the side wall
    Pr, ur, nr = _P(o, nrm)
    Pb.box(tuple(Pr(1.2, 1.5, -0.08)), (0.45, 0.16, 0.6), "metal_dark", bevel=0.01, rot=(0, 0, _yaw(ur)))
    flat_roof(Pb, w, d, h, parapet=0.75, wall_mat="stucco_sand", cap="concrete_wall")
    Pb.box((0, -d / 2 + 0.11, h + 1.12), (4.2, 0.22, 0.74), "stucco_sand")   # stepped parapet
    Pb.box((0, -d / 2 + 0.11, h + 1.52), (4.3, 0.30, 0.08), "concrete_wall")
    rooftop_unit(Pb, -2.2, 1.6, h)
    Pb.box((2.8, 2.2, h + 1.15), (2.0, 2.2, 2.3), "stucco_sand")            # stair bulkhead
    Pb.box((2.8, 2.2, h + 2.34), (2.1, 2.3, 0.08), "concrete_wall")
    _shell_cols(Pb, w, d, h + 0.75, t, fz, cz, {"front": shop})


def garage_m01(Pb):
    """T-LOOK-07: M01 Dead Drop garage (138 placements), 8 materials (gate budget). 12 x 10 x 4.9 m like the v0 kit box
    (same footprint, pivot, front -Y, open 4.8 m bay, SOCKET_PackageBench). Hollow, because the
    player walks in: every wall has an outer facade and an inner face, and collides as boxes.
    A 1.4 x 2.4 m flank door in the right wall (world north in M01) is a real opening."""
    w, d, t, h = 12.0, 10.0, 0.30, 4.90
    floor_z, ceil_z, bay_w, bay_h = 0.16, 4.60, 4.8, 3.48
    xi, yi = w / 2 - t, d / 2 - t                                      # inner faces
    # Outer shell. The front keeps an OPEN bay (no fill quad); its reveal spans the wall thickness.
    origin, normal, ln = _frame("front", w, d)
    Pb.wall(origin, normal, ln, h, "stucco_cream", [(w / 2 - bay_w / 2, w / 2 + bay_w / 2, 0.0, bay_h)],
            reveal_mat="concrete_dirty", depth=t)
    P, u, n = _P(origin, normal)
    yaw = _yaw(u)
    hi = [(uc - 0.7, uc + 0.7, 3.0, 3.85, "dark") for uc in bays(d, 2, 1.4)]     # painted-over panes
    # Flank door (M01 layout §5): right wall = world north once the level turns the bay west.
    # 1.4 x 2.4 m clear (largest body + margin), centred at y = door_y; open, so it is walked.
    door_y, door_w, door_h = -2.0, 1.4, 2.4
    du0, du1 = door_y + d / 2 - door_w / 2, door_y + d / 2 + door_w / 2          # u along the right wall
    facade(Pb, "right", w, d, h, "stucco_cream", hi + [(du0, du1, 0.0, door_h, "open")],
           depth=t, reveal="concrete_dirty", sills=False)
    facade(Pb, "left", w, d, h, "stucco_cream", hi, reveal="concrete_dirty", sills=False)
    facade(Pb, "back", w, d, h, "stucco_cream", [], reveal="concrete_dirty")
    band(Pb, w, d, 0.3, "concrete_dirty", proud=0.04, h=0.6, sides=("back", "left"))   # concrete plinth
    for side, cuts in (("front", ((0.0, w / 2 - bay_w / 2), (w / 2 + bay_w / 2, w))),   # never across an opening
                       ("right", ((0.0, du0), (du1, d)))):
        so, sn, slen = _frame(side, w, d)
        SP, su, _ = _P(so, sn)
        for (a0, a1) in cuts:
            a0, a1 = (a0 - 0.04 if a0 <= 0.0 else a0), (a1 + 0.04 if a1 >= slen else a1)   # wrap the corners like band()
            Pb.box(tuple(SP((a0 + a1) / 2, 0.3, -0.02)), (a1 - a0, 0.04, 0.6), "concrete_dirty", rot=(0, 0, _yaw(su)))
    RP, ru, _ = _P(*_frame("right", w, d)[:2])
    for (a, b, c, e) in ((du0 - 0.06, du0, 0.0, door_h + 0.06), (du1, du1 + 0.06, 0.0, door_h + 0.06),
                         (du0 - 0.06, du1 + 0.06, door_h, door_h + 0.06)):          # steel door frame
        Pb.box(tuple(RP((a + b) / 2, (c + e) / 2, -0.03)), (b - a, 0.06, e - c), "metal_dark", rot=(0, 0, _yaw(ru)))
    Pb.box(tuple(RP(du1 + 0.12 + door_w / 2, door_h / 2, -0.05)), (door_w - 0.04, 0.05, door_h - 0.04),
           "metal_dark", rot=(0, 0, _yaw(ru)))                               # leaf, swung flat against the wall
    Pb.quad((xi, door_y - door_w / 2, floor_z), (w / 2, door_y - door_w / 2, floor_z),
            (w / 2, door_y + door_w / 2, floor_z), (xi, door_y + door_w / 2, floor_z), "concrete_dirty")   # threshold
    Pb.quad((w / 2, door_y - door_w / 2, 0.0), (w / 2, door_y + door_w / 2, 0.0),
            (w / 2, door_y + door_w / 2, floor_z), (w / 2, door_y - door_w / 2, floor_z), "concrete_dirty")
    flat_roof(Pb, w, d, h, parapet=0.45, wall_mat="stucco_cream", cap="concrete_dirty")
    sign(Pb, P, u, w / 2, 4.17, 4.6, 0.62, "label:GarageSign:CALLOWAY AUTO REPAIR|f2f2f2|8a1c12|1024x128")
    for uc in (w / 2 - bay_w / 2 - 0.55, w / 2 + bay_w / 2 + 0.55):    # steel bollards guard the jambs
        Pb.cyl(tuple(P(uc, 0.5, -0.35)), 0.11, 1.0, "metal_dark", segs=12)
    Pb.box(tuple(P(w / 2, 4.62, -0.22)), (0.34, 0.28, 0.12), "metal_dark", rot=(0, 0, yaw))    # bay lamp
    Pb.box(tuple(P(w / 2, 4.56, -0.22)), (0.24, 0.20, 0.02), "lamp_sodium", rot=(0, 0, yaw))
    Pb.box((0.0, -d / 2 + t / 2 + 0.02, bay_h - 0.18), (bay_w - 0.04, 0.08, 0.36), "rollup_door")  # half-open door
    Pb.cyl((0.0, -yi + 0.32, bay_h + 0.30), 0.28, bay_w + 0.1, "metal_dark", segs=14, rot=(0, math.pi / 2, 0))
    # Interior: floor, painted block walls, steel deck on joists, practical strip lights.
    Pb.quad((-xi, -d / 2, floor_z), (xi, -d / 2, floor_z), (xi, yi, floor_z), (-xi, yi, floor_z), "concrete_dirty")
    Pb.quad((-bay_w / 2, -d / 2, 0.0), (bay_w / 2, -d / 2, 0.0), (bay_w / 2, -d / 2, floor_z), (-bay_w / 2, -d / 2, floor_z), "concrete_dirty")
    for (a, b) in (((-xi, -yi), (-xi, yi)), ((-xi, yi), (xi, yi)), ((xi, yi), (xi, door_y + door_w / 2)),
                   ((xi, door_y - door_w / 2), (xi, -yi)),
                   ((xi, -yi), (bay_w / 2, -yi)), ((-bay_w / 2, -yi), (-xi, -yi))):
        Pb.quad((*a, floor_z), (*b, floor_z), (*b, ceil_z), (*a, ceil_z), "concrete_dirty")
    Pb.quad((xi, door_y + door_w / 2, door_h), (xi, door_y - door_w / 2, door_h),
            (xi, door_y - door_w / 2, ceil_z), (xi, door_y + door_w / 2, ceil_z), "concrete_dirty")   # over the door
    Pb.quad((bay_w / 2, -yi, bay_h), (-bay_w / 2, -yi, bay_h), (-bay_w / 2, -yi, ceil_z), (bay_w / 2, -yi, ceil_z), "concrete_dirty")
    Pb.quad((-xi, -yi, ceil_z), (-xi, yi, ceil_z), (xi, yi, ceil_z), (xi, -yi, ceil_z), "concrete_dirty")
    for y in (-2.4, 0.0, 2.4):
        Pb.box((0.0, y, ceil_z - 0.16), (2 * xi, 0.16, 0.30), "metal_dark")
        Pb.box((0.0, y - 0.6, ceil_z - 0.40), (3.2, 0.16, 0.05), "lamp_sodium")
    Pb.box((0.0, yi - 0.03, 2.25), (2.9, 0.06, 1.1), "wood_worn")     # pegboard over the bench
    for k, x in enumerate((-1.1, -0.55, 0.05, 0.6, 1.1)):
        Pb.box((x, yi - 0.08, 2.1 + 0.18 * (k % 2)), (0.06 + 0.04 * (k % 3), 0.04, 0.32), "metal_dark")
    # Workbench (v0 position: the M01 package socket sits on its top), tool chest, shelving, drum, tyres.
    Pb.box((0.0, 3.95, 0.90), (2.8, 0.9, 0.08), "wood_worn")
    for lx in (-1.25, 1.25):
        for ly in (3.60, 4.30):
            Pb.box((lx, ly, 0.45), (0.08, 0.08, 0.82), "metal_dark")
    Pb.box((0.0, 3.95, 0.22), (2.6, 0.8, 0.03), "wood_worn")
    Pb.box((2.55, 4.20, 0.55), (0.75, 0.48, 1.1), "metal_dark", bevel=0.02)
    for z in (0.35, 0.6, 0.85):
        Pb.box((2.55, 3.95, z), (0.68, 0.02, 0.03), "wood_worn")
    for sy in (-1.6, 1.6):                                             # shelving rack, left wall
        for sx in (-xi + 0.08, -xi + 0.62):
            Pb.box((sx, sy, 1.1), (0.05, 0.05, 2.2), "metal_dark")
    for z in (0.3, 1.0, 1.7):
        Pb.box((-xi + 0.35, 0.0, z), (0.6, 3.3, 0.03), "wood_worn")
    for (y, z, s) in ((-1.0, 1.02, 0.42), (0.1, 1.02, 0.36), (0.9, 1.72, 0.44), (-0.7, 0.32, 0.5)):
        Pb.box((-xi + 0.33, y, z + s / 2), (s, s * 1.2, s), "wood_worn")
    Pb.cyl((xi - 0.45, -yi + 0.6, 0.16 + 0.44), 0.29, 0.88, "metal_dark", segs=16)    # oil drum
    for k in range(3):                                                 # tyre stack
        Pb.cyl((xi - 0.55, 2.6, 0.16 + 0.11 + k * 0.22), 0.33, 0.21, "metal_dark", segs=16)
    Pb.socket("SOCKET_PackageBench", (0.0, 3.95, 0.94))
    # Collision: slab, walls (the bay stays open), lintel, roof, parapet, furniture.
    Pb.col_slab((w, d), floor_z)
    Pb.col_box((-w / 2 + t / 2, 0, h / 2), (t, d, h))
    y_lo, y_hi = door_y - door_w / 2, door_y + door_w / 2
    Pb.col_box((w / 2 - t / 2, (-d / 2 + y_lo) / 2, h / 2), (t, y_lo + d / 2, h))        # right wall, bay side of the door
    Pb.col_box((w / 2 - t / 2, (y_hi + d / 2) / 2, h / 2), (t, d / 2 - y_hi, h))         # right wall, back side
    Pb.col_box((w / 2 - t / 2, door_y, (door_h + h) / 2), (t, door_w, h - door_h))      # over the door
    Pb.col_box((0, d / 2 - t / 2, h / 2), (w, t, h))
    side = (w - bay_w) / 2
    for cx in (-(bay_w + side) / 2, (bay_w + side) / 2):
        Pb.col_box((cx, -d / 2 + t / 2, h / 2), (side, t, h))
    Pb.col_box((0, -d / 2 + t / 2, (bay_h + h) / 2), (bay_w, t, h - bay_h))
    Pb.col_box((0, 0, (ceil_z + h) / 2), (w, d, h - ceil_z))
    for (cx, cy, sx, sy) in ((0, -d / 2 + 0.11, w, 0.22), (0, d / 2 - 0.11, w, 0.22), (-w / 2 + 0.11, 0, 0.22, d), (w / 2 - 0.11, 0, 0.22, d)):
        Pb.col_box((cx, cy, h + 0.225), (sx, sy, 0.45))
    Pb.col_box((0.0, 3.95, 0.47), (2.8, 0.9, 0.94))
    Pb.col_box((2.55, 4.20, 0.55), (0.75, 0.48, 1.1))
    Pb.col_box((-xi + 0.35, 0.0, 1.1), (0.7, 3.4, 2.2))
    Pb.col_box((xi - 0.45, -yi + 0.6, 0.6), (0.6, 0.6, 0.88))
    Pb.col_box((xi - 0.55, 2.6, 0.5), (0.68, 0.68, 0.66))


BUILDINGS = {
    "SM_LA_Bldg_ShopStucco": (shop_stucco, "Environment/LA"),
    "SM_LA_Bldg_GarageM01": (garage_m01, "Environment/LA"),
    "SM_LA_Bldg_Apartment4F": (apartment_4f, "Environment/LA"),
    "SM_LA_Bldg_Motel": (motel, "Environment/LA"),
    "SM_LA_Bldg_GasStation": (gas_station, "Environment/LA"),
    "SM_LA_Bldg_Warehouse": (warehouse, "Environment/LA"),
    "SM_LA_Bldg_Hangar": (hangar, "Environment/LA"),
    "SM_LA_Bldg_OfficeDowntown": (office_downtown, "Environment/LA"),
    "SM_LA_Bldg_VillaCrestmont": (villa_crestmont, "Environment/LA"),
    "SM_LA_Bldg_LiquorStore": (liquor_store, "Environment/LA"),
}


# ------------------------------------------------------------------ New York (chapter 2, T-NY-01)
def _lintels(Pb, P, u, ops, mat, proud=0.07):
    for (u0, u1, v0, v1, kind) in ops:
        if kind == "glass":
            Pb.box(tuple(P((u0 + u1) / 2, v1 + 0.11, -proud / 2)), (u1 - u0 + 0.30, proud + 0.06, 0.20), mat, rot=(0, 0, _yaw(u)))


def _cornice(Pb, P, u, length, z, mat, proud=0.42, h=0.5, bracket_every=1.1):
    Pb.box(tuple(P(length / 2, z, -proud / 2)), (length + 0.2, proud, h), mat, rot=(0, 0, _yaw(u)))
    Pb.box(tuple(P(length / 2, z + h / 2 + 0.05, -proud / 2 - 0.04)), (length + 0.3, proud + 0.08, 0.10), mat, rot=(0, 0, _yaw(u)))
    k = 0.3
    while k < length - 0.2:
        Pb.box(tuple(P(k, z - h / 2 - 0.16, -proud * 0.4)), (0.16, proud * 0.8, 0.32), mat, rot=(0, 0, _yaw(u)))
        k += bracket_every


def brownstone(Pb):
    """Brooklyn brownstone row house, 6.5 x 13 m, 4 levels: garden level, raised parlour floor
    reached by a 9-step stoop with iron railings, lintels, bracketed cornice. Party walls are
    plain brick (row houses abut); the back has windows."""
    w, d = 6.5, 13.0
    zp, fh = 1.6, 3.0                      # parlour floor level, upper floor height
    h = zp + 3.2 + 2 * fh                  # 10.8
    ud = w * 0.72                          # parlour door (stoop side)
    ops = [(w * 0.25 - 0.55, w * 0.25 + 0.55, 0.35, 1.35, "glass")]                 # garden window
    ops.append((ud - 0.6, ud + 0.6, zp, zp + 2.75, "wood_door"))
    ops.append((w * 0.28 - 0.6, w * 0.28 + 0.6, zp + 0.45, zp + 2.85, "glass"))      # tall parlour window
    for f in range(2):
        z = zp + 3.2 + f * fh
        for uc in (w * 0.22, w * 0.5, w * 0.78):
            ops.append((uc - 0.5, uc + 0.5, z + 0.7, z + 2.45, "glass"))
    P, u, n, L = facade(Pb, "front", w, d, h, "brownstone", ops, depth=0.28, reveal="brownstone")
    _lintels(Pb, P, u, ops, "brownstone")
    _cornice(Pb, P, u, w, h - 0.3, "brownstone")
    band(Pb, w, d, zp + 3.2, "brownstone", proud=0.05, h=0.14, sides=("front",))
    for side in ("left", "right"):
        facade(Pb, side, w, d, h, "brick_ny", [])
    back = [(uc - 0.5, uc + 0.5, z + 0.8, z + 2.3, "glass") for z in (0.0, zp + 0.4, zp + 3.2, zp + 3.2 + fh) for uc in (w * 0.3, w * 0.7)]
    facade(Pb, "back", w, d, h, "brick_ny", back)
    # stoop: landing at the parlour door + 8 steps down to the sidewalk, iron railings
    yaw = _yaw(u)
    land = 1.2
    Pb.box(tuple(P(ud, zp / 2, -land / 2)), (1.6, land, zp), "brownstone", rot=(0, 0, yaw))
    steps = 8
    rise, tread = zp / (steps + 1), 0.28
    for i in range(steps):
        top = (i + 1) * rise
        run = (steps - i) * tread
        Pb.box(tuple(P(ud, top / 2, -(land + run / 2))), (1.6, run, top), "brownstone", rot=(0, 0, yaw))
    for s in (-0.8, 0.8):
        foot = land + steps * tread
        railing(Pb, [tuple(P(ud + s, zp, -0.05)), tuple(P(ud + s, zp, -land)), tuple(P(ud + s, rise, -foot))], h=0.95, post_every=0.9)
        Pb.box(tuple(P(ud + s, 0.55, -foot + 0.05)), (0.22, 0.22, 1.1), "brownstone", rot=(0, 0, yaw))      # newel
    # areaway railing in front of the garden window
    railing(Pb, [tuple(P(0.15, 0.0, -1.5)), tuple(P(ud - 1.0, 0.0, -1.5))], h=0.9, post_every=0.8)
    flat_roof(Pb, w, d, h, parapet=0.5, wall_mat="brick_ny")
    rooftop_unit(Pb, 0.8, 2.5, h, 0.7)
    Pb.col_box((0, 0, h / 2 + 0.25), (w, d, h + 0.5))
    Pb.col_box(tuple(P(ud, zp / 2, -(land + steps * tread) / 2)), (1.6, land + steps * tread, zp), rot=(0, 0, yaw))


def tenement(Pb):
    """Six-storey New York tenement, 15 x 18 m: two storefronts with signs, central door, two fire
    escapes, bracketed cornice, wooden water tank."""
    w, d, fh, nf = 15.0, 18.0, 3.1, 6
    h = fh * nf
    ops = [(0.8, 6.0, 0.45, 2.75, "store"), (6.9, 8.1, 0.1, 2.6, "door"), (9.0, 14.2, 0.45, 2.75, "store")]
    for f in range(1, nf):
        z = f * fh
        for uc in bays(w, 5, 1.0):
            ops.append((uc - 0.5, uc + 0.5, z + 0.85, z + 2.45, "glass"))
    P, u, n, L = facade(Pb, "front", w, d, h, "brick_ny", ops)
    _lintels(Pb, P, u, ops, "concrete_wall")
    band(Pb, w, d, fh - 0.05, "concrete_wall", proud=0.10, h=0.30, sides=("front",))
    sign(Pb, P, u, 3.4, 3.35, 4.6, 0.55, "label:Store1:SPIN CITY LAUNDROMAT|f4f0e6|1d4e89|768x96")
    sign(Pb, P, u, 11.6, 3.35, 4.6, 0.55, "label:Store2:CHECKS CASHED - MONEY ORDERS|1a1a1a|f2c230|768x96")
    awning(Pb, P, u, 6.9, 8.1, 2.9, depth=1.0, drop=0.25, mat="canvas")
    fire_escape(Pb, P, u, 2.6, nf, fh, width=3.0)
    fire_escape(Pb, P, u, 12.4, nf, fh, width=3.0)
    _cornice(Pb, P, u, w, h - 0.35, "concrete_wall", proud=0.5, h=0.55, bracket_every=1.3)
    for side, ln in (("right", d), ("left", d), ("back", w)):
        o2 = [(uc - 0.5, uc + 0.5, f * fh + 0.85, f * fh + 2.45, "glass") for f in range(1, nf) for uc in bays(ln, 4 if ln > 16 else 3, 1.0)]
        facade(Pb, side, w, d, h, "brick_ny", o2)
    flat_roof(Pb, w, d, h, parapet=0.9, wall_mat="brick_ny")
    water_tank(Pb, 3.5, 3.0, h)
    rooftop_unit(Pb, -4.0, 0.0, h)
    Pb.col_box((0, 0, h / 2 + 0.45), (w, d, h + 0.9))


def bodega(Pb):
    """Corner bodega, 9 x 9 m, two storeys: glass shop front on both street sides, door on the
    corner side, awnings, signs, a half-down roll shutter, one apartment floor above."""
    w, d, fh = 9.0, 9.0, 3.3
    h = 2 * fh
    front = [(0.6, 5.4, 0.5, 2.7, "store"), (6.0, 7.4, 0.1, 2.6, "door"), (7.8, 8.6, 0.5, 2.7, "store")]
    front += [(uc - 0.55, uc + 0.55, fh + 0.85, fh + 2.45, "glass") for uc in bays(w, 3, 1.1)]
    P, u, n, L = facade(Pb, "front", w, d, h, "brick_ny", front)
    right = [(0.6, 4.2, 0.5, 2.7, "store"), (4.8, 8.4, 0.5, 2.7, "rollup")]
    right += [(uc - 0.55, uc + 0.55, fh + 0.85, fh + 2.45, "glass") for uc in bays(d, 3, 1.1)]
    P2, u2, n2, L2 = facade(Pb, "right", w, d, h, "brick_ny", right)
    for side in ("left", "back"):
        facade(Pb, side, w, d, h, "brick_ny", [(uc - 0.55, uc + 0.55, fh + 0.85, fh + 2.45, "glass") for uc in bays(9.0, 3, 1.1)])
    awning(Pb, P, u, 0.4, 8.7, 3.0, depth=1.3, drop=0.35, mat="canvas")
    awning(Pb, P2, u2, 0.4, 8.7, 3.0, depth=1.3, drop=0.35, mat="canvas")
    sign(Pb, P, u, 4.5, 3.25, 7.6, 0.6, "label:Bodega:HOLLOW DELI & GROCERY|fff3d6|b3261e|1024x96")
    sign(Pb, P2, u2, 4.5, 3.25, 6.4, 0.6, "label:Bodega24:OPEN 24 HRS - COLD BEER - ATM|111111|f5d33b|1024x96")
    band(Pb, w, d, fh, "concrete_wall", proud=0.08, h=0.22)
    flat_roof(Pb, w, d, h, parapet=0.8, wall_mat="brick_ny")
    Pb.col_box((0, 0, h / 2 + 0.4), (w, d, h + 0.8))


def bank_ny(Pb):
    """Neoclassical savings bank (heist mission), 20 x 18 m limestone: stepped plinth, four-column
    portico with entablature + pediment, bronze doors, tall windows. Name is invented."""
    w, d, h = 20.0, 18.0, 12.5
    base = 1.2
    ops = [(8.6, 11.4, base, base + 5.2, "door")]
    for uc in (3.0, 6.0, 14.0, 17.0):
        ops.append((uc - 0.8, uc + 0.8, base + 1.0, base + 7.0, "glass"))
    P, u, n, L = facade(Pb, "front", w, d, h, "limestone", ops, depth=0.35, reveal="limestone")
    yaw = _yaw(u)
    # plinth + steps across the portico
    port = 3.2
    Pb.box(tuple(P(w / 2, base / 2, -port / 2)), (13.0, port, base), "limestone", rot=(0, 0, yaw))
    for i in range(5):
        top = base * (i + 1) / 6
        Pb.box(tuple(P(w / 2, top / 2, -(port + (5 - i) * 0.32 / 2) - 0.0)), (13.0 + (5 - i) * 0.3, (5 - i) * 0.32, top), "limestone", rot=(0, 0, yaw))
    # columns, capitals, entablature, pediment
    for uc in (5.6, 8.6, 11.4, 14.4):
        c = P(uc, 0.0, -port + 0.7)
        Pb.cyl((c.x, c.y, base + 0.25), 0.62, 0.5, "limestone", segs=16)                  # base
        Pb.cyl((c.x, c.y, base + 0.5 + 3.95), 0.52, 7.9, "limestone", segs=16, radius2=0.46)
        Pb.box((c.x, c.y, base + 8.6), (1.3, 1.3, 0.4), "limestone")                          # capital
    ent_z = base + 8.8
    Pb.box(tuple(P(w / 2, ent_z + 0.6, -port / 2)), (13.6, port + 0.4, 1.2), "limestone", rot=(0, 0, yaw))
    Pb.label(tuple(P(w / 2, ent_z + 0.6, -port - 0.21)), (11.5, 0.7), "label:BankName:HOLLOWAY & STERN SAVINGS BANK|3a3530|d9d2c2|1024x64", rot=(0, 0, yaw))
    pz = ent_z + 1.2
    a, b, c3 = P(w / 2 - 6.8, pz, -port - 0.2), P(w / 2 + 6.8, pz, -port - 0.2), P(w / 2, pz + 2.2, -port - 0.2)
    _tri(Pb, tuple(a), tuple(b), tuple(c3), "limestone")
    _tri(Pb, tuple(P(w / 2 + 6.8, pz, 0.0)), tuple(P(w / 2 - 6.8, pz, 0.0)), tuple(P(w / 2, pz + 2.2, 0.0)), "limestone")
    for (p0, p1) in ((P(w / 2 - 6.8, pz, -port / 2), P(w / 2, pz + 2.2, -port / 2)), (P(w / 2, pz + 2.2, -port / 2), P(w / 2 + 6.8, pz, -port / 2))):
        ln = (p1 - p0).length
        ang = math.atan2(p1.z - p0.z, (p1 - p0).dot(u))                     # rake pitch along the facade
        Pb.box(tuple((p0 + p1) / 2 + Vector((0, 0, 0.1))), (ln, port + 0.45, 0.25), "limestone", rot=(0, -ang, yaw))
    band(Pb, w, d, h - 0.6, "limestone", proud=0.25, h=0.5)
    for side, ln in (("right", d), ("left", d), ("back", w)):
        facade(Pb, side, w, d, h, "limestone", [(uc - 0.8, uc + 0.8, base + 1.0, base + 7.0, "glass") for uc in bays(ln, 4, 1.6)], depth=0.35, reveal="limestone")
    flat_roof(Pb, w, d, h, parapet=0.9, wall_mat="limestone", cap="limestone")
    Pb.col_box((0, 0, h / 2 + 0.45), (w, d, h + 0.9))
    Pb.col_box(tuple(P(w / 2, base / 2, -port / 2 - 0.8)), (13.0, port + 1.6, base), rot=(0, 0, yaw))
    # Automatic decimation collapses closed sills to repeated triangles. Rebuild
    # the main silhouette at two distances, keeping whole columns and all bays.
    for level in (1, 2):
        Pb.part(f'{Pb.name}_Mesh_LOD{level}')
        _bank_distance(Pb, w, d, h, port, base, ops, level)
    Pb.part('__main__')


def _bank_distance(Pb, w, d, h, port, base, ops, level):
    tall = h + .98
    Pb.box((0, 0, tall / 2), (w, d, tall), 'limestone')
    for side in ('front', 'left', 'right', 'back'):
        origin, normal, length = _frame(side, w, d)
        point, _, _ = _P(origin, normal)
        panes = ops if side == 'front' else [(x - .8, x + .8, base + 1, base + 7, 'glass')
                                              for x in bays(length, 4, 1.6)]
        for left, right, low, high, kind in panes:
            Pb.quad(point(left, low, -.04), point(right, low, -.04),
                    point(right, high, -.04), point(left, high, -.04),
                    'metal_dark' if kind == 'door' else 'window_glass')
    P, _, _ = _P(*_frame('front', w, d)[:2])
    Pb.box(tuple(P(w / 2, base / 2, -port / 2)), (13., port, base), 'limestone')
    Pb.box(tuple(P(w / 2, base / 4, -port - .8)), (14., 1.6, base / 2), 'limestone')
    for x in (5.6, 8.6, 11.4, 14.4):
        c = P(x, base + 4.4, -port + .7)
        if level == 1:
            Pb.cyl(tuple(c), .54, 8.8, 'limestone', segs=10, radius2=.46)
            Pb.box(tuple(P(x, base + 8.6, -port + .7)), (1.3, 1.3, .4), 'limestone')
        else:
            Pb.box(tuple(c), (1., 1., 8.8), 'limestone')
    Pb.box(tuple(P(w / 2, base + 9.4, -port / 2)), (13.6, port + .4, 1.2), 'limestone')
    Pb.label(tuple(P(w / 2, base + 9.4, -port - .21)), (11.5, .7),
             'label:BankName:HOLLOWAY & STERN SAVINGS BANK|3a3530|d9d2c2|1024x64')
    z = base + 10
    _tri(Pb, tuple(P(3.2, z, -port - .2)), tuple(P(16.8, z, -port - .2)), tuple(P(10, z + 2.2, -port - .2)), 'limestone')
    for sign_x in (-1, 1):
        Pb.box(tuple(P(10 + sign_x * 3.4, z + 1.2, -port / 2)), (math.hypot(6.8, 2.2), port + .45, .25),
               'limestone', rot=(0, sign_x * math.atan2(2.2, 6.8), 0))
    if level == 1:
        band(Pb, w, d, h - .6, 'limestone', proud=.25, h=.5)


def subway_entrance(Pb):
    """Sidewalk subway entrance: 2.2 x 5 m stairwell going 3.6 m down, green-painted railings on
    three sides, two lamp posts with green globes, station plate (invented stop). Origin = sidewalk
    level (the stairwell is below z = 0, so the asset is NOT re-grounded)."""
    Pb.keep_origin = True
    wi, ln, depth = 2.2, 5.0, 3.6
    steps = 18
    rise, run = depth / steps, (ln - 0.6) / steps
    for i in range(steps):
        top = -(i + 1) * rise
        y = -ln / 2 + 0.3 + (i + 0.5) * run
        Pb.box((0, y, top - 0.1), (wi - 0.1, run + 0.02, 0.2), "concrete")
    for sx in (-1, 1):                                     # stairwell walls
        Pb.box((sx * (wi / 2 + 0.1), 0, -depth / 2), (0.2, ln + 0.2, depth), "concrete")
    Pb.box((0, ln / 2 + 0.1, -depth / 2), (wi + 0.4, 0.2, depth), "concrete")
    Pb.box((0, ln / 2 - 0.3, -depth - 0.1), (wi, 0.8, 0.2), "concrete")       # bottom landing
    pts = [(-wi / 2 - 0.1, -ln / 2, 0.0), (-wi / 2 - 0.1, ln / 2 + 0.1, 0.0), (wi / 2 + 0.1, ln / 2 + 0.1, 0.0), (wi / 2 + 0.1, -ln / 2, 0.0)]
    railing(Pb, pts, h=1.05, mat="metal_green", post_every=1.0)
    for sx in (-1, 1):
        x, y = sx * (wi / 2 + 0.1), -ln / 2
        Pb.cyl((x, y, 1.35), 0.05, 2.7, "metal_green", segs=10)
        Pb.sphere((x, y, 2.85), 0.2, "lamp_globe_green", segs=14, rings=10)
    Pb.box((0, ln / 2 + 0.1, 1.35), (wi + 0.2, 0.06, 0.55), "metal_dark")
    Pb.label((0, ln / 2 + 0.06, 1.35), (wi * 0.95, 0.5), "label:Subway:SUBWAY  -  HOLLOW AV|ffffff|1a1a1a|768x160", rot=(0, 0, math.pi))
    Pb.label((0, ln / 2 + 0.14, 1.35), (wi * 0.95, 0.5), "label:Subway2:SUBWAY  -  HOLLOW AV|ffffff|1a1a1a|768x160")
    for (cx, cy, sx, sy) in ((-wi / 2 - 0.1, 0.05, 0.12, ln + 0.1), (wi / 2 + 0.1, 0.05, 0.12, ln + 0.1), (0, ln / 2 + 0.1, wi + 0.3, 0.12)):
        Pb.col_box((cx, cy, 0.5), (sx, sy, 1.0))


BUILDINGS.update({
    "SM_NY_Bldg_Brownstone": (brownstone, "Environment/NY"),
    "SM_NY_Bldg_Tenement": (tenement, "Environment/NY"),
    "SM_NY_Bldg_Bodega": (bodega, "Environment/NY"),
    "SM_NY_Bldg_Bank": (bank_ny, "Environment/NY"),
    "SM_NY_SubwayEntrance": (subway_entrance, "Environment/NY"),
})
