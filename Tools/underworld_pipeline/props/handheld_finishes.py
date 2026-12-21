"""Original tileable finishes for the knife and bat. No source texture cache.

The prop kit supplies the base tint and metalness. Each function returns an
RGB tint multiplier, perceptual roughness and an OpenGL tangent-space normal.
"""
import numpy as np


def _noise(s, nx, ny, seed):
    """Periodic smooth value noise, with separate grain scales on each axis."""
    grid = np.random.default_rng(seed).uniform(-1, 1, (ny, nx)).astype(np.float32)

    def axis(n):
        t = np.arange(s, dtype=np.float32) * (n / s)
        i = t.astype(np.int32)
        t -= i
        return i, (i + 1) % n, t * t * (3 - 2 * t)

    x, x1, u = axis(nx)
    y, y1, v = axis(ny)
    rows = grid[:, x] * (1 - u) + grid[:, x1] * u
    return rows[y] * (1 - v[:, None]) + rows[y1] * v[:, None]


def _maps(value, roughness, relief):
    # Central differences wrap across both tile boundaries. Arrays are saved by Pillow.
    dx = np.roll(relief, 1, 1) - np.roll(relief, -1, 1)
    dy = np.roll(relief, -1, 0) - np.roll(relief, 1, 0)
    n = np.stack((dx, dy, np.ones_like(dx)), axis=2)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return np.repeat(value[:, :, None], 3, axis=2), roughness, n * 0.5 + 0.5


def ash(s):
    # Axial U, circumferential V. No transverse plank joins on a turned bat.
    v = np.arange(s, dtype=np.float32)[:, None] / s
    growth = v * 19 + 0.72 * _noise(s, 3, 5, 11) + 0.14 * _noise(s, 8, 19, 12)
    rings = (0.5 + 0.5 * np.sin(2 * np.pi * growth)) ** 5
    fibres = _noise(s, 21, s // 2, 13)
    wash = _noise(s, 7, 26, 14)
    pores = np.maximum(fibres - 0.38, 0) * (0.3 + rings)
    return _maps(1 + 0.09 * wash + 0.08 * fibres - 0.26 * rings - 0.35 * pores,
                 0.39 + 0.055 * rings + 0.06 * wash + 0.12 * pores, 0.035 * fibres - 0.13 * pores - 0.06 * rings)


def tape(s):
    u = np.arange(s, dtype=np.float32) / s
    v = u[:, None]
    # One turn per 16 mm along the handle, with a slightly raised overlap.
    seam = (0.5 + 0.5 * np.cos(2 * np.pi * (5 * u - v))) ** 34
    weave = np.sin(2 * np.pi * 94 * (u - v)) * np.cos(2 * np.pi * 82 * (u + v))
    wear = _noise(s, 12, 14, 35)
    return _maps(1 + 0.18 * wear + 0.12 * weave - 0.36 * seam,
                 0.67 + 0.09 * wear - 0.1 * seam, 0.10 * weave + 0.4 * seam + 0.07 * wear)


def stipple(s):
    bumps = _noise(s, 54, 54, 26)
    grain = _noise(s, s // 2, s // 2, 27)
    relief = np.tanh(2.5 * bumps) + 0.18 * grain
    return _maps(1 + 0.20 * relief, 0.63 - 0.075 * relief + 0.04 * grain, 0.36 * relief)


def satin(s):
    brush = _noise(s, 9, s, 73)
    wear = _noise(s, 12, 18, 74)
    return _maps(0.96 + 0.065 * brush + 0.04 * wear,
                 0.29 + 0.095 * brush + 0.04 * wear, 0.046 * brush)


def oxide(s):
    pits = _noise(s, s // 2, s // 2, 81)
    handling = _noise(s, 8, 8, 82)
    return _maps(1 + 0.16 * pits + 0.08 * handling,
                 0.51 + 0.105 * pits - 0.09 * handling, 0.084 * pits)


FINISHES = {"ash": ash, "tape": tape, "stipple": stipple, "satin": satin, "oxide": oxide}
