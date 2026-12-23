"""Yard set (T-OW-21): what stands behind the houses, so that the middle of a block is a place.
Real dimensions in metres, front = -Y, ground at z = 0. Collision is what is drawn unless noted.
"""
import math
import random

from mathutils import Matrix

from . import kit
from .foliage import leaves

TAU = math.tau
for _name, _rgb, _rough in (("cloth_white", (0.80, 0.79, 0.75), 0.85), ("cloth_blue", (0.16, 0.27, 0.46), 0.88),
                            ("cloth_red", (0.55, 0.14, 0.12), 0.88), ("cloth_mustard", (0.66, 0.47, 0.15), 0.88),
                            ("pool_water", (0.10, 0.42, 0.50), 0.05),
                            ("plastic_white", (0.76, 0.76, 0.73), 0.42), ("charcoal", (0.13, 0.125, 0.12), 0.95), ("soil", (0.17, 0.12, 0.08), 0.95)):
    kit.MATERIALS.setdefault(_name, (None, _rgb, 1.0, 0.0, _rough, 0.0))
kit.MATERIALS.setdefault("pool_tile", ("gen:own_mosaic", (0.30, 0.55, 0.65), 0.3, 0.0, 0.0, 0.8))
kit.MATERIALS.setdefault("cont_blue", ("gen:own_paint", (0.13, 0.25, 0.42), 2.0, 0.05, 0.10, 0.6))
kit.MATERIALS.setdefault("cont_red", ("gen:own_paint", (0.43, 0.15, 0.10), 2.0, 0.05, 0.10, 0.6))


def _cloth(P, x0, x1, top, drop, mat, sway, cells=4):
    """A piece of laundry hanging from (x0..x1, y=0, top), slightly blown: both sides drawn."""
    n = 5
    m = P.mark()
    grid = []
    for j in range(cells + 1):
        v = j / cells
        grid.append([(x0 + (x1 - x0) * i / n, math.sin(i * 1.7 + x0 * 5) * 0.035 * v + sway * v * v, top - drop * v) for i in range(n + 1)])
    for j in range(cells):
        for i in range(n):
            a, b, c, d = grid[j + 1][i], grid[j + 1][i + 1], grid[j][i + 1], grid[j][i]
            P.quad(a, b, c, d, mat)
            back = [(q[0], q[1] + 0.004, q[2]) for q in (b, a, d, c)]
            P.quad(*back, mat)
    rim = grid[0] + [row[-1] for row in grid[1:]] + grid[-1][-2::-1] + [row[0] for row in grid[-2:0:-1]]      # hem: one closed body
    for a, b in zip(rim, rim[1:] + rim[:1]):
        P.quad(a, b, (b[0], b[1] + 0.004, b[2]), (a[0], a[1] + 0.004, a[2]), mat)
    P.weld(m)


def clothesline(P):
    """Two T-posts 4 m apart, three lines, a day's washing."""
    for x in (-2.0, 2.0):
        P.cyl((x, 0, 0.95), 0.035, 1.9, "metal_galv", segs=8)
        P.box((x, 0, 1.9), (0.05, 1.3, 0.05), "metal_galv", bevel=0.006)
    P.part("SM_LA_Clothesline_Wires")                                          # thin line: nothing collides with it
    for y in (-0.6, 0.0, 0.6):
        P.tube([(-2.0, y, 1.92), (-0.7, y, 1.86), (0.7, y, 1.86), (2.0, y, 1.92)], 0.005, "plastic_grey", segs=4)
    P.part("__main__")
    rng = random.Random(7)
    wash = {-0.6: [(-1.75, -0.35, 1.25, "cloth_white"), (0.05, 1.45, 1.20, "cloth_blue")],
            0.0: [(-1.6, -1.05, 0.62, "cloth_red"), (-0.85, -0.3, 0.64, "cloth_white"), (-0.1, 0.45, 0.62, "cloth_mustard"), (0.7, 1.05, 0.95, "cloth_blue"), (1.15, 1.5, 0.95, "cloth_blue")],
            0.6: [(-1.2, 0.3, 0.75, "cloth_mustard"), (0.6, 1.7, 1.15, "cloth_white")]}
    for y, row in wash.items():
        for x0, x1, drop, mat in row:
            m = P.mark()
            _cloth(P, x0, x1, 1.875, drop, mat, rng.uniform(0.04, 0.13))
            P.transform_since(m, lambda v, y=y: v + type(v)((0, y, 0)))
    P.col_exact()


def picnic_table(P):
    for i in range(5):
        P.box((0, -0.30 + 0.15 * i, 0.74), (1.8, 0.135, 0.04), "wood_worn", bevel=0.005)
    for s in (-1, 1):
        for k in (0, 1):
            P.box((0, s * (0.66 + 0.14 * k), 0.44), (1.8, 0.125, 0.04), "wood_worn", bevel=0.005)
    for x in (-0.6, 0.6):
        P.box((x, 0, 0.42), (0.05, 1.62, 0.09), "wood_worn")
        P.box((x, 0, 0.69), (0.05, 0.70, 0.07), "wood_worn")
        for s in (-1, 1):
            P.box((x + 0.05, s * 0.42, 0.36), (0.045, 0.09, 0.84), "wood_worn", rot=(s * 0.42, 0, 0))
    P.cyl((0.35, 0.1, 0.82), 0.032, 0.12, "paint_red", segs=10)
    P.cyl((-0.42, -0.12, 0.82), 0.032, 0.12, "chrome", segs=10)
    P.box((-0.05, 0.02, 0.785), (0.34, 0.26, 0.05), "paper_brown", bevel=0.004)
    P.col_exact()


def lawn_chair(P):
    """White plastic garden chair."""
    for x in (-0.24, 0.24):
        P.tube([(x, -0.25, 0.0), (x * 0.96, -0.21, 0.42)], 0.018, "plastic_white", segs=6)
        P.tube([(x, 0.28, 0.0), (x * 0.92, 0.18, 0.42), (x * 0.9, 0.30, 0.86)], 0.018, "plastic_white", segs=6)
        P.tube([(x * 0.98, -0.23, 0.42), (x * 1.08, -0.22, 0.62), (x * 1.08, 0.23, 0.64)], 0.02, "plastic_white", segs=6)
    P.box((0, -0.02, 0.42), (0.46, 0.44, 0.025), "plastic_white")
    for i in range(5):
        P.box((-0.16 + 0.08 * i, 0.245, 0.65), (0.05, 0.018, 0.44), "plastic_white", rot=(-0.26, 0, 0))
    P.box((0, 0.305, 0.86), (0.44, 0.025, 0.06), "plastic_white", bevel=0.008)
    P.col_exact()


def grill(P):
    """Oil-drum barbecue on legs, lid up, coal, two shelves."""
    import bmesh  # noqa: F401  (kit owns the mesh)
    n = 12
    r, w = 0.29, 0.86
    for i in range(n // 2):                                                       # lower half of the drum
        a0, a1 = math.pi + math.pi * i / (n // 2), math.pi + math.pi * (i + 1) / (n // 2)
        p = lambda a, x, k=1.0: (x, math.cos(a) * r * k, 0.82 + math.sin(a) * r * k)
        P.quad(p(a0, w / 2), p(a0, -w / 2), p(a1, -w / 2), p(a1, w / 2), "metal_rust")
        P.quad(p(a0, -w / 2, 0.96), p(a0, w / 2, 0.96), p(a1, w / 2, 0.96), p(a1, -w / 2, 0.96), "metal_dark")
        q = lambda a, x: (x, r + 0.02 + r * math.cos(a) * 0.25 - r * 0.25, 0.84 + r - r * math.cos(a - math.pi))
        P.quad(q(a0, -w / 2), q(a0, w / 2), q(a1, w / 2), q(a1, -w / 2), "metal_rust")
        P.quad(q(a0, w / 2), q(a0, -w / 2), q(a1, -w / 2), q(a1, w / 2), "metal_dark")
    for x in (-w / 2, w / 2):
        P.cyl((x, 0, 0.70), 0.24, 0.02, "metal_rust", segs=12, rot=(0, math.pi / 2, 0))
    P.box((0, 0, 0.72), (w * 0.94, 0.40, 0.06), "charcoal", bevel=0.015)
    for i in range(9):
        P.tube([(-0.38 + 0.095 * i, -0.27, 0.835), (-0.38 + 0.095 * i, 0.27, 0.835)], 0.0115, "metal_galv", segs=4)
    for x in (-0.33, 0.33):
        for y in (-0.2, 0.2):
            P.tube([(x, y * 0.7, 0.66), (x * 1.1, y * 1.2, 0.0)], 0.016, "metal_dark", segs=6)
    P.box((0.66, 0, 0.80), (0.42, 0.40, 0.025), "wood_worn")
    P.col_exact()
    P.col_box((0, 0, 0.67), (w, 2 * r, 0.30))                                     # the thin shell and the raised lid
    P.col_box((0, 0.02 + r * 0.75, 0.84 + r), (w, 0.012, 2.04 * r), rot=(-0.245, 0, 0))


def shed(P):
    """Garden shed 2.4 x 1.9 m, boarded, shallow tin roof, padlocked double door in front."""
    w, d, h = 2.4, 1.9, 2.0
    P.box((0, 0, 0.05), (w + 0.1, d + 0.1, 0.10), "concrete_dirty")
    P.box((0, 0, 0.10 + h / 2), (w, d, h), "wood_worn")
    for x in (-w / 2, w / 2):
        for y in (-d / 2, d / 2):
            P.box((x, y, 0.10 + h / 2), (0.09, 0.09, h), "wood")
    P.box((0, 0, h + 0.20), (w + 0.36, d + 0.40, 0.05), "corrugated", rot=(-0.09, 0, 0))
    P.box((0, 0, h + 0.13), (w, d - 0.1, 0.10), "wood_worn")
    for s in (-1, 1):
        P.box((s * 0.42, -d / 2 - 0.02, 0.98), (0.80, 0.04, 1.72), "paint_green", bevel=0.006)
        P.box((s * 0.42, -d / 2 - 0.045, 0.98), (0.72, 0.02, 0.09), "wood", rot=(0, s * 0.95, 0))
        for z in (0.3, 1.65):
            P.box((s * 0.42, -d / 2 - 0.05, z), (0.76, 0.02, 0.09), "wood")
    P.box((0, -d / 2 - 0.055, 1.0), (0.22, 0.02, 0.04), "metal_galv")
    P.box((0.04, -d / 2 - 0.075, 0.94), (0.05, 0.03, 0.06), "gold", bevel=0.006)
    P.col_exact()


def raised_bed(P):
    """Vegetable bed 2.6 x 1.1 m: boards, soil, rows of greens and staked tomatoes."""
    for y in (-0.55, 0.55):
        P.box((0, y, 0.19), (2.6, 0.045, 0.38), "wood_worn", bevel=0.005)
    for x in (-1.28, 1.28):
        P.box((x, 0, 0.19), (0.045, 1.06, 0.38), "wood_worn", bevel=0.005)
    P.box((0, 0, 0.16), (2.52, 1.06, 0.32), "soil")
    rng = random.Random(12)
    greens = [((-1.05 + 0.35 * i, -0.28, 0.40), (0.15 * rng.uniform(0.8, 1.15),) * 2 + (0.12,)) for i in range(7)]
    for i in range(4):
        x = -0.9 + 0.6 * i
        P.cyl((x, 0.22, 0.83), 0.012, 1.06, "wood", segs=5)
        greens.append(((x, 0.22, 0.82), (0.20, 0.20, 0.46)))
        for k in range(3):
            a = rng.uniform(0, TAU)
            P.sphere((x + math.cos(a) * 0.21, 0.22 + math.sin(a) * 0.21, rng.uniform(0.5, 1.0)), 0.034, "paint_red", segs=6, rings=4)
    leaves(P, "garden", greens, 0.30, density=26.0, seed=5, core=0.45)
    P.col_exact()


def hoop(P):
    """Basketball hoop on a pole, rim 3.05 m, chain net, scuffed board."""
    P.cyl((0, 0.55, 1.7), 0.057, 3.4, "metal_galv", segs=10)
    P.tube([(0, 0.55, 3.2), (0, 0.05, 3.42)], 0.04, "metal_galv", segs=8)
    P.tube([(0, 0.55, 2.7), (0, 0.05, 3.05)], 0.03, "metal_galv", segs=8)
    P.box((0, 0.0, 3.36), (1.35, 0.04, 0.92), "paint_white", bevel=0.01)
    for a, b in (((0, 3.58), (0.62, 0.035)), ((0, 3.15), (0.62, 0.035)), ((-0.30, 3.365), (0.035, 0.46)), ((0.30, 3.365), (0.035, 0.46))):
        P.box((a[0], -0.022, a[1]), (b[0], 0.004, b[1]), "paint_red")
    ring = [(math.cos(TAU * i / 14) * 0.228, -0.30 + math.sin(TAU * i / 14) * 0.228, 3.05) for i in range(15)]
    P.tube(ring, 0.010, "paint_red", segs=5, closed_ends=False)
    P.box((0, -0.045, 3.05), (0.12, 0.09, 0.05), "paint_red")
    for i in range(10):
        a = TAU * i / 10
        P.tube([(math.cos(a) * 0.225, -0.30 + math.sin(a) * 0.225, 3.04), (math.cos(a + 0.3) * 0.15, -0.30 + math.sin(a + 0.3) * 0.15, 2.82),
                (math.cos(a) * 0.13, -0.30 + math.sin(a) * 0.13, 2.62)], 0.005, "metal_galv", segs=4)
    P.col_box((0, 0.55, 1.7), (0.12, 0.12, 3.4))
    P.col_box((0, 0.0, 3.36), (1.35, 0.08, 0.92))


def tire_pile(P):
    """Seven worn tyres, one leaning."""
    def tyre(c, rot=(0, 0, 0)):
        m = P.mark()
        P.lathe([(0.19, -0.075), (0.30, -0.09), (0.325, -0.055), (0.325, 0.055), (0.30, 0.09), (0.19, 0.075), (0.185, 0.0), (0.19, -0.075)],
                "rubber", segs=16, cap_top=False, cap_bottom=False)
        from mathutils import Euler, Vector
        e = Euler(rot).to_matrix()
        P.transform_since(m, lambda v: e @ v + Vector(c))
    rng = random.Random(3)
    for k in range(4):
        tyre((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 0.09 + 0.18 * k), (0, 0, rng.random()))
    for k in range(2):
        tyre((0.68, 0.10 + 0.02 * k, 0.09 + 0.18 * k))
    tyre((0.30, -0.47, 0.315), (math.radians(74), 0, 0.2))
    P.col_exact()


def wood_fence(P):
    """Privacy fence panel, 3 m, dog-eared boards, one loose."""
    rng = random.Random(9)
    for x in (-1.5, 1.5):
        P.box((x, 0.04, 0.95), (0.09, 0.09, 1.9), "wood_creosote")
    for z in (0.35, 1.45):
        P.box((0, 0.045, z), (3.0, 0.04, 0.09), "wood_worn")
    for i in range(20):
        P.box((-1.425 + 0.15 * i, 0, 0.92 + rng.uniform(-0.015, 0.015)), (0.138, 0.02, 1.76), "wood_worn",
              rot=(0, 0.05 if i == 13 else rng.uniform(-0.006, 0.006), 0))
    P.col_exact()


def ac_unit(P):
    """Roof or yard condenser 0.9 m with fan grille."""
    P.box((0, 0, 0.05), (1.05, 1.05, 0.10), "concrete_dirty")
    P.box((0, 0, 0.52), (0.90, 0.90, 0.80), "metal_galv", bevel=0.02)
    for k in range(9):
        for s in (-1, 1):
            P.box((0, s * 0.452, 0.20 + 0.075 * k), (0.78, 0.012, 0.022), "metal_dark")
            P.box((s * 0.452, 0, 0.20 + 0.075 * k), (0.012, 0.78, 0.022), "metal_dark")
    P.cyl((0, 0, 0.93), 0.36, 0.03, "metal_dark", segs=18)
    for k in range(4):
        P.box((0, 0, 0.958), (0.72, 0.014, 0.026), "metal_galv", rot=(0, 0, k * math.pi / 4))
    P.tube([(0.45, 0.3, 0.2), (0.62, 0.3, 0.2), (0.62, 0.3, 0.0)], 0.022, "plastic_black", segs=6)
    P.col_exact()


def pool(P):
    """Garden pool 7.4 x 3.8 m, raised 0.4 m: coping one can step onto, tile band, water, ladder."""
    w, d, h, c = 7.4, 3.8, 0.42, 0.42
    for s in (-1, 1):
        P.box((0, s * (d / 2 - c / 2), h / 2), (w, c, h), "concrete", bevel=0.02)
        P.box((s * (w / 2 - c / 2), 0, h / 2), (c, d - 2 * c, h), "concrete", bevel=0.02)
        P.box((0, s * (d / 2 - c + 0.004), h - 0.10), (w - 2 * c, 0.012, 0.12), "pool_tile")
        P.box((s * (w / 2 - c + 0.004), 0, h - 0.10), (0.012, d - 2 * c, 0.12), "pool_tile")
    P.box((0, 0, 0.14), (w - 2 * c, d - 2 * c, 0.28), "pool_water")
    for y in (-0.25, 0.25):
        P.tube([(w / 2 - 0.16, y, h), (w / 2 - 0.16, y, h + 0.62), (w / 2 - 0.36, y, h + 0.72), (w / 2 - 0.52, y, h + 0.5), (w / 2 - 0.52, y, 0.2)], 0.02, "chrome", segs=8)
    P.lathe([(0.28, 0.0), (0.33, 0.05), (0.28, 0.10), (0.19, 0.10), (0.15, 0.05), (0.19, 0.0)], "cloth_red", segs=16, center=(-1.4, 0.4, 0.26), cap_top=False, cap_bottom=False)
    for s in (-1, 1):
        P.col_box((0, s * (d / 2 - c / 2), h / 2), (w, c, h))
        P.col_box((s * (w / 2 - c / 2), 0, h / 2), (c, d - 2 * c, h))
    P.col_box((0, 0, 0.14), (w - 2 * c, d - 2 * c, 0.28))


def _sheet(P, origin, along, out, length, z0, z1, mat, pitch=0.278, depth=0.036):
    """Trapezoidal steel sheet seen from both sides; `origin` is its left end seen from outside, `out` its normal."""
    n = max(1, round(length / pitch))
    step = length / n
    pts = []
    for i in range(n):
        for f, d in ((0.0, 0.0), (0.26, 0.0), (0.50, -depth), (0.76, -depth)):
            pts.append(((i + f) * step, d))
    pts.append((length, 0.0))
    at = lambda u, d, z, k: (origin[0] + along[0] * u + out[0] * (d - k), origin[1] + along[1] * u + out[1] * (d - k), z)
    for (u0, d0), (u1, d1) in zip(pts, pts[1:]):
        P.quad(at(u0, d0, z0, 0), at(u1, d1, z0, 0), at(u1, d1, z1, 0), at(u0, d0, z1, 0), mat)
        P.quad(at(u1, d1, z0, 0.004), at(u0, d0, z0, 0.004), at(u0, d0, z1, 0.004), at(u1, d1, z1, 0.004), mat)


def _container(P, mat, number, open_leaf):
    """ISO 20 ft container 6.06 x 2.44 x 2.59 m, doors at +X. With `open_leaf` one door is folded back along the
    side and one can walk in: that is where things get hidden."""
    L, W, H, p = 6.06, 2.44, 2.59, 0.16
    x, y = L / 2, W / 2
    for sx in (-1, 1):
        for sy in (-1, 1):
            P.box((sx * (x - 0.06), sy * (y - 0.06), H / 2), (0.12, 0.12, H - 0.24), mat)
            for z in (0.06, H - 0.06):
                P.box((sx * (x - 0.09), sy * (y - 0.082), z), (0.18, 0.165, 0.12), "metal_dark", bevel=0.008)
        P.box((sx * (x - 0.05), 0, H - 0.07), (0.10, W - 0.33, 0.12), mat)
        P.box((sx * (x - 0.05), 0, 0.09), (0.10, W - 0.33, 0.14), mat)
    for sy in (-1, 1):
        P.box((0, sy * (y - 0.04), H - 0.05), (L - 0.36, 0.06, 0.07), mat)
        P.box((0, sy * (y - 0.04), 0.09), (L - 0.36, 0.06, 0.14), mat)
        _sheet(P, (sy * (x - 0.12), sy * (y - 0.03)), (-sy, 0), (0, sy), L - 0.24, 0.16, H - 0.085, mat)
    _sheet(P, (-x + 0.03, y - 0.12), (0, -1), (-1, 0), W - 0.24, 0.16, H - 0.13, mat)
    # roof with cross swages, plywood floor
    P.box((0, 0, H - 0.045), (L - 0.2, W - 0.14, 0.03), mat)
    for k in range(9):
        P.box((-2.4 + 0.6 * k, 0, H - 0.0175), (0.22, W - 0.42, 0.027), mat)
    P.box((0, 0, 0.13), (L - 0.12, W - 0.14, 0.06), "plywood")

    def leaf(hinge, angle, s):
        """One door leaf 1.12 x 2.29 m; built in the plane of the door frame and turned round its hinge."""
        m = P.mark()
        w, z0, z1 = 1.115, 0.17, H - 0.14
        P.box((0, s * w / 2, (z0 + z1) / 2), (0.05, w, z1 - z0), mat)
        for k in range(4):
            P.box((0.03, s * w / 2, z0 + 0.32 + k * 0.55), (0.022, w - 0.16, 0.30), mat, bevel=0.008)
        for u in (0.36, 0.86):
            P.cyl((0.062, s * u, (z0 + z1) / 2), 0.017, z1 - z0 + 0.10, "metal_galv", segs=8)
            for z in (z0 + 0.12, 1.05, 1.75, z1 - 0.12):
                P.box((0.056, s * u, z), (0.04, 0.09, 0.05), "metal_galv")
            P.box((0.085, s * (u - 0.17), 1.12), (0.018, 0.36, 0.035), "metal_galv")
        for z in (0.40, 1.0, 1.62, 2.2):
            P.box((0.005, 0.0, z), (0.075, 0.07, 0.12), "metal_dark")
        place = Matrix.Translation((*hinge, 0)) @ Matrix.Rotation(angle, 4, "Z")
        P.transform_since(m, lambda v: place @ v)

    leaf((x - 0.02, y - 0.10), 0.0, -1)
    P.box((x - 0.02, 0, H / 2 + 0.02), (0.03, 0.03, H - 0.32), "rubber")      # the seal closes the slit between the leaves
    if open_leaf:
        leaf((x + 0.01, -y - 0.12), math.pi / 2 + 0.02, 1)
    else:
        leaf((x - 0.02, -y + 0.10), 0.0, 1)
    paint = "1f3d63" if mat == "cont_blue" else "6b2719"
    P.label((x + 0.024, 0.51, 2.14), (0.42, 0.08), f"label:ContNo:{number}|f0ede2|{paint}|512x96", rot=(0, 0, math.pi / 2))
    for sy in (-1, 1):
        P.label((sy * 1.9, sy * (y - 0.024), 2.28), (1.3, 0.24), f"label:ContNo:{number}|f0ede2|{paint}|512x96", rot=(0, 0, 0 if sy < 0 else math.pi))
    P.col_box((0, 0, 0.08), (L, W, 0.16))
    P.col_box((0, 0, H - 0.04), (L, W, 0.08))
    P.col_box((-x + 0.09, 0, H / 2), (0.10, W - 0.24, H))
    for sy in (-1, 1):                                      # walls where the sheet is, posts where the posts are
        P.col_box((0, sy * (y - 0.0795), H / 2), (L - 0.24, 0.10, H))
        for sx in (-1, 1):
            P.col_box((sx * (x - 0.06), sy * (y - 0.06), H / 2), (0.12, 0.12, H))
    P.col_box((x - 0.0225, 0.5525, H / 2), (0.085, 1.135, H))
    if open_leaf:
        P.col_box((x - 0.548, -y - 0.131, H / 2), (1.115, 0.06, H - 0.31), rot=(0, 0, 0.02))
    else:
        P.col_box((x - 0.0225, -y / 2 + 0.05, H / 2), (0.085, y - 0.10, H))


def container(P):
    """Shipping container, blue, shut."""
    _container(P, "cont_blue", "HBLU 204731 4", False)


def container_open(P):
    """Shipping container, oxide red, one door open."""
    _container(P, "cont_red", "HBLU 118092 7", True)


YARD = {
    "SM_LA_Container": (container, "Environment/LA"),
    "SM_LA_ContainerOpen": (container_open, "Environment/LA"),
    "SM_LA_Clothesline": (clothesline, "Environment/LA"),
    "SM_LA_PicnicTable": (picnic_table, "Environment/LA"),
    "SM_LA_LawnChair": (lawn_chair, "Environment/LA"),
    "SM_LA_Grill": (grill, "Environment/LA"),
    "SM_LA_Shed": (shed, "Environment/LA"),
    "SM_LA_RaisedBed": (raised_bed, "Environment/LA"),
    "SM_LA_Hoop": (hoop, "Environment/LA"),
    "SM_LA_TirePile": (tire_pile, "Environment/LA"),
    "SM_LA_WoodFence": (wood_fence, "Environment/LA"),
    "SM_LA_ACUnit": (ac_unit, "Environment/LA"),
    "SM_LA_Pool": (pool, "Environment/LA"),
}
