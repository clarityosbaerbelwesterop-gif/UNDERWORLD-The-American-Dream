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


def facade(Pb, side, w, d, height, mat, openings, depth=0.22, reveal="concrete", sills=True, sill_mat="concrete"):
    """openings: [(u0, u1, v0, v1, kind)], kind in glass|door|rollup|store|curtain|dark."""
    origin, normal, length = _frame(side, w, d)
    Pb.wall(origin, normal, length, height, mat, [o[:4] for o in openings], reveal_mat=reveal, depth=depth)
    P, u, n = _P(origin, normal)
    fills = {"glass": "window_glass", "store": "window_glass", "door": "metal_dark", "rollup": "rollup_door",
             "curtain": "curtain_glass", "dark": "metal_dark", "wood_door": "wood"}
    for (u0, u1, v0, v1, kind) in openings:
        dd = depth - 0.01
        Pb.quad(P(u0, v0, dd), P(u1, v0, dd), P(u1, v1, dd), P(u0, v1, dd), fills[kind])
        if kind == "glass" and sills:
            c = P((u0 + u1) / 2, v0 - 0.035, -0.04)
            Pb.box(tuple(c), (u1 - u0 + 0.12, 0.10, 0.07), sill_mat, rot=(0, 0, _yaw(u)))
        if kind in ("glass", "store"):                     # mullion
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
        Pb.box(tuple(c), (length + 2 * proud, proud, h), mat, rot=(0, 0, _yaw(u)))


def flat_roof(Pb, w, d, h, parapet=0.9, wall_mat="concrete", cap="concrete"):
    Pb.quad((-w / 2, -d / 2, h), (w / 2, -d / 2, h), (w / 2, d / 2, h), (-w / 2, d / 2, h), "roof_gravel")
    t = 0.22
    for (cx, cy, sx, sy) in ((0, -d / 2 + t / 2, w, t), (0, d / 2 - t / 2, w, t), (-w / 2 + t / 2, 0, t, d), (w / 2 - t / 2, 0, t, d)):
        Pb.box((cx, cy, h + parapet / 2), (sx, sy, parapet), wall_mat)
        Pb.box((cx, cy, h + parapet + 0.04), (sx + 0.06, sy + 0.06, 0.08), cap)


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
        band(Pb, w, d, f * fh, "concrete", proud=0.04, h=0.12)
    band(Pb, w, d, h - 0.3, "concrete", proud=0.18, h=0.35)                 # cornice
    fire_escape(Pb, P, u, w * 0.30, nf, fh, width=3.4)
    awning(Pb, P, u, w / 2 - 1.1, w / 2 + 1.1, 3.0, depth=1.2, drop=0.3, mat="paint_green")
    sign(Pb, P, u, w / 2, 3.35, 2.2, 0.35, "label:AptName:THE CALLOWAY|f1e6c8|2b2b2b|512x96")
    flat_roof(Pb, w, d, h, parapet=0.8, wall_mat="brick")
    water_tank(Pb, 3.5, 2.0, h)
    rooftop_unit(Pb, -4.0, 1.5, h)
    rooftop_unit(Pb, -1.5, 3.0, h, 0.8)
    Pb.col_box((0, 0, h / 2 + 0.4), (w, d, h + 0.8))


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
    P, u, n, L = facade(Pb, "front", w, d, h, "stucco_cream", ops)
    for side, ln in (("right", d), ("left", d)):
        facade(Pb, side, w, d, h, "stucco_cream", [(ln / 2 - 0.7, ln / 2 + 0.7, f * fh + 1.0, f * fh + 2.1, "glass") for f in range(2)])
    facade(Pb, "back", w, d, h, "stucco_cream", [(uc - 0.4, uc + 0.4, f * fh + 1.5, f * fh + 2.2, "glass") for f in range(2) for uc in bays(w, rooms, 0.8)])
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
    Pb.col_box((0, ky, kh / 2), (kw, kd, kh + 0.5))
    for x in (-5.0, 5.0):
        Pb.col_box((x, -4.0, 0.9), (1.2, 5.0, 1.8))
        for y in (-7.0, -1.0):
            Pb.col_box((x, y, ch / 2), (0.45, 0.45, ch))
    Pb.col_box((0, -4.0, ch + 0.35), (cw, cd, 0.7))
    Pb.col_box((9.5, -9.5, 3.0), (0.3, 0.3, 6.0))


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
    band(Pb, w, d, 1.0, "concrete", proud=0.06, h=2.0)                           # concrete plinth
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
    Pb.col_box((0, 0, (hw + rise) / 2), (w, d, hw + rise))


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
    Pb.box((2.0, 3.0, h + 3.65), (8.3, 6.3, 0.1), "concrete")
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
        facade(Pb, side, w, d, h, "plaster_white", [(uc - 0.8, uc + 0.8, f * fh + 0.9, f * fh + 2.5, "glass") for f in range(2) for uc in bays(ln, 2, 1.6)])
    facade(Pb, "back", w, d, h, "plaster_white", [(2.0, 16.0, 0.05, 2.8, "store")] + [(uc - 1.0, uc + 1.0, fh + 0.9, fh + 2.6, "glass") for uc in bays(w, 4, 2.0)])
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
    """Corner liquor store 12 x 10 x 4.6 m: storefront with security bars, awning, roof sign."""
    w, d, h = 12.0, 10.0, 4.6
    ops = [(0.8, 4.6, 0.6, 3.0, "store"), (5.1, 6.9, 0.05, 2.6, "door"), (7.4, 11.2, 0.6, 3.0, "store")]
    P, u, n, L = facade(Pb, "front", w, d, h, "stucco_peach", ops, depth=0.22)
    facade(Pb, "right", w, d, h, "stucco_peach", [(1.0, 4.0, 0.6, 2.6, "store")])
    facade(Pb, "back", w, d, h, "stucco_peach", [(w - 2.0, w - 1.0, 0.05, 2.2, "door")])
    facade(Pb, "left", w, d, h, "stucco_peach", [])
    for (u0, u1, v0, v1, k) in ops:                                     # security bars on the shop windows
        if k == "store":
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
    Pb.col_box((0, 0, h / 2 + 0.35), (w, d, h + 0.7))


# ------------------------------------------------------------------ T-BLDG-03: hero rebuild of the two most
# repeated LA buildings (ShopStucco x92, GarageM01 x131 in the open world). Same names, footprints, front (-Y),
# heights and the M01 bench socket as the old build_la_kit boxes, so the built world cells and the Dead Drop
# level pick them up without a rebuild.
def window_ac(Pb, P, u, uc, v, mat="metal_dark"):
    """Window air-conditioner under a sill: housing, louvred face, drip tray."""
    yaw = _yaw(u)
    Pb.box(tuple(P(uc, v - 0.26, -0.20)), (0.66, 0.46, 0.42), mat, bevel=0.015, rot=(0, 0, yaw))
    for k in range(4):
        Pb.box(tuple(P(uc - 0.18 + k * 0.12, v - 0.26, -0.415)), (0.05, 0.01, 0.30), "plaster_white", rot=(0, 0, yaw))
    Pb.box(tuple(P(uc, v - 0.52, -0.25)), (0.5, 0.20, 0.03), mat, rot=(0, 0, yaw))


def downpipe(Pb, x, y, h, mat="metal_dark"):
    """Rain-water downpipe with a hopper head and wall brackets, from the parapet to the pavement."""
    Pb.tube([(x, y, h - 0.3), (x, y, 0.25), (x, y - 0.18, 0.05)], 0.045, mat, segs=8)
    Pb.box((x, y, h - 0.18), (0.22, 0.22, 0.22), mat)
    z = 1.0
    while z < h - 0.5:
        Pb.box((x, y + 0.04, z), (0.14, 0.06, 0.04), mat)
        z += 1.8


def shop_stucco(Pb):
    """Two-storey LA stucco storefront, 10 x 8 x 7.2 m (store below, apartment above). Brick bulkheads under
    aluminium shop windows, recessed glazed door, striped awning, sign band, string course, upper sash
    windows with sills, lintels and two window ACs, cornice + parapet, downpipe, rooftop unit and vents."""
    w, d, h, gf = 10.0, 8.0, 7.2, 4.0
    ops = [(0.55, 3.95, 0.65, 3.15, "store"), (4.35, 5.65, 0.05, 2.75, "door"), (6.05, 9.45, 0.65, 3.15, "store")]
    ups = [(uc - 0.62, uc + 0.62, gf + 0.75, gf + 2.35, "glass") for uc in (1.45, 3.85, 6.15, 8.55)]
    P, u, n, L = facade(Pb, "front", w, d, h, "stucco_cream", ops + ups, depth=0.24, reveal="plaster_white",
                        sill_mat="plaster_white")
    yaw = _yaw(u)
    for (u0, u1, v0, v1, k) in ops:
        if k == "store":                                            # brick bulkhead + shop-window frame
            Pb.box(tuple(P((u0 + u1) / 2, v0 / 2, -0.04)), (u1 - u0 + 0.2, 0.08, v0), "brick", rot=(0, 0, yaw))
            Pb.box(tuple(P((u0 + u1) / 2, v0 + 0.03, -0.06)), (u1 - u0 + 0.24, 0.14, 0.06), "plaster_white", rot=(0, 0, yaw))
        for (a, b, c, e) in ((u0 - 0.04, u0 + 0.0, v0, v1), (u1, u1 + 0.04, v0, v1), (u0 - 0.04, u1 + 0.04, v1, v1 + 0.05)):
            Pb.box(tuple(P((a + b) / 2, (c + e) / 2, -0.02)), (b - a, 0.06, e - c), "metal_dark", rot=(0, 0, yaw))
    _lintels(Pb, P, u, ups, "plaster_white", proud=0.06)
    window_ac(Pb, P, u, 3.85, gf + 0.75)
    window_ac(Pb, P, u, 8.55, gf + 0.75)
    Pb.box(tuple(P(w / 2, gf - 0.08, -0.07)), (w + 0.1, 0.14, 0.16), "plaster_white", rot=(0, 0, yaw))   # string course
    awning(Pb, P, u, 0.4, 9.6, 3.55, depth=1.25, drop=0.42, mat="paint_red")
    sign(Pb, P, u, w / 2, 3.78, 6.8, 0.38, "label:ShopSign:MERCADO ELENA  -  ABARROTES|fff4d6|1f4b3a|1024x96",
         proud=0.06, mat="metal_dark")
    # right flank: upper windows only; left flank: blank party wall with a faded painted ad; back: door + window
    o2 = [(uc - 0.55, uc + 0.55, gf + 0.75, gf + 2.25, "glass") for uc in (2.2, 5.8)]
    Pr, ur, nr, Lr = facade(Pb, "right", w, d, h, "stucco_cream", o2, reveal="plaster_white", sill_mat="plaster_white")
    _lintels(Pb, Pr, ur, o2, "plaster_white", proud=0.06)
    facade(Pb, "left", w, d, h, "stucco_cream", [], reveal="plaster_white")
    o3, nrm3, ln3 = _frame("left", w, d)
    Pl, ul, nl = _P(o3, nrm3)
    Pb.label(tuple(Pl(ln3 / 2, 5.0, -0.006)), (5.2, 1.6), "label:ShopAd:ICE  -  TORTILLAS  -  PHONE CARDS|f2e3b6|8a2b1c|512x160", rot=(0, 0, _yaw(ul)))
    facade(Pb, "back", w, d, h, "stucco_cream", [(1.0, 2.1, 0.05, 2.3, "door"), (6.5, 7.7, gf + 0.8, gf + 2.2, "glass")],
           reveal="plaster_white", sill_mat="plaster_white")
    Pb.box((0, -d / 2 - 0.09, h - 0.22), (w + 0.36, 0.18, 0.30), "plaster_white")                             # cornice
    Pb.box((0, -d / 2 - 0.05, h - 0.42), (w + 0.2, 0.10, 0.10), "plaster_white")
    flat_roof(Pb, w, d, h, parapet=0.55, wall_mat="stucco_cream", cap="plaster_white")
    downpipe(Pb, w / 2 - 0.25, -d / 2 - 0.08, h + 0.4)
    rooftop_unit(Pb, 2.0, 1.6, h, 0.9)
    for (x, y) in ((-2.5, 2.0), (-3.4, 0.8)):
        Pb.cyl((x, y, h + 0.35), 0.07, 0.7, "metal_dark", segs=8)
        Pb.cyl((x, y, h + 0.74), 0.12, 0.08, "metal_dark", segs=8)
    Pb.col_box((0, 0, h / 2 + 0.28), (w, d, h + 0.55))


def garage_m01(Pb):
    """Auto-repair garage 12 x 10 x 4.8 m with a walk-in bay (M01 Dead Drop). Interior kept exactly where the
    level needs it: 4.8 x 3.48 m open roll-up bay on -Y, workbench on the back wall carrying SOCKET_PackageBench
    at (0, 3.95, 0.94). New: stucco shell with pilasters and coping, slatted roll-up door rolled into a hood,
    sign band, side office window with bars, downpipes; inside a pegboard, steel shelving, oil drums, tyre
    stack and a fluorescent tube - all along the side walls, the path to the bench stays clear."""
    w, d, h, t = 12.0, 10.0, 4.6, 0.30
    bay0, bay1, bay_h = -2.4, 2.4, 3.48
    # shell: no coplanar overlaps anywhere (Cycles renders them black, Godot z-fights) - side walls run the
    # full depth, front/back walls sit between them, the floor slab is inset, pilasters stand proud
    Pb.box((0, 0, 0.08), (w - 0.04, d - 0.04, 0.16), "concrete")                       # floor slab (inset)
    Pb.box((0, 0, h + 0.15), (w + 0.2, d + 0.2, 0.30), "concrete")                      # roof slab (eave)
    wi = w / 2 - t                                                                      # inner face of the side walls
    Pb.box((0, d / 2 - t / 2, h / 2), (2 * wi, t, h), "stucco_sand")                    # back wall
    for sx in (-1, 1):
        Pb.box((sx * (w / 2 - t / 2), 0, h / 2), (t, d, h), "stucco_sand")              # side walls
    Pb.box(((-wi + bay0) / 2, -d / 2 + t / 2, h / 2), (bay0 + wi, t, h), "stucco_sand")       # front piers
    Pb.box(((wi + bay1) / 2, -d / 2 + t / 2, h / 2), (wi - bay1, t, h), "stucco_sand")
    Pb.box((0, -d / 2 + t / 2, (bay_h + h) / 2), (bay1 - bay0, t, h - bay_h), "stucco_sand")    # header
    # parapet with a concrete cap on the roof slab
    pz, ph, pt = h + 0.30, 0.45, 0.2
    for (cx, cy, sx_, sy_) in ((0, -d / 2 - 0.1 + pt / 2, w + 0.2, pt), (0, d / 2 + 0.1 - pt / 2, w + 0.2, pt),
                               (-w / 2 - 0.1 + pt / 2, 0, pt, d + 0.2 - 2 * pt), (w / 2 + 0.1 - pt / 2, 0, pt, d + 0.2 - 2 * pt)):
        Pb.box((cx, cy, pz + ph / 2), (sx_, sy_, ph), "stucco_sand")
        Pb.box((cx, cy, pz + ph + 0.04), (sx_ + 0.06, sy_ + 0.06, 0.08), "concrete")
    # pilasters (corner ones wrap 6 cm past the side walls), plinth on three sides
    for x in (-w / 2 + 0.22, bay0 - 0.25, bay1 + 0.25, w / 2 - 0.22):
        wd = 0.56 if abs(abs(x) - (w / 2 - 0.22)) < 1e-6 else 0.5
        Pb.box((x, -d / 2 - 0.06, h / 2), (wd, 0.12, h), "stucco_sand")
    Pb.box((0, -d / 2 - 0.05, 0.25), (w + 0.08, 0.1, 0.5), "concrete")
    for sx in (-1, 1):
        Pb.box((sx * (w / 2 + 0.05), 0.0, 0.25), (0.1, d - 0.2, 0.5), "concrete")
    # roll-up door: slatted curtain parked in a steel hood above the opening + side guides
    Pb.box((0, -d / 2 - 0.12, bay_h + 0.32), (bay1 - bay0 + 0.3, 0.42, 0.62), "metal_dark", bevel=0.02)
    for k in range(4):
        Pb.box((0, -d / 2 + 0.05, bay_h - 0.05 - k * 0.11), (bay1 - bay0 - 0.04, 0.05, 0.10), "rollup_door")
    for x in (bay0 + 0.04, bay1 - 0.04):
        Pb.box((x, -d / 2 + 0.03, bay_h / 2), (0.08, 0.12, bay_h), "metal_dark")
    sign(Pb, lambda uu, vv, dd=0.0: Vector((uu - w / 2, -d / 2 - 0.12 - dd, vv)), Vector((1, 0, 0)), w / 2, 4.12, 4.4, 0.5,
         "label:GarageSign:AUTO  -  TIRES  -  BRAKES|f5f5f0|8b1d17|1024x112", proud=0.06, mat="metal_dark")
    # side office window (left flank) with security bars, a back door, downpipes
    Pb.box((-w / 2 - 0.02, -1.5, 1.75), (0.04, 1.6, 1.2), "window_glass")
    Pb.box((-w / 2 - 0.05, -1.5, 1.12), (0.12, 1.75, 0.08), "concrete")
    for k in range(9):
        Pb.box((-w / 2 - 0.07, -2.25 + k * 0.19, 1.75), (0.02, 0.02, 1.2), "metal_dark")
    for x in (-w / 2 + 0.25, w / 2 - 0.25):
        downpipe(Pb, x, -d / 2 - 0.2, h + 0.3)
    # interior: workbench (same top + legs as before), pegboard, shelving, drums, tyres, fluorescent tube
    Pb.box((0.0, 3.95, 0.90), (2.8, 0.90, 0.08), "plywood", bevel=0.01)
    for lx in (-1.25, 1.25):
        for ly in (3.60, 4.30):
            Pb.box((lx, ly, 0.45), (0.08, 0.08, 0.88), "metal_dark")
    Pb.box((0.0, 4.32, 0.40), (2.6, 0.6, 0.03), "plywood")                             # lower shelf
    Pb.box((0.0, d / 2 - t - 0.02, 1.85), (2.6, 0.03, 1.1), "plywood")                  # pegboard
    for k in range(6):
        Pb.box((-1.0 + k * 0.4, d / 2 - t - 0.06, 1.75 + (k % 2) * 0.25), (0.05, 0.05, 0.32), "metal_dark")
    for y in (-2.6, -0.6, 1.4):                                                         # steel shelving, right wall
        Pb.box((w / 2 - t - 0.3, y, 1.0), (0.55, 1.8, 0.04), "metal_dark")
        Pb.box((w / 2 - t - 0.3, y, 1.8), (0.55, 1.8, 0.04), "metal_dark")
        for (yy, zz) in ((y - 0.5, 1.12), (y + 0.4, 1.12), (y, 1.92)):
            Pb.box((w / 2 - t - 0.32, yy, zz), (0.4, 0.45, 0.22), "plywood")   # parts cartons
        for dy in (-0.88, 0.88):
            Pb.box((w / 2 - t - 0.3, y + dy, 1.1), (0.5, 0.04, 2.2), "metal_dark")
    for (x, y) in ((-w / 2 + t + 0.45, 3.9), (-w / 2 + t + 0.45, 3.2), (-w / 2 + t + 1.05, 3.9)):   # oil drums
        Pb.cyl((x, y, 0.16 + 0.44), 0.29, 0.88, "metal_dark", segs=14)
    for k in range(4):                                                                  # tyre stack
        Pb.cyl((-w / 2 + t + 0.5, 1.0, 0.16 + 0.11 + k * 0.22), 0.33, 0.21, "metal_dark", segs=14)
    Pb.box((0.0, 0.5, h - 0.12), (1.6, 0.16, 0.06), "light_panel")
    Pb.box((0.0, 0.5, h - 0.07), (1.7, 0.22, 0.05), "metal_dark")
    # collision: floor slab, walls, piers, header, roof, bench top, shelving, drums (no trimesh soup)
    Pb.col_slab((w, d), 0.16)
    Pb.col_box((0, d / 2 - t / 2, h / 2), (w, t, h))
    for sx in (-1, 1):
        Pb.col_box((sx * (w / 2 - t / 2), 0, h / 2), (t, d, h))
    Pb.col_box(((-w / 2 + bay0) / 2, -d / 2 + t / 2, h / 2), (bay0 + w / 2, t, h))
    Pb.col_box(((w / 2 + bay1) / 2, -d / 2 + t / 2, h / 2), (w / 2 - bay1, t, h))
    Pb.col_box((0, -d / 2 + t / 2, (bay_h + h) / 2), (bay1 - bay0, t, h - bay_h))
    Pb.col_box((0, 0, h + 0.4), (w + 0.2, d + 0.2, 0.8))
    Pb.col_box((0.0, 3.95, 0.47), (2.8, 0.9, 0.94))
    Pb.col_box((w / 2 - t - 0.3, -0.6, 1.1), (0.55, 5.8, 2.2))
    Pb.col_box((-w / 2 + t + 0.75, 3.55, 0.6), (1.2, 1.3, 0.9))
    Pb.sockets = [("SOCKET_PackageBench", (0.0, 3.95, 0.94))]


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
    _lintels(Pb, P, u, ops, "concrete")
    band(Pb, w, d, fh - 0.05, "concrete", proud=0.10, h=0.30, sides=("front",))
    sign(Pb, P, u, 3.4, 3.35, 4.6, 0.55, "label:Store1:SPIN CITY LAUNDROMAT|f4f0e6|1d4e89|768x96")
    sign(Pb, P, u, 11.6, 3.35, 4.6, 0.55, "label:Store2:CHECKS CASHED - MONEY ORDERS|1a1a1a|f2c230|768x96")
    awning(Pb, P, u, 6.9, 8.1, 2.9, depth=1.0, drop=0.25, mat="canvas")
    fire_escape(Pb, P, u, 2.6, nf, fh, width=3.0)
    fire_escape(Pb, P, u, 12.4, nf, fh, width=3.0)
    _cornice(Pb, P, u, w, h - 0.35, "concrete", proud=0.5, h=0.55, bracket_every=1.3)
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
    band(Pb, w, d, fh, "concrete", proud=0.08, h=0.22)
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
