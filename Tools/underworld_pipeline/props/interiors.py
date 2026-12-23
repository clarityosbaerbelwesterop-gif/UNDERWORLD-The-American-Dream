"""T-OW-19: shop fittings for the walkable LA shops (SM_LA_Int_*).

One asset per shop type, same pivot and axes as its building (buildings.liquor_store / shop_stucco), so the
game drops it into every placement of that building near the player. Goods are real boxes whose fronts land
on their own printed packaging (world UVs, tile 1.2 m, shelf pitch 0.4 m). All brands are invented.
The asset's origin is the shop floor: it stands FZ = 0.16 m above the building's origin.
Sockets: SOCKET_Clerk / Counter / Register / Snack / Safe / Find_*  (Scripts/world/interior_system.gd).
"""
import math
import random

import numpy as np

from . import kit

TILE, PITCH, ROWS = 1.2, 0.4, 3
FZ = 0.16                                      # shop floor (buildings.py)
INKS = [(0.72, 0.10, 0.08), (0.90, 0.66, 0.10), (0.10, 0.26, 0.55), (0.12, 0.42, 0.24), (0.88, 0.86, 0.80),
        (0.90, 0.40, 0.08), (0.36, 0.12, 0.40), (0.08, 0.46, 0.52), (0.16, 0.14, 0.14), (0.78, 0.30, 0.42)]
BRANDS = ["ORO", "KIKO", "SOL", "BRISA", "TACO TIME", "RIO", "LUNA", "MESA", "CRISP", "PALMA", "ZUMO", "DUKE", "NOVA", "CHIP"]


def goods_layout(seed=19):
    """rows -> [(x0, x1, height, ink, ink2, brand, style)] in metres; every row fills the 1.2 m tile exactly."""
    rng = random.Random(seed)
    rows = []
    for _ in range(ROWS):
        x, row = 0.0, []
        while x < TILE - 1e-6:
            w = rng.choice((0.09, 0.12, 0.15, 0.18, 0.21))
            h, inks, brand, style = rng.uniform(0.19, 0.31), rng.sample(range(len(INKS)), 2), rng.choice(BRANDS), rng.randrange(3)
            for _k in range(rng.choice((1, 2, 2, 3))):          # facings of the same product
                if x >= TILE - 1e-6:
                    break
                x1 = x + w if TILE - (x + w) > 0.08 else TILE
                row.append((x, x1, h, *inks, brand, style))
                x = x1
        rows.append(row)
    return rows


def _gen_goods(_s):
    from PIL import Image, ImageDraw, ImageFont
    s = 1024
    k = s / TILE
    im = Image.new("RGB", (s, s), (26, 24, 22))
    d = ImageDraw.Draw(im)
    rgb = lambda c, f=1.0: tuple(int(min(1.0, v * f) * 255) for v in c)
    try:
        font = lambda px: ImageFont.truetype(kit.FONT_DIRS[0] + "/DejaVuSans-Bold.ttf", max(8, int(px)))
        font(12)
    except OSError:
        font = lambda px: ImageFont.load_default()
    for r, row in enumerate(goods_layout()):
        base = s - r * PITCH * k                                # image rows run down, v runs up
        for (x0, x1, h, a, b, brand, style) in row:
            L, R, T, B = x0 * k + 1, x1 * k - 1, base - h * k, base
            d.rectangle((L, T, R, B), fill=rgb(INKS[a]))
            w, hh = R - L, B - T
            if style == 0:
                d.rectangle((L, T + hh * 0.30, R, T + hh * 0.62), fill=rgb(INKS[b]))
                d.ellipse((L + w * 0.3, T + hh * 0.68, R - w * 0.3, T + hh * 0.68 + w * 0.4), fill=rgb(INKS[b], 1.15))
            elif style == 1:
                d.polygon(((L, B), (L, T + hh * 0.75), (R, T + hh * 0.45), (R, B)), fill=rgb(INKS[b]))
                d.rectangle((L, T, R, T + hh * 0.08), fill=rgb(INKS[b], 0.8))
            else:
                d.ellipse((L + w * 0.12, T + hh * 0.42, R - w * 0.12, T + hh * 0.42 + w * 0.76), fill=rgb(INKS[b]))
                d.rectangle((L, B - hh * 0.10, R, B), fill=rgb(INKS[b], 0.85))
            f = font(min(w * 1.45 / max(3, len(brand)), hh * 0.2))
            tw = d.textlength(brand, font=f)
            light = sum(INKS[b if style == 0 else a]) < 1.5
            d.text(((L + R - tw) / 2, T + hh * (0.38 if style == 0 else 0.14)), brand, font=f, fill=(245, 240, 225) if light else (30, 26, 24))
            for q in range(2):
                y = B - hh * (0.16 + 0.05 * q)
                d.line((L + w * 0.2, y, R - w * 0.2, y), fill=(220, 215, 200), width=1)
            d.line((L, T, L, B), fill=rgb(INKS[a], 0.45), width=2)
    # bottom-up like every generated map; finish() lowers the asset by FZ, so the print moves with it
    a = np.roll(np.asarray(im, np.float32)[::-1], -int(round(FZ * k)), axis=0) / 255.0
    return a, np.full((s, s), 0.42, np.float32), np.tile(np.array([0.5, 0.5, 1.0], np.float32), (s, s, 1))


def _gen_lino(s):
    """Checkerboard vinyl floor, 30 cm tiles, with scuffs."""
    rng = np.random.default_rng(5)
    n = s // 4
    y, x = np.mgrid[0:s, 0:s]
    c = ((x // n + y // n) % 2).astype(np.float32)
    grime = np.zeros((s, s), np.float32)
    for cells in (8, 32, 128):
        g = rng.random((cells, cells)).astype(np.float32)
        grime += np.kron(g, np.ones((s // cells, s // cells), np.float32)) / 3
    for _ in range(3):                                          # soften, seamless
        for ax in (0, 1):
            grime = (np.roll(grime, 5, ax) + np.roll(grime, -5, ax) + 2 * grime) / 4
    seam = ((x % n < 2) | (y % n < 2)).astype(np.float32)
    base = np.array([0.62, 0.58, 0.50], np.float32) * c[..., None] + np.array([0.22, 0.24, 0.24], np.float32) * (1 - c[..., None])
    d = base * (0.80 + 0.35 * grime)[..., None] * (1 - 0.45 * seam)[..., None]
    return d, 0.30 + 0.35 * grime, np.tile(np.array([0.5, 0.5, 1.0], np.float32), (s, s, 1))


kit.GENERATED.setdefault("goods", _gen_goods)
kit.GENERATED.setdefault("lino", _gen_lino)
kit.MATERIALS.setdefault("goods", ("gen:goods", (1.0, 1.0, 1.0), TILE, 0.0, 0.0, 0.0))
kit.MATERIALS.setdefault("lino", ("gen:lino", (1.0, 1.0, 1.0), 1.2, 0.0, 0.0, 0.0))
STEEL = "label:Patch:|b4b7b8|b4b7b8|32x32"        # light shelving, from the label atlas


def patch(rgb):
    """Flat coloured patch in the label atlas: any colour without another material."""
    h = "%02x%02x%02x" % tuple(int(c * 255) for c in rgb)
    return f"label:Patch:|{h}|{h}|32x32"


def _pack(P, x, y, z, sx, sy, h, normal):
    """One product: front, both sides and lid (its back and bottom are never seen)."""
    x0, x1, y0, y1, t = x - sx / 2, x + sx / 2, y - sy / 2, y + sy / 2, z + h
    faces = {"-y": ((x0, y0), (x1, y0)), "+x": ((x1, y0), (x1, y1)), "+y": ((x1, y1), (x0, y1)), "-x": ((x0, y1), (x0, y0))}
    hidden = {"-y": "+y", "+y": "-y", "+x": "-x", "-x": "+x"}[normal]
    for side, (a, b) in faces.items():
        if side != hidden:
            P.quad((*a, z), (*b, z), (*b, t), (*a, t), "goods")
    P.quad((x0, y0, t), (x1, y0, t), (x1, y1, t), (x0, y1, t), "goods")


def goods_run(P, normal, face, a0, a1, z_rows, depth, rng):
    """Products on shelves. normal: '+x' '-x' '+y' '-y' = the side they face; face = coordinate of the shelf
    edge; a0..a1 along the shelf; z_rows = shelf heights, multiples of PITCH (the packaging is world-mapped)."""
    ax, sg = normal[1], 1 if normal[0] == "+" else -1
    us = 1 if normal in ("+x", "-y") else -1                    # kit._world_uv: u direction of that side
    lay = goods_layout()
    lo, hi = sorted((us * a0, us * a1))
    for z in z_rows:
        row = lay[int(round(z / PITCH)) % ROWS]
        for m in range(math.floor(lo / TILE), math.ceil(hi / TILE) + 1):
            for (x0, x1, h, *_r) in row:
                u0, u1 = m * TILE + x0, m * TILE + x1
                if u0 < lo - 1e-6 or u1 > hi + 1e-6 or rng.random() < 0.05:
                    continue
                c, back = us * (u0 + u1) / 2, rng.choice((0.0, 0.01, 0.02, 0.05))
                dep = depth - back - 0.02
                mid = face - sg * (0.02 + back + dep / 2)
                pos, size = ((mid, c), (dep, u1 - u0 - 0.006)) if ax == "x" else ((c, mid), (u1 - u0 - 0.006, dep))
                _pack(P, *pos, z + 0.012, *size, h, normal)


def bottle(P, x, y, z, rng, mat="glass_bottle"):
    h, rad = rng.uniform(0.26, 0.33), rng.uniform(0.034, 0.044)
    P.lathe([(rad, 0.0), (rad, h * 0.58), (rad * 0.36, h * 0.76), (rad * 0.36, h)], mat, segs=6, center=(x, y, z), cap_bottom=False)
    P.label((x + rad * 1.02, y, z + h * 0.30), (rad * 1.5, h * 0.26), patch(INKS[rng.randrange(len(INKS))]), rot=(0, 0, math.pi / 2))


def gondola(P, x, y0, y1, rng, end_sign=None):
    """Double-sided aisle shelf along Y, 0.84 m deep, 1.62 m high."""
    L, c = y1 - y0, (y0 + y1) / 2
    P.box((x, c, FZ + 0.10), (0.84, L, 0.20), STEEL)
    P.box((x, c, 0.92), (0.04, L, 1.42), STEEL)
    for z in (PITCH, 2 * PITCH, 3 * PITCH):
        P.box((x, c, z), (0.80, L, 0.022), STEEL)
        for s in (-1, 1):
            P.box((x + s * 0.405, c, z), (0.012, L - 0.02, 0.05), patch((0.92, 0.88, 0.70)))    # price rail
    for y in (y0, y1):
        P.box((x, y, 0.92), (0.80, 0.03, 1.44), STEEL)
    for n, f in (("+x", x + 0.40), ("-x", x - 0.40)):
        goods_run(P, n, f, y0 + 0.02, y1 - 0.02, (PITCH, 2 * PITCH, 3 * PITCH), 0.34, rng)
    if end_sign:
        P.label((x, y0 - 0.02, 1.38), (0.7, 0.26), end_sign)
    P.col_box((x, c, 0.90), (0.84, L, 1.48))


def cooler(P, x0, x1, y, rng, doors):
    """Reach-in drinks coolers along the back wall, front at y (faces -Y)."""
    w, n, top = (x1 - x0) / doors, doors, 2.35
    cx = (x0 + x1) / 2
    P.box((cx, y + 0.36, FZ + 0.12), (x1 - x0, 0.70, 0.24), "shop_metal")
    P.box((cx, y + 0.36, top + 0.16), (x1 - x0, 0.72, 0.32), "shop_metal")
    P.box((cx, y + 0.68, 1.35), (x1 - x0, 0.05, 2.1), patch((0.82, 0.86, 0.88)))
    P.box((cx, y + 0.10, top - 0.01), (x1 - x0 - 0.1, 0.06, 0.03), "light_panel")
    P.label((cx, y - 0.005, top + 0.17), (min(4.2, x1 - x0 - 0.4), 0.24), "label:Cold:ICE COLD DRINKS|f2fbff|0c4a78|512x32")
    for k in range(n + 1):
        P.box((x0 + k * w, y + 0.03, 1.36), (0.055, 0.06, 2.0), "shop_metal")
        P.box((x0 + min(max(k * w, 0.03), x1 - x0 - 0.03), y + 0.36, 1.36), (0.03, 0.60, 2.0), patch((0.82, 0.86, 0.88)))
        if k < n:
            P.box((x0 + k * w + 0.10, y - 0.02, 1.2), (0.025, 0.03, 0.45), "shop_metal")         # door pull
    rows = [PITCH * i for i in (1, 2, 3, 4)]
    for z in rows:
        P.box((cx, y + 0.37, z), (x1 - x0 - 0.06, 0.56, 0.015), "shop_metal")
    for k in range(n):
        goods_run(P, "-y", y + 0.10, x0 + k * w + 0.03, x0 + (k + 1) * w - 0.03, rows, 0.30, rng)
    P.col_box((cx, y + 0.36, 1.33), (x1 - x0, 0.72, 2.34))


def register(P, x, y, z, yaw):
    """Till + card reader; front (keys) faces the clerk."""
    c, s = math.cos(yaw), math.sin(yaw)
    at = lambda dx, dy, dz: (x + c * dx - s * dy, y + s * dx + c * dy, z + dz)
    P.box(at(0, 0, 0.055), (0.42, 0.40, 0.11), "shop_metal", bevel=0.008, rot=(0, 0, yaw))
    P.box(at(0, 0.05, 0.16), (0.36, 0.26, 0.10), "shop_metal", bevel=0.01, rot=(math.radians(-14), 0, yaw))
    for i in range(4):
        for j in range(3):
            P.box(at(-0.12 + 0.055 * i, 0.0 + 0.055 * j, 0.215 + 0.013 * (2 - j) * -1 + 0.012), (0.04, 0.04, 0.012), patch((0.86, 0.84, 0.78) if i < 3 else (0.66, 0.12, 0.08)), rot=(0, 0, yaw))
    P.box(at(0, 0.17, 0.33), (0.30, 0.05, 0.16), "shop_metal", rot=(0, 0, yaw))
    P.label(at(0, 0.198, 0.34), (0.26, 0.10), "label:Till:$ 0.00|7dffb0|04140c|128x48", rot=(0, 0, yaw + math.pi))
    P.box(at(0.36, 0.08, 0.05), (0.09, 0.16, 0.04), patch((0.12, 0.12, 0.13)), rot=(math.radians(15), 0, yaw))


def safe(P, x, y, yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    at = lambda dx, dy, dz: (x + c * dx - s * dy, y + s * dx + c * dy, FZ + dz)
    P.box(at(0, 0, 0.42), (0.62, 0.56, 0.80), "shop_metal", bevel=0.015, rot=(0, 0, yaw))
    P.box(at(0, -0.285, 0.42), (0.52, 0.02, 0.68), patch((0.20, 0.24, 0.22)), rot=(0, 0, yaw))
    P.cyl(at(-0.10, -0.31, 0.50), 0.055, 0.04, patch((0.75, 0.74, 0.70)), segs=16, rot=(math.pi / 2, 0, yaw))
    P.box(at(0.12, -0.32, 0.46), (0.16, 0.03, 0.03), patch((0.75, 0.74, 0.70)), rot=(0, 0, yaw))
    P.col_box(at(0, 0, 0.42), (0.62, 0.58, 0.84), rot=(0, 0, yaw))


def skins(P, xi, yi, z1, windows):
    """Finishes 1 cm in front of the bare shell: vinyl floor, painted walls (cut at the windows/door), lights."""
    P.quad((-xi, -yi - 0.2, FZ + 0.008), (xi, -yi - 0.2, FZ + 0.008), (xi, yi, FZ + 0.008), (-xi, yi, FZ + 0.008), "lino")
    g = 0.012
    walls = {"front": (lambda u, z: (u, -yi + g, z), xi, True), "back": (lambda u, z: (u, yi - g, z), xi, False),
             "left": (lambda u, z: (-xi + g, u, z), yi, False), "right": (lambda u, z: (xi - g, u, z), yi, True)}
    for side, (at, half, flip) in walls.items():
        ops = windows.get(side, [])
        us = sorted({-half, half, *[c for o in ops for c in o[:2]]})
        zs = sorted({FZ, 1.0, z1, *[c for o in ops for c in o[2:]]})
        for a, b in zip(us, us[1:]):
            for c, e in zip(zs, zs[1:]):
                if any(o[0] < (a + b) / 2 < o[1] and o[2] < (c + e) / 2 < o[3] for o in ops):
                    continue
                q = (at(a, c), at(b, c), at(b, e), at(a, e))
                P.quad(*(q[::-1] if flip else q), "shop_paint")
    P.quad((-xi, yi, z1 - 0.01), (xi, yi, z1 - 0.01), (xi, -yi, z1 - 0.01), (-xi, -yi, z1 - 0.01), "shop_paint")   # ceiling
    for x in (-xi + 0.0, xi):                                    # skirting
        P.box((x * (1 - 0.012 / xi), 0, FZ + 0.06), (0.03, 2 * yi, 0.12), "shop_metal")


def strip_light(P, x, y, z1, length=1.5, along="x"):
    size = (length, 0.22, 0.07) if along == "x" else (0.22, length, 0.07)
    P.box((x, y, z1 - 0.035), size, "shop_metal")
    P.box((x, y, z1 - 0.078), (size[0] - 0.06, size[1] - 0.06, 0.02), "light_panel")


def int_liquor_store(P):
    """VEGA LIQUOR & DELI: counter with the back bar left of the door, two aisles, coolers along the back,
    an office corner with the safe."""
    rng = random.Random(101)
    xi, yi, z1 = 5.78, 4.78, 3.4
    skins(P, xi, yi, z1, {"front": [(-5.2, -1.4, 0.6, 3.0), (-0.9, 0.9, FZ, 2.6), (1.4, 5.2, 0.6, 3.0)], "right": [(-4.0, -1.0, 0.6, 2.6)]})
    for x in (-3.6, 0.0, 3.6):
        for y in (-2.6, 1.2):
            strip_light(P, x, y, z1)
    # counter: sales side faces +X, clerk between it and the back bar
    cx, y0, y1 = -3.45, -3.7, -0.2
    P.box((cx, (y0 + y1) / 2, FZ + 0.48), (0.62, y1 - y0, 0.96), "shop_veneer")
    P.box((cx, (y0 + y1) / 2, FZ + 0.985), (0.74, y1 - y0 + 0.1, 0.05), "shop_metal", bevel=0.01)
    P.col_box((cx, (y0 + y1) / 2, FZ + 0.51), (0.74, y1 - y0 + 0.1, 1.02))
    for z in (0.4, 0.8):                                         # impulse goods below the counter top
        P.box((cx + 0.42, -1.2, z), (0.22, 1.3, 0.02), "shop_metal")
    P.box((cx + 0.33, -1.2, 0.62), (0.03, 1.3, 0.85), "shop_metal")
    goods_run(P, "+x", cx + 0.53, -1.84, -0.56, (0.4, 0.8), 0.18, rng)
    P.col_box((cx + 0.42, -1.2, 0.62), (0.24, 1.3, 0.9))
    register(P, cx, -2.45, FZ + 1.01, -math.pi / 2 + math.pi)
    P.box((cx + 0.1, -3.25, FZ + 1.09), (0.30, 0.42, 0.16), patch((0.90, 0.62, 0.10)))     # lottery stand
    P.label((cx + 0.255, -3.25, FZ + 1.09), (0.38, 0.13), "label:Lotto:LUCKY 7|7a1010|ffd84a|128x48", rot=(0, 0, math.pi / 2))
    # back bar on the left wall
    for z in (1.15, 1.62):
        P.box((-xi + 0.16, -2.0, z), (0.30, 3.6, 0.03), "shop_veneer")
        y = -3.7
        while y < -0.25:
            bottle(P, -xi + 0.17, y, z + 0.015, rng)
            y += rng.choice((0.13, 0.14, 0.19))
    P.box((-xi + 0.02, -2.0, 1.62), (0.02, 3.7, 1.5), patch((0.16, 0.10, 0.08)))
    P.box((-xi + 0.26, -2.0, FZ + 0.42), (0.48, 3.6, 0.84), "shop_veneer")
    P.box((-xi + 0.30, -2.0, 2.36), (0.10, 3.6, 0.05), "light_panel")
    P.col_box((-xi + 0.26, -2.0, 1.1), (0.50, 3.6, 1.9))
    P.label((-xi + 0.05, -2.0, 2.66), (2.6, 0.34), "label:Bar:FINE SPIRITS|ffe2a0|3a0d0d|512x64", rot=(0, 0, math.pi / 2))
    # aisles and coolers
    gondola(P, 1.55, -1.7, 2.1, rng, "label:A1:SNACKS|ffffff|b3261e|128x48")
    gondola(P, 3.75, -1.7, 2.1, rng, "label:A2:GROCERY|ffffff|1e6b3a|128x48")
    cooler(P, -1.7, 5.5, 4.02, rng, 8)
    # office corner: partition with an open doorway, safe, desk
    P.box((-1.85, 3.62, 1.78), (0.10, 2.32, 3.24), "shop_paint")
    P.box((-3.25, 2.42, 1.78), (1.00, 0.10, 3.24), "shop_paint")
    P.box((-2.05, 2.42, 1.78), (0.40, 0.10, 3.24), "shop_paint")
    P.box((-5.55, 2.42, 1.78), (0.46, 0.10, 3.24), "shop_paint")
    P.box((-4.55, 2.42, 1.78), (1.60, 0.10, 3.24), "shop_paint")
    P.box((-2.5, 2.42, 2.95), (0.52, 0.10, 0.90), "shop_paint")
    for c, s in (((-1.85, 3.62, 1.78), (0.10, 2.32, 3.24)), ((-4.77, 2.42, 1.78), (2.04, 0.10, 3.24)), ((-2.05, 2.42, 1.78), (0.40, 0.10, 3.24))):
        P.col_box(c, s)
    P.label((-4.6, 2.362, 1.75), (0.9, 0.24), "label:Staff:STAFF ONLY|ffffff|9c1c14|256x64")
    safe(P, -5.38, 4.35, 0.0)
    P.box((-3.3, 4.42, FZ + 0.74), (1.5, 0.62, 0.04), "shop_veneer")
    for dx in (-0.7, 0.7):
        P.box((-3.3 + dx, 4.42, FZ + 0.36), (0.05, 0.56, 0.72), "shop_metal")
    P.box((-3.0, 4.55, FZ + 0.80), (0.40, 0.28, 0.08), patch((0.70, 0.60, 0.42)))
    P.box((-3.7, 4.40, FZ + 0.775), (0.30, 0.22, 0.03), patch((0.90, 0.88, 0.80)))
    P.col_box((-3.3, 4.42, FZ + 0.38), (1.5, 0.62, 0.76))
    # posters, mat
    P.label((xi - 0.03, 1.3, 1.95), (1.1, 1.4), "label:P1:ORO\\nCERVEZA|2a1405|e8b13a|256x256", rot=(0, 0, -math.pi / 2))
    P.label((xi - 0.03, 2.9, 1.95), (1.1, 1.4), "label:P2:BRISA\\nCOLA|fff4e0|b01c1c|256x256", rot=(0, 0, -math.pi / 2))
    P.box((0.0, -3.9, FZ + 0.014), (1.6, 1.0, 0.012), patch((0.10, 0.10, 0.11)))
    P.socket("SOCKET_Clerk", (-4.45, -2.35, FZ))
    P.socket("SOCKET_Counter", (-2.55, -2.45, FZ))
    P.socket("SOCKET_Register", (cx, -2.45, FZ + 1.15))
    P.socket("SOCKET_Snack", (1.55, -2.0, 1.1))
    P.socket("SOCKET_Safe", (-5.38, 4.0, FZ + 0.5))
    P.socket("SOCKET_Find_A", (-3.0, 4.50, FZ + 0.86))
    P.socket("SOCKET_Find_B", (5.35, 3.35, FZ + 0.05))
    P.socket("SOCKET_Find_C", (-4.4, -3.95, FZ + 0.05))


def int_cleaners(P):
    """MARISOL CLEANERS & TAILOR: counter across the shop, garment rails behind it, washers, sewing corner, safe."""
    rng = random.Random(202)
    xi, yi, z1 = 4.76, 3.76, 3.3
    skins(P, xi, yi, z1, {"front": [(-4.55, -1.15, 0.55, 3.0), (-0.75, 0.75, FZ, 2.65), (1.15, 4.55, 0.55, 3.0)]})
    for x in (-2.6, 2.4):
        for y in (-2.0, 1.4):
            strip_light(P, x, y, z1)
    # counter, open at the right end (1.5 m) so one can walk through to the back
    P.box((-0.75, -0.55, FZ + 0.48), (8.0 - 0.02, 0.62, 0.96), "shop_veneer")
    P.box((-0.75, -0.55, FZ + 0.985), (8.0, 0.74, 0.05), "shop_metal", bevel=0.01)
    P.col_box((-0.75, -0.55, FZ + 0.51), (8.0, 0.74, 1.02))
    P.label((-0.75, -0.868, FZ + 0.55), (3.4, 0.34), "label:Counter:SAME DAY SERVICE|fff4d6|1f4e5a|512x64")
    register(P, 0.6, -0.55, FZ + 1.01, 0.0)
    P.box((-2.6, -0.5, FZ + 1.07), (0.55, 0.42, 0.12), patch((0.86, 0.88, 0.92)))         # folded shirts
    P.box((-2.6, -0.5, FZ + 1.16), (0.50, 0.40, 0.06), patch((0.45, 0.58, 0.74)))
    # washers along the left wall, customer side
    for k in range(3):
        y = -3.3 + k * 0.80
        P.box((-xi + 0.36, y, FZ + 0.52), (0.68, 0.74, 1.04), patch((0.86, 0.87, 0.86)), bevel=0.012)
        P.cyl((-xi + 0.71, y, FZ + 0.52), 0.24, 0.05, "chrome", segs=20, rot=(0, math.pi / 2, 0))
        P.cyl((-xi + 0.735, y, FZ + 0.52), 0.185, 0.03, patch((0.10, 0.14, 0.18)), segs=20, rot=(0, math.pi / 2, 0))
        P.box((-xi + 0.70, y, FZ + 0.96), (0.03, 0.66, 0.12), patch((0.14, 0.15, 0.17)))
        for j in range(3):
            P.cyl((-xi + 0.725, y - 0.2 + 0.13 * j, FZ + 0.96), 0.028, 0.03, "chrome", segs=10, rot=(0, math.pi / 2, 0))
    P.col_box((-xi + 0.36, -2.5, FZ + 0.52), (0.70, 2.36, 1.04))
    P.label((-xi + 0.03, -2.5, 2.0), (2.0, 0.6), "label:Wash:WASH  $4   DRY  $2|ffffff|1f4e5a|512x128", rot=(0, 0, math.pi / 2))
    # bench at the right window
    P.box((xi - 0.32, -2.85, FZ + 0.44), (0.46, 1.5, 0.06), "shop_veneer", bevel=0.01)
    for y in (-3.45, -2.25):
        P.box((xi - 0.32, y, FZ + 0.21), (0.40, 0.06, 0.42), "shop_metal")
    P.col_box((xi - 0.32, -2.85, FZ + 0.24), (0.46, 1.5, 0.48))
    # garment rails behind the counter
    cloth = [(0.12, 0.13, 0.16), (0.30, 0.10, 0.10), (0.74, 0.72, 0.66), (0.16, 0.22, 0.36), (0.44, 0.36, 0.26), (0.08, 0.26, 0.22), (0.56, 0.50, 0.58), (0.70, 0.52, 0.20)]
    for y in (1.05, 2.25):
        x0, x1 = -4.3, 1.4
        P.cyl(((x0 + x1) / 2, y, 2.0), 0.02, x1 - x0, "chrome", segs=8, rot=(0, math.pi / 2, 0))
        for x in (x0, (x0 + x1) / 2, x1):
            P.box((x, y, 1.08), (0.04, 0.04, 1.84), "chrome")
            P.box((x, y, FZ + 0.03), (0.06, 0.55, 0.05), "shop_metal")
        x = x0 + 0.12
        while x < x1 - 0.08:
            if abs(x - (x0 + x1) / 2) > 0.06:
                ln, wd = rng.uniform(0.75, 1.25), rng.uniform(0.42, 0.52)
                m = patch(cloth[rng.randrange(len(cloth))])
                P.box((x, y, 1.86 - ln / 2), (0.05, wd, ln), m, rot=(0, 0, rng.uniform(-0.12, 0.12)))
                P.box((x, y, 1.90), (0.035, wd * 0.5, 0.08), m)
                P.box((x, y, 1.96), (0.006, 0.012, 0.08), "chrome")
            x += rng.choice((0.085, 0.10, 0.13))
        P.col_box(((x0 + x1) / 2, y, 1.1), (x1 - x0, 0.55, 1.85))
    # tailor's corner (right rear): table, machine, mannequin; safe in the back right
    P.box((4.2, 1.4, FZ + 0.75), (1.0, 1.4, 0.05), "shop_veneer")
    for dx in (-0.42, 0.42):
        for dy in (-0.62, 0.62):
            P.box((4.2 + dx, 1.4 + dy, FZ + 0.37), (0.06, 0.06, 0.74), "shop_metal")
    P.box((4.3, 1.4, FZ + 0.81), (0.20, 0.50, 0.07), patch((0.12, 0.12, 0.13)), bevel=0.01)
    P.box((4.3, 1.60, FZ + 0.95), (0.12, 0.12, 0.26), patch((0.12, 0.12, 0.13)), bevel=0.01)
    P.box((4.3, 1.42, FZ + 1.05), (0.11, 0.46, 0.10), patch((0.12, 0.12, 0.13)), bevel=0.01)
    P.cyl((4.3, 1.72, FZ + 1.02), 0.07, 0.03, "chrome", segs=14, rot=(math.pi / 2, 0, 0))
    P.box((3.95, 1.05, FZ + 0.80), (0.40, 0.50, 0.05), patch((0.30, 0.10, 0.10)))
    P.col_box((4.2, 1.4, FZ + 0.42), (1.0, 1.4, 0.84))
    P.lathe([(0.11, 0.0), (0.15, 0.12), (0.12, 0.26), (0.18, 0.44), (0.17, 0.54), (0.06, 0.60), (0.05, 0.66)], patch((0.72, 0.62, 0.48)), segs=14, center=(4.35, 2.95, FZ + 0.82))
    P.cyl((4.35, 2.95, FZ + 0.42), 0.02, 0.84, "chrome", segs=8)
    P.cyl((4.35, 2.95, FZ + 0.02), 0.17, 0.04, "shop_metal", segs=16)
    P.col_box((4.35, 2.95, FZ + 0.74), (0.34, 0.34, 1.48))
    safe(P, 2.6, 3.38, 0.0)
    P.label((-1.2, yi - 0.03, 2.45), (3.0, 0.5), "label:Tail:ALTERATIONS WHILE YOU WAIT|3a2410|f0dfb8|512x64")
    P.label((xi - 0.03, 0.6, 2.2), (0.9, 1.2), "label:P3:SUITS\\nFROM\\n$90|fff4d6|6a2c1c|256x256", rot=(0, 0, -math.pi / 2))
    P.box((0.0, -3.1, FZ + 0.014), (1.4, 0.9, 0.012), patch((0.10, 0.10, 0.11)))
    P.socket("SOCKET_Clerk", (0.6, 0.30, FZ))
    P.socket("SOCKET_Counter", (0.6, -1.35, FZ))
    P.socket("SOCKET_Register", (0.6, -0.55, FZ + 1.15))
    P.socket("SOCKET_Safe", (2.6, 3.0, FZ + 0.5))
    P.socket("SOCKET_Find_A", (3.95, 1.05, FZ + 0.86))
    P.socket("SOCKET_Find_B", (-4.35, 3.35, FZ + 0.05))
    P.socket("SOCKET_Find_C", (4.35, -3.45, FZ + 0.05))


def _finished(fn):
    """n-gon caps would cost the whole mesh its tangents (glTF export), so they go in as triangles."""
    def build(P):
        fn(P)
        import bmesh
        caps = [f for f in P.bm.faces if len(f.verts) > 4]
        if caps:
            bmesh.ops.triangulate(P.bm, faces=caps)
    return build


INTERIORS = {
    "SM_LA_Int_LiquorStore": (_finished(int_liquor_store), "Environment/LA"),
    "SM_LA_Int_Cleaners": (_finished(int_cleaners), "Environment/LA"),
}
