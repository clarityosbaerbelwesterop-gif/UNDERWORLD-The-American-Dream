"""T-LOOK-09: own surface maps for the kit (metal, paint, wood, concrete, rubber, leather, shop fittings).

They replace scans that shipped nearly black: kit._pbr_material multiplies a scan that Blender loaded scene-linear
with an sRGB tint and stores the result as sRGB, so metal_plate (mean 0.08 linear) ended at 0-5 of 255 on 29 assets,
planks at 4, and every painted surface wore the scan's diamond plate as its normal map.
A generator is fn(size) -> (diffuse multiplier, roughness, normal[, metallic]); the tint in kit.MATERIALS is the
sRGB colour one sees. All maps tile. Test: tests/test_own_surfaces.py.
"""
import math

import numpy as np


def noise(s, cells, seed):
    """Seamless isotropic noise with features of about size / cells, mean 0.5, 0..1 = +-3 sigma."""
    f = np.fft.fftfreq(s) * s
    k2 = f[None, :] ** 2 + f[:, None] ** 2
    w = np.fft.fft2(np.random.default_rng(seed).standard_normal((s, s))) * np.exp(-k2 / (0.55 * cells) ** 2)
    g = np.fft.ifft2(w).real
    return np.clip(0.5 + (g - g.mean()) / (6 * max(float(g.std()), 1e-9)), 0, 1).astype(np.float32)


def relief(h, strength):
    gx, gy = np.roll(h, -1, 1) - np.roll(h, 1, 1), np.roll(h, -1, 0) - np.roll(h, 1, 0)
    n = np.stack([-gx * strength, -gy * strength, np.ones_like(h)], axis=2)
    return (n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5).astype(np.float32)


def grey(v):
    return np.repeat(v[..., None], 3, axis=2)


def streaks(s, seed):
    """Vertical run marks: strong across, soft along."""
    g = np.random.default_rng(seed).random((8, s // 4)).astype(np.float32)
    g = np.kron(g, np.ones((s // 8, 4), np.float32))
    for _ in range(4):
        g = (np.roll(g, s // 20, 0) + np.roll(g, -s // 20, 0) + g) / 3
        g = (np.roll(g, 1, 1) + np.roll(g, -1, 1) + g) / 3
    return (g - g.min()) / max(float(g.max() - g.min()), 1e-6)


def cells(s, n, seed):
    """Seamless Voronoi: id per pixel, 0..1 value per cell."""
    rng = np.random.default_rng(seed)
    pts, val = rng.random((n, 2)) * s, rng.random(n).astype(np.float32)
    y, x = np.mgrid[0:s, 0:s].astype(np.float32)
    best, out = np.full((s, s), 1e9, np.float32), np.zeros((s, s), np.float32)
    for (px, py), v in zip(pts, val):
        dx, dy = np.abs(x - px), np.abs(y - py)
        d = np.minimum(dx, s - dx) ** 2 + np.minimum(dy, s - dy) ** 2
        m = d < best
        best[m], out[m] = d[m], v
    return out


def steel(s):
    """Dark mill-finish or painted structural steel: run marks, hand polish, a few rust specks."""
    run, marks, fine = streaks(s, 41), noise(s, 16, 42), noise(s, 128, 43)
    rust = np.clip((noise(s, 32, 44) - 0.80) * 6, 0, 1) * np.clip(marks * 1.6 - 0.5, 0, 1)
    d = grey(0.90 + 0.10 * run + 0.10 * marks + 0.05 * (fine - 0.5))
    d = d * (1 - 0.7 * rust[..., None]) + np.array([1.7, 1.05, 0.70], np.float32) * (0.7 * rust[..., None])
    return d, 0.40 + 0.16 * run + 0.10 * fine + 0.25 * rust, relief(fine, 0.35), 0.45 * (1 - rust)


def galvanised(s):
    """Hot-dip zinc: angular spangles, white run marks."""
    sp, run = cells(s, 240, 51), streaks(s, 52)
    return grey(0.86 + 0.18 * sp + 0.10 * run), 0.36 + 0.18 * sp + 0.10 * run, relief(noise(s, 64, 53), 0.25), 0.55 + 0.15 * sp


def painted(s):
    """Enamel on sheet metal: orange peel, sun-faded patches, chips down to the primer."""
    peel, fade, run = noise(s, 128, 61), noise(s, 8, 62), streaks(s, 63)
    chip = np.clip((noise(s, 64, 64) - 0.86) * 12, 0, 1) * np.clip(noise(s, 8, 65) * 2.4 - 1.2, 0, 1)
    d = grey(0.92 + 0.10 * fade + 0.05 * run)
    d = d * (1 - chip[..., None]) + 0.45 * chip[..., None]
    return d, 0.34 + 0.12 * fade + 0.08 * run + 0.25 * chip, relief(peel - 1.5 * chip, 0.30), np.full((s, s), 0.05, np.float32)


def corrugated(s):
    """Profiled steel sheet: 24 ribs per tile, sheet laps, run marks and rust creeping up from the bottom edge."""
    x = np.arange(s, dtype=np.float32) / s
    rib = np.cos(2 * math.pi * 24 * x)[None, :] * np.ones((s, 1), np.float32)
    run, fade = streaks(s, 121), noise(s, 8, 122)
    lap = np.zeros((s, 1), np.float32)
    lap[s // 2 : s // 2 + max(2, s // 170)] = 1.0
    rust = np.clip((noise(s, 32, 123) - 0.62) * 5, 0, 1) * np.clip(run * 1.8 - 0.7, 0, 1)
    d = grey((0.90 + 0.08 * rib + 0.10 * fade + 0.10 * (run - 0.5)) * (1 - 0.45 * lap))
    d = d * (1 - 0.6 * rust[..., None]) + np.array([0.95, 0.60, 0.42], np.float32) * (0.6 * rust[..., None])
    return d, 0.42 + 0.14 * run + 0.25 * rust, relief(rib * (s / 24) * 0.16 + 0.8 * lap, 1.0), 0.25 * (1 - rust)


def plywood(s):
    """Rotary-cut ply: broad wandering figure, small patches, no boards."""
    x = np.arange(s, dtype=np.float32) / s
    u = x[None, :] + 0.16 * (noise(s, 6, 131) - 0.5)
    figure = 0.5 + 0.5 * np.sin(2 * math.pi * (7 * u + 0.8 * np.sin(2 * math.pi * 2 * u)))
    fibre = noise(s, 128, 132)
    fibre = sum(np.roll(fibre, k * 3, 0) for k in range(-4, 5)) / 9
    return grey(0.84 + 0.14 * figure + 0.35 * (fibre - 0.5)), 0.62 + 0.10 * figure, relief(fibre, 0.6)


def _boards(s, seed, wear):
    n = 6
    x = np.arange(s, dtype=np.float32) / s
    idx = (x * n).astype(int) % n
    rng = np.random.default_rng(seed)
    off, tone = rng.random(n), 0.82 + 0.30 * rng.random(n).astype(np.float32)
    warp = noise(s, 8, seed + 1) * 0.35
    u = x[None, :] * n + warp
    phase = (off[idx] * 6.283)[None, :]
    grain = 0.5 + 0.5 * np.sin(2 * math.pi * (3.0 * u + 0.9 * np.sin(2 * math.pi * u + phase)) + phase)
    fine = noise(s, 128, seed + 2)
    fine = sum(np.roll(fine, k * 3, 0) for k in range(-4, 5)) / 9          # fibres run along the board
    seam = ((np.arange(s) % (s / n)) < 3.5).astype(np.float32)[None, :] * np.ones((s, 1), np.float32)
    v = tone[idx][None, :] * (0.86 + 0.16 * grain + 0.20 * (fine - 0.5))
    crack = np.clip((fine - 0.60) * 7, 0, 1) * wear
    v = v * (1 - 0.60 * seam) * (1 - 0.35 * crack)
    half = s // n // 2                                   # the tile edge runs through a board, not along a gap
    return tuple(np.roll(m, half, 1) for m in (v, seam, fine, crack))


def planks(s):
    v, seam, fine, _c = _boards(s, 71, 0.0)
    return grey(v), 0.52 + 0.14 * fine + 0.2 * seam, relief(0.4 * fine - 2.0 * seam, 0.9)


def planks_worn(s):
    v, seam, fine, crack = _boards(s, 81, 1.0)
    dirt = noise(s, 8, 84)
    return grey(v * (0.86 + 0.24 * dirt)), 0.70 + 0.16 * fine, relief(0.8 * fine - 2.0 * seam - 1.2 * crack, 1.2)


def cast_concrete(s):
    """Trowelled concrete: cloudy, pores, stains."""
    cloud = 0.6 * noise(s, 8, 91) + 0.4 * noise(s, 32, 92)
    sand = np.random.default_rng(93).random((s, s)).astype(np.float32)
    pore = np.clip((noise(s, 128, 94) - 0.80) * 8, 0, 1)
    return grey((0.86 + 0.22 * cloud + 0.06 * (sand - 0.5)) * (1 - 0.35 * pore)), 0.74 + 0.16 * cloud, relief(0.35 * sand - pore, 0.8)


def rubber(s):
    dust, fine = noise(s, 16, 101), noise(s, 128, 102)
    return grey(0.86 + 0.30 * dust), 0.78 + 0.12 * dust, relief(fine, 0.5)


def leather(s):
    grain, worn = noise(s, 72, 111), noise(s, 8, 112)
    return grey(0.84 + 0.14 * grain + 0.18 * worn), 0.50 + 0.14 * grain - 0.10 * worn, relief(grain, 1.2)


def cordura(s):
    """Coarse nylon of vests and pouches: a two-over-two basket weave, 64 threads a tile, a heavier thread every eighth."""
    n = 64
    y, x = np.mgrid[0:s, 0:s].astype(np.float32) * n / s
    over = ((np.floor(x / 2) + np.floor(y / 2)) % 2) < 1
    round_x, round_y = np.sin(np.pi * (x % 1)), np.sin(np.pi * (y % 1))
    h = np.where(over, round_x * (0.55 + 0.45 * np.sin(np.pi * ((y / 2) % 1))), round_y * (0.55 + 0.45 * np.sin(np.pi * ((x / 2) % 1))))
    rip = np.maximum((np.floor(x) % 8 == 0), (np.floor(y) % 8 == 0)).astype(np.float32)
    h = (h + 0.35 * rip * h).astype(np.float32)
    worn = noise(s, 10, 131)
    return grey(0.66 + 0.40 * h + 0.24 * (worn - 0.5)), 0.80 + 0.10 * worn - 0.06 * h, relief(h, 1.6)


def webbing(s):
    """Woven strap, ribs across its length."""
    y, x = np.mgrid[0:s, 0:s].astype(np.float32) / s
    h = (0.5 + 0.5 * np.sin(2 * np.pi * 48 * y)) * (0.8 + 0.2 * np.sin(2 * np.pi * 96 * x))
    worn = noise(s, 12, 132)
    return grey(0.74 + 0.30 * h + 0.2 * (worn - 0.5)), 0.72 + 0.1 * worn, relief(h.astype(np.float32), 1.2)


# --- shop fittings (T-OW-19) -------------------------------------------------------------------------

def wall_emulsion(s):
    """Rolled wall paint: orange peel, faint patches where it was touched up."""
    peel, patchy = noise(s, 128, 11), noise(s, 8, 12)
    return grey(0.95 + 0.05 * patchy + 0.03 * (peel - 0.5)), 0.66 + 0.08 * patchy, relief(peel, 0.7)


def veneer(s):
    """Laminate wood veneer, 0.3 m boards at tile 1.2 m."""
    x = np.arange(s, dtype=np.float32) / s
    u = x[None, :] + noise(s, 8, 21) * 0.05
    grain = 0.5 + 0.5 * np.sin(2 * math.pi * (14 * u + 1.6 * np.sin(2 * math.pi * 3 * u)))
    fine = np.repeat(np.random.default_rng(22).random((1, s)).astype(np.float32), s, axis=0)
    board = np.random.default_rng(23).random(4).astype(np.float32)[(x * 4).astype(int) % 4][None, :]
    seam = ((np.arange(s) % (s // 4)) < 3).astype(np.float32)[None, :]
    v = (0.72 + 0.16 * grain + 0.10 * fine + 0.14 * board) * (1 - 0.5 * seam)
    v, fine, seam = np.roll(v, s // 8, 1), np.roll(fine, s // 8, 1), np.roll(seam, s // 8, 1)
    return grey(v), 0.38 + 0.12 * fine + 0.2 * seam * np.ones((s, 1), np.float32), relief(-seam * np.ones((s, 1), np.float32), 0.8)


def powder_coat(s):
    """Powder-coated sheet steel with hand marks and rubbed spots."""
    marks, dust = noise(s, 16, 31), noise(s, 64, 32)
    return grey(0.92 + 0.14 * marks), 0.34 + 0.22 * marks + 0.06 * dust, relief(dust, 0.25)


def render_coat(s):
    """Painted render of a kept house: float marks, a faint cloudiness, a hint of dust in the low spots."""
    grain, floated, cloud = noise(s, 170, 71), noise(s, 40, 72), noise(s, 6, 73)
    h = 0.55 * grain + 0.45 * floated
    low = np.clip((0.42 - h) * 5, 0, 1)
    d = grey(0.965 + 0.06 * cloud + 0.05 * (grain - 0.5) + 0.03 * (floated - 0.5))
    d = d * (1 - np.array([0.05, 0.07, 0.10], np.float32) * low[..., None])
    return d, 0.80 + 0.08 * grain, relief(h, 0.55)


def formwork(s):
    """Fair-faced concrete, 1.5 x 1 m panels: joints, tie holes, small voids, run marks under the joints."""
    cloud, fine, run, void = noise(s, 10, 81), noise(s, 128, 82), streaks(s, 83), noise(s, 96, 84)
    y, x = np.mgrid[0:s, 0:s]
    px, py = s // 2, s // 3
    seam = np.maximum((np.minimum(x % px, px - x % px) < 1.6), (np.minimum(y % py, py - y % py) < 1.6)).astype(np.float32)
    hole = np.zeros((s, s), np.float32)
    for cx in (0.2, 0.8):
        for cy in (0.25, 0.75):
            r2 = (x % px - cx * px) ** 2 + (y % py - cy * py) ** 2
            hole = np.maximum(hole, np.clip(1.6 - np.sqrt(r2) / (s / 200), 0, 1))
    pore = np.clip((void - 0.84) * 14, 0, 1)
    ids = (np.floor(x / px) + 2 * np.floor(y / py)).astype(int)
    panel = np.random.default_rng(85).random(6).astype(np.float32)[ids % 6]
    d = grey((0.88 + 0.12 * cloud + 0.05 * (fine - 0.5) + 0.06 * panel + 0.05 * run) * (1 - 0.42 * seam) * (1 - 0.55 * hole) * (1 - 0.30 * pore))
    return d, 0.72 + 0.14 * fine, relief(0.12 * fine - 0.8 * seam - 0.9 * hole - 0.5 * pore, 0.9)


def mosaic(s):
    """Glazed pool mosaic, 10 x 10 stones: every stone its own shade, pale joints."""
    n = 10
    y, x = np.mgrid[0:s, 0:s]
    cx, cy = (x * n // s) % n, (y * n // s) % n
    shade = np.random.default_rng(91).random((n, n)).astype(np.float32)[cy, cx]
    fx, fy = (x * n / s) % 1, (y * n / s) % 1
    edge = np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy))
    joint = np.clip((0.07 - edge) * 30, 0, 1).astype(np.float32)
    d = grey(0.78 + 0.36 * shade) * (1 - joint[..., None]) + np.array([1.7, 1.25, 1.15], np.float32) * joint[..., None]
    return d, 0.12 + 0.6 * joint, relief(-joint, 0.7)


GENERATORS = {"own_mosaic": mosaic, "own_render": render_coat, "own_formwork": formwork, "own_steel": steel, "own_galv": galvanised, "own_paint": painted, "own_corrugated": corrugated, "own_ply": plywood, "own_planks": planks, "own_planks_worn": planks_worn,
              "own_concrete": cast_concrete, "own_rubber": rubber, "own_leather": leather, "own_cordura": cordura, "own_webbing": webbing,
              "shop_paint": wall_emulsion, "shop_veneer": veneer, "shop_metal": powder_coat}

# name: same tuple as kit.MATERIALS; the colour is the sRGB albedo one sees (mean of the map)
OVERRIDES = {
    "concrete":       ("gen:own_concrete", (0.60, 0.585, 0.55), 2.0, 0.0, 0.0, 0.9),
    "concrete_dirty": ("gen:own_concrete", (0.47, 0.45, 0.41), 2.0, 0.0, 0.0, 0.9),
    "plaster_white":  ("gen:own_render", (0.855, 0.845, 0.815), 3.0, 0.0, 0.0, 0.7),       # T-LOOK-13: the scan looked mouldy
    "concrete_wall":  ("gen:own_formwork", (0.655, 0.645, 0.615), 3.0, 0.0, 0.0, 0.8),    # and this one mustard yellow
    "metal_dark":     ("gen:own_steel", (0.21, 0.22, 0.235), 1.0, 0.45, 0.0, 0.7),
    "metal_galv":     ("gen:own_galv", (0.60, 0.62, 0.64), 1.0, 0.60, 0.0, 0.6),
    "metal_green":    ("gen:own_paint", (0.16, 0.31, 0.22), 1.5, 0.05, 0.0, 0.8),
    "metal_blue":     ("gen:own_paint", (0.15, 0.27, 0.46), 1.0, 0.05, 0.0, 0.8),
    "corrugated":     ("gen:own_corrugated", (0.50, 0.53, 0.53), 2.0, 0.0, 0.0, 1.0),
    "plywood":        ("gen:own_ply", (0.64, 0.49, 0.33), 1.2, 0.0, 0.0, 0.6),
    "roof_tiles":     ("clay_roof_tiles_02", (0.60, 0.42, 0.33), 2.0, 0.0, 0.0, 1.0),   # fired clay; the scan supplies the tiles, not its orange
    "wood":           ("gen:own_planks", (0.50, 0.35, 0.22), 1.2, 0.0, 0.0, 0.9),
    "wood_worn":      ("gen:own_planks_worn", (0.50, 0.42, 0.33), 1.2, 0.0, 0.0, 1.0),
    "wood_creosote":  ("gen:own_planks_worn", (0.27, 0.22, 0.18), 1.5, 0.0, 0.05, 0.8),
    "rubber":         ("gen:own_rubber", (0.10, 0.10, 0.105), 0.6, 0.0, 0.0, 0.6),
    "cordura_black":  ("gen:own_cordura", (0.135, 0.135, 0.140), 0.10, 0.0, 0.0, 0.9),   # T-CHAR-03: vests and pouches
    "cordura_olive":  ("gen:own_cordura", (0.300, 0.305, 0.215), 0.10, 0.0, 0.0, 0.9),
    "cordura_navy":   ("gen:own_cordura", (0.120, 0.145, 0.205), 0.10, 0.0, 0.0, 0.9),
    "webbing_black":  ("gen:own_webbing", (0.165, 0.165, 0.170), 0.08, 0.0, 0.0, 0.8),
    "webbing_olive":  ("gen:own_webbing", (0.350, 0.350, 0.255), 0.08, 0.0, 0.0, 0.8),
    "webbing_navy":   ("gen:own_webbing", (0.155, 0.180, 0.240), 0.08, 0.0, 0.0, 0.8),
    "leather":        ("gen:own_leather", (0.27, 0.18, 0.12), 0.5, 0.0, 0.0, 0.9),
    "paint_red":      ("gen:own_paint", (0.60, 0.10, 0.07), 1.0, 0.05, 0.0, 0.5),
    "paint_yellow":   ("gen:own_paint", (0.80, 0.60, 0.12), 1.0, 0.05, 0.0, 0.5),
    "paint_green":    ("gen:own_paint", (0.12, 0.30, 0.19), 1.0, 0.05, 0.0, 0.5),
    "paint_black":    ("gen:own_paint", (0.12, 0.12, 0.13), 1.0, 0.05, 0.0, 0.5),
    "paint_white":    ("gen:own_paint", (0.80, 0.80, 0.77), 1.0, 0.05, 0.0, 0.5),
    "paint_blue":     ("gen:own_paint", (0.10, 0.22, 0.48), 1.0, 0.05, 0.0, 0.5),
    "shop_paint":     ("gen:shop_paint", (0.80, 0.77, 0.68), 1.6, 0.0, 0.0, 0.6),
    "shop_veneer":    ("gen:shop_veneer", (0.56, 0.37, 0.22), 1.2, 0.0, 0.0, 0.6),
    "shop_metal":     ("gen:shop_metal", (0.27, 0.28, 0.30), 0.8, 0.15, 0.0, 0.5),
}
