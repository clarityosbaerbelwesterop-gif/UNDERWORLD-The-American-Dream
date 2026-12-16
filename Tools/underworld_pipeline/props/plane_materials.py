"""T-VEG-03: seeded PBR tiles for the Brooklyn London plane, at 1.5 m per repeat.

The kit packs bottom-up sRGB albedo, scalar roughness and OpenGL tangent normals.
No source images, Blender state or shared random stream are used.
"""
import os

import numpy as np


def _noise(rng, size, scale, stretch=1.0):
    """Tileable, unit-variance noise. Scale is a fraction of the repeat."""
    f = np.fft.fftfreq(size).astype(np.float32) * size * scale
    filt = np.exp(-2 * (f[None, :] ** 2 + (stretch * f[:, None]) ** 2))
    field = np.fft.ifft2(np.fft.fft2(rng.standard_normal((size, size))) * filt).real
    return ((field - field.mean()) / field.std()).astype(np.float32)


def _step(start, end, x):
    t = np.clip((x - start) / (end - start), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _maps(color, roughness, height_mm):
    # Central differences in mm. Blender's array axes are V then U.
    step = 2 * 1500 / len(height_mm)
    dx, dy = [(np.roll(height_mm, 1, axis) - np.roll(height_mm, -1, axis)) / step
              for axis in (1, 0)]
    normal = np.stack((dx, dy, np.ones_like(dx)), axis=2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    # Offline generator controls only. Do not export assets with a control enabled.
    mode = os.getenv("UW_PLANE_PBR_SABOTAGE") if __debug__ else None
    if mode == "flat":
        normal[:] = (0, 0, 1)
    if mode == "seam":
        color[:, 0] = 0
    return np.clip(color, 0, 1), np.clip(roughness, 0.35, 0.95), normal * 0.5 + 0.5


def bark(size):
    """Exfoliating grey-brown plates, pale inner wood and finer vertical cracks."""
    rng = np.random.default_rng(4104)
    grain = _noise(rng, size, 0.007, stretch=2.5)
    flake = _noise(rng, size, 0.026)
    plates = _noise(rng, size, 0.18) + 0.16 * flake + 0.035 * grain
    eroded = _step(-0.34, 0.06, plates)
    fresh = _step(0.95, 1.25, plates)
    cracks = _step(1.25, 2.5, grain) * (1 - eroded)
    olive = _step(-0.5, 0.6, _noise(rng, size, 0.19))
    old = np.array([0.37, 0.34, 0.29], np.float32)
    grey = np.array([0.46, 0.45, 0.40], np.float32)
    mid = grey - olive[..., None] * np.array([0.02, 0.01, 0.07], np.float32)
    cream = np.array([0.56, 0.54, 0.46], np.float32)
    color = old + (mid - old) * eroded[..., None] + (cream - mid) * fresh[..., None]
    color *= (1 + 0.025 * grain + 0.03 * flake - 0.15 * cracks)[..., None]
    height = 1.1 * (2 - eroded - fresh) + 0.32 * flake + 0.26 * grain - 1.2 * cracks
    rough = 0.85 - 0.06 * (eroded + fresh) + 0.04 * grain + 0.04 * cracks
    return _maps(color, rough, height)


def leaves(size, *, with_mask=False):
    """Overlapping five-lobed blades with radial veins and optional binary coverage."""
    rng = np.random.default_rng(4105)
    color = np.empty((size, size, 3), np.float32)
    color[:] = (0.21, 0.33, 0.14)
    rough = np.full((size, size), 0.91, np.float32)
    height = np.zeros_like(rough)
    mask_tile = np.zeros_like(rough)
    # Layered stamps wrap across both tile edges, including corners. A stamp spans
    # roughly 10-20 cm. Varying foreshortening avoids identical leaf outlines.
    for i in range(260):
        cx, cy = rng.integers(size, size=2)
        radius = rng.uniform(0.035, 0.074) * size
        reach = int(np.ceil(1.1 * radius))
        y, x = np.mgrid[-reach:reach + 1, -reach:reach + 1]
        angle = rng.uniform(0, 2 * np.pi)
        a, b = np.cos(angle), np.sin(angle)
        u = (a * x - b * y) / radius
        v = (b * x + a * y) / (radius * rng.uniform(0.55, 1))
        theta = np.arctan2(v, u)
        lobe = np.cos(5 * theta)
        edge = 0.64 + 0.18 * lobe + 0.11 * lobe ** 2 + 0.12 * np.cos(theta)
        r = np.hypot(u, v)
        mask = r <= edge
        ix = ((y[mask] + cy) % size, (x[mask] + cx) % size)
        vein = _step(0.85, 1, lobe[mask]) * (1 - r[mask])
        fold = u[mask] * rng.uniform(-0.18, 0.18) + 0.1 * lobe[mask]
        green = rng.uniform(0.31, 0.47) + 0.08 * i / 260
        tint = np.array([rng.uniform(0.53, 0.78), 1.0, rng.uniform(0.27, 0.48)])
        color[ix] = tint * green * (1 + fold + 0.24 * vein)[:, None]
        mask_tile[ix] = 1
        rough[ix] = rng.uniform(0.57, 0.82) - 0.09 * vein
        height[ix] = 1 + 2 * i / 260 + 3 * (1 - r[mask]) + 0.8 * vein + 8 * fold
    color *= (1 + 0.09 * _noise(rng, size, 0.22))[..., None]
    maps = _maps(color, rough, height)
    return (*maps, mask_tile) if with_mask else maps
