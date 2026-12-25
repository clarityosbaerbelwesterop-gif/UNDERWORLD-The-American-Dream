"""FX texture generator (C3, T-FX-02): flipbooks and sprites that replace the gradient discs of T-FX-01.

Pure Python (numpy + Pillow), deterministic (fixed seeds), no third-party images. Writes
  Assets/FX/Textures/<ID>.png      RGBA, straight alpha
  Assets/FX/Textures/fx_textures.json   id -> {frames_h, frames_v, blend, loop, note}
which Scripts/tools/build_fx.gd (Godot) reads when it builds Scenes/FX/FX_*.tscn.

    Tools/uwp build-fx-textures [--only T_FX_Smoke_8x8,...] [--size 128]

Flipbooks are 8 x 8 = 64 frames. Smoke and fire carry their own fake lighting / temperature ramp so
they read under every time of day; the particle's vertex colour still tints them (dust, steam, blood).
"""
import argparse
import json
import math
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(REPO, "Assets", "FX", "Textures")


# ------------------------------------------------------------------ noise
class Perlin3:
    """Classic improved Perlin noise, vectorised. Range about [-1, 1]."""
    G = np.array([[1, 1, 0], [-1, 1, 0], [1, -1, 0], [-1, -1, 0], [1, 0, 1], [-1, 0, 1],
                  [1, 0, -1], [-1, 0, -1], [0, 1, 1], [0, -1, 1], [0, 1, -1], [0, -1, -1]], dtype=np.float64)

    def __init__(self, seed):
        p = np.random.default_rng(seed).permutation(256)
        self.p = np.concatenate([p, p]).astype(np.int64)

    @staticmethod
    def _fade(t):
        return t * t * t * (t * (t * 6 - 15) + 10)

    def _grad(self, h, x, y, z):
        g = self.G[h % 12]
        return g[..., 0] * x + g[..., 1] * y + g[..., 2] * z

    def __call__(self, x, y, z):
        xi, yi, zi = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64), np.floor(z).astype(np.int64)
        xf, yf, zf = x - xi, y - yi, z - zi
        xi, yi, zi = xi & 255, yi & 255, zi & 255
        u, v, w = self._fade(xf), self._fade(yf), self._fade(zf)
        p = self.p
        a, b = p[xi] + yi, p[xi + 1] + yi
        aa, ab, ba, bb = p[a] + zi, p[a + 1] + zi, p[b] + zi, p[b + 1] + zi
        l = lambda t, a_, b_: a_ + t * (b_ - a_)
        x1 = l(u, self._grad(p[aa], xf, yf, zf), self._grad(p[ba], xf - 1, yf, zf))
        x2 = l(u, self._grad(p[ab], xf, yf - 1, zf), self._grad(p[bb], xf - 1, yf - 1, zf))
        x3 = l(u, self._grad(p[aa + 1], xf, yf, zf - 1), self._grad(p[ba + 1], xf - 1, yf, zf - 1))
        x4 = l(u, self._grad(p[ab + 1], xf, yf - 1, zf - 1), self._grad(p[bb + 1], xf - 1, yf - 1, zf - 1))
        return l(w, l(v, x1, x2), l(v, x3, x4))


def fbm(noise, x, y, z, octaves=5, lac=2.0, gain=0.5):
    s, amp, f, norm = 0.0, 1.0, 1.0, 0.0
    for i in range(octaves):
        s = s + amp * noise(x * f + i * 17.3, y * f + i * 9.1, z * f + i * 3.7)
        norm += amp
        amp *= gain
        f *= lac
    return s / norm          # about [-0.7, 0.7]


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def grid(n):
    """Cell coordinates u (right), v (down) in [-1, 1]."""
    c = (np.arange(n) + 0.5) / n * 2.0 - 1.0
    return np.meshgrid(c, c)


def blur(a, r=1):
    out = a.copy()
    for _ in range(r):
        out = (out + np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) / 5.0
    return out


def ramp(x, stops):
    """Piecewise-linear colour ramp: stops = [(pos, (r, g, b, a)), ...]."""
    x = np.clip(x, 0.0, 1.0)
    pos = np.array([s[0] for s in stops])
    cols = np.array([s[1] for s in stops], dtype=np.float64)
    out = np.empty(x.shape + (4,))
    for c in range(4):
        out[..., c] = np.interp(x, pos, cols[:, c])
    return out


def atlas(frames, cols):
    n = frames[0].shape[0]
    rows = math.ceil(len(frames) / cols)
    img = np.zeros((rows * n, cols * n, 4))
    for i, f in enumerate(frames):
        r, c = divmod(i, cols)
        img[r * n:(r + 1) * n, c * n:(c + 1) * n] = f
    return img


def edge_fade(a, n, px=4):
    """Alpha 0 on the 2 outer pixels of a cell, then a ramp to full over the next px-2 (no bleeding into
    the neighbour frame, also not in the first mip levels). test_fx_textures checks the border."""
    m = np.ones((n, n))
    ramp_ = np.clip((np.arange(px) - 1.0) / (px - 1.0), 0.0, 1.0)      # px=4: 0, 0, 1/3, 2/3
    for i, v in enumerate(ramp_):
        m[i, :] *= v; m[-1 - i, :] *= v; m[:, i] *= v; m[:, -1 - i] *= v
    return a * m


def lit_gray(dens, light=(-0.45, -0.65, 0.6), k=6.0, ambient=0.55):
    """Fake top-left lighting from the density gradient + self-shadowing of thick parts."""
    d = blur(dens, 2)
    gy, gx = np.gradient(d)
    nx, ny, nz = -gx * k * dens.shape[0] / 32.0, -gy * k * dens.shape[0] / 32.0, np.ones_like(d)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    L = np.array(light) / np.linalg.norm(light)
    ndl = (nx * L[0] + ny * L[1] + nz * L[2]) / ln
    shade = ambient + (1 - ambient) * np.clip(ndl, 0, 1)
    shade *= 1.0 - 0.35 * smoothstep(0.3, 1.0, d)
    return np.clip(shade, 0, 1)


# ------------------------------------------------------------------ textures
def puff_heights(u, v, blobs):
    """Union of spheres as a height field: H = max over blobs of sqrt(r^2 - d^2) (0 outside)."""
    H = np.zeros_like(u)
    for cx, cy, r in blobs:
        h2 = r * r - ((u - cx) ** 2 + (v - cy) ** 2)
        H = np.maximum(H, np.sqrt(np.clip(h2, 0, None)))
    return H


def shade_heights(H, detail, light=(-0.5, -0.7, 0.55), ambient=0.42):
    """Lambert on the sphere-union normal, perturbed by fbm detail, plus a soft rim darkening."""
    gy, gx = np.gradient(H + detail)
    n = H.shape[0]
    nx, ny, nz = -gx * n * 0.5, -gy * n * 0.5, np.ones_like(H)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    L = np.array(light) / np.linalg.norm(light)
    ndl = np.clip((nx * L[0] + ny * L[1] + nz * L[2]) / ln, 0, 1)
    return np.clip(ambient + (1 - ambient) * ndl, 0, 1)


def make_blobs(rng, count, spread, rmin, rmax):
    blobs = [(0.0, 0.0, rmax)]
    for _ in range(count - 1):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.2, 1.0) * spread
        blobs.append((math.cos(a) * d, math.sin(a) * d * 0.85, rng.uniform(rmin, rmax)))
    return blobs


def smoke_8x8(n, seed=11):
    """Billowing puff built from lit spheres: grows, rises a little, erodes and thins. Grey, tinted by vertex colour."""
    rng = np.random.default_rng(seed)
    P = Perlin3(seed)
    u, v = grid(n)
    base = make_blobs(rng, 10, 0.4, 0.2, 0.34)
    frames = []
    for f in range(64):
        t = f / 63.0
        grow = 0.72 + 0.28 * (1 - (1 - t) ** 2)
        blobs = [(cx * (1.0 + 0.35 * t) * grow, cy * (1.0 + 0.35 * t) * grow - 0.06 * t, r * grow * 1.2) for cx, cy, r in base]
        H = puff_heights(u, v, blobs)
        Hn = H / (H.max() + 1e-6)
        det = fbm(P, u * 3.0, v * 3.0 + t * 0.6, t * 0.7, 5)
        erode = 0.12 + 0.75 * smoothstep(0.35, 1.0, t)
        a = smoothstep(erode, erode + 0.35, Hn + det * 0.45) * smoothstep(0.0, 0.12, Hn)
        a *= (1.0 - 0.55 * smoothstep(0.5, 1.0, t)) * (0.55 + 0.45 * smoothstep(0.0, 0.08, t))
        g = shade_heights(H, det * 0.08)
        frames.append(np.dstack([g, g, g, edge_fade(np.clip(a, 0, 1), n)]))
    return atlas(frames, 8)


FIRE_RAMP = [(0.0, (0.25, 0.02, 0.0, 0.0)), (0.18, (0.55, 0.06, 0.01, 0.55)), (0.4, (0.95, 0.32, 0.04, 0.9)),
             (0.65, (1.0, 0.62, 0.15, 1.0)), (0.85, (1.0, 0.86, 0.45, 1.0)), (1.0, (1.0, 0.97, 0.85, 1.0))]


def fire_8x8(n, seed=23):
    """Looping flame tongues (64 frames, seamless by crossfading two time windows). Additive."""
    P = Perlin3(seed)
    u, v = grid(n)
    h = (1.0 - v) / 2.0                                    # 0 bottom .. 1 top

    def flame(tt):
        nz = fbm(P, u * 2.2, (v + tt * 3.0) * 1.3, tt * 0.9, 5) / 0.7 * 0.5 + 0.5
        jit = fbm(P, h * 2.0 + 7.0, tt * 1.4, 1.7, 3) * 0.25 * h
        width = 0.78 * (1 - h) ** 0.55 + 0.05
        across = smoothstep(1.0, 0.15, np.abs(u - jit) / width)
        temp = (1.05 - 1.3 * h) + (nz - 0.5) * 1.5
        return np.clip(temp * across, 0, 1)

    frames = []
    for f in range(64):
        t = f / 64.0
        temp = (1 - t) * flame(t) + t * flame(t - 1.0)       # seamless loop over 64 frames
        temp *= smoothstep(1.0, 0.8, v)                      # soft base
        c = ramp(temp, FIRE_RAMP)
        c[..., 3] = edge_fade(c[..., 3] * smoothstep(0.05, 0.3, temp), n)
        frames.append(c)
    return atlas(frames, 8)


def explosion_8x8(n, seed=37):
    """One-shot fireball of lit spheres: white-hot -> orange -> dark smoke that erodes. Alpha blend."""
    rng = np.random.default_rng(seed)
    P = Perlin3(seed)
    u, v = grid(n)
    base = make_blobs(rng, 12, 0.5, 0.2, 0.36)
    frames = []
    for f in range(64):
        t = f / 63.0
        grow = 0.3 + 0.7 * (1 - (1 - min(t * 1.7, 1.0)) ** 3)
        blobs = [(cx * grow * 1.15, cy * grow * 1.15 - 0.12 * t, r * grow * (1 + 0.15 * t)) for cx, cy, r in base]
        H = puff_heights(u, v, blobs)
        Hn = H / (H.max() + 1e-6)
        det = fbm(P, u * 3.2, v * 3.2 + t, t * 1.2, 5)
        erode = 0.05 + 0.85 * smoothstep(0.45, 1.0, t)
        a = smoothstep(erode, erode + 0.3, Hn + det * 0.4) * smoothstep(0.0, 0.1, Hn)
        heat = np.clip((1.0 - t / 0.45) * (0.45 + 0.9 * Hn + det * 0.8), 0, 1)
        fire = ramp(heat, FIRE_RAMP)[..., :3]
        g = shade_heights(H, det * 0.08, ambient=0.35)[..., None]
        smoke = np.concatenate([g * 0.34, g * 0.31, g * 0.29], axis=2)
        k = smoothstep(0.08, 0.4, heat)[..., None]
        rgb = smoke * (1 - k) + fire * k
        a = np.clip(np.maximum(a * (1 - 0.6 * smoothstep(0.7, 1.0, t)), k[..., 0] * a), 0, 1)
        frames.append(np.dstack([rgb, edge_fade(a, n)]))
    return atlas(frames, 8)


def muzzle_2x2(n, seed=41):
    """Four muzzle flash sprites: 0/1 seen from the front (star), 2/3 from the side (cone). Additive."""
    P = Perlin3(seed)
    rng = np.random.default_rng(seed)
    u, v = grid(n)
    out = []
    for i in range(4):
        if i < 2:
            r = np.sqrt(u * u + v * v)
            th = np.arctan2(v, u)
            k = 5 if i == 0 else 4
            ph = rng.uniform(0, math.tau)
            # spikes taper (sharper angular falloff further out) and die before the cell border
            window = smoothstep(0.95, 0.55, r)
            spikes = np.abs(np.cos(k * 0.5 * (th + ph))) ** (14 + 90 * r) * np.exp(-r / (0.45 + 0.1 * i)) * window
            spikes2 = np.abs(np.cos(k * (th + ph * 0.7))) ** (30 + 120 * r) * np.exp(-r / 0.3) * 0.6 * window
            nz = fbm(P, u * 6 + i * 9, v * 6, i * 2.0, 4) / 0.7 * 0.5 + 0.5
            core = np.exp(-(r / 0.16) ** 2)
            val = np.clip(core * 1.2 + (spikes + spikes2) * (0.55 + 0.6 * nz) + 0.35 * np.exp(-(r / 0.42) ** 2) * nz, 0, 1.2)
        else:
            # side view: a ragged teardrop flame plume (widest just ahead of the muzzle, tongues along the
            # flow, tapering tip) plus two short muzzle-brake petals; base kept off the cell edge
            base_v = 0.76                                     # the muzzle, near the cell bottom
            x = (base_v - v) / (base_v + 0.9)                 # 0 at the muzzle .. 1 near the top (+Y)
            xc = np.clip(x, 0.0, 1.0)
            ragged = fbm(P, xc * 4.0 + i * 5.0, i * 1.3, 0.5, 3) / 0.7 * 0.5 + 0.5
            env = 0.3 * np.sin(np.pi * xc ** 0.55) ** 0.9 * (0.75 + 0.5 * ragged) + 1e-3
            tongues = fbm(P, u * 9.0 + i * 7.0, xc * 2.2, i * 0.9, 4) / 0.7 * 0.5 + 0.5
            plume = smoothstep(1.0, 0.3, np.abs(u) / env) * smoothstep(-0.03, 0.05, x) * smoothstep(1.0, 0.55, x)
            plume = plume * (0.5 + 0.7 * tongues) * (1.0 - xc) ** 0.6
            petal = np.zeros_like(u)
            for side in (-1.0, 1.0):
                a = math.radians(38.0 + 6.0 * i)
                py = base_v - v
                along = u * side * math.sin(a) + py * math.cos(a)
                across = u * side * math.cos(a) - py * math.sin(a)
                petal = np.maximum(petal, np.exp(-(across / 0.035) ** 2) * smoothstep(0.0, 0.05, along) * smoothstep(0.36, 0.1, along))
            core = np.exp(-((x - 0.04) / 0.055) ** 2 - (u / 0.08) ** 2)
            val = np.clip(plume * 1.15 + petal * (0.4 + 0.5 * tongues) + core * 1.3, 0, 1.2)
        c = ramp(np.clip(val, 0, 1), [(0.0, (1.0, 0.35, 0.05, 0.0)), (0.25, (1.0, 0.45, 0.08, 0.6)),
                                     (0.55, (1.0, 0.72, 0.25, 1.0)), (0.85, (1.0, 0.92, 0.65, 1.0)), (1.0, (1.0, 1.0, 0.95, 1.0))])
        c[..., 3] = edge_fade(c[..., 3] * smoothstep(0.02, 0.2, val), n)
        out.append(c)
    return atlas(out, 2)


def streak(n):
    """Spark / tracer streak, tall (head at the top), hot white core. Additive."""
    h, w = n * 4, n
    x = (np.arange(w) + 0.5) / w * 2 - 1
    y = (np.arange(h) + 0.5) / h                              # 0 top (head) .. 1 tail
    X, Y = np.meshgrid(x, y)
    across = np.exp(-(X / 0.22) ** 2)
    along = smoothstep(0.0, 0.08, Y) * (1 - Y) ** 1.6
    val = np.clip(across * along * 1.4, 0, 1)
    c = ramp(val, [(0.0, (1.0, 0.45, 0.1, 0.0)), (0.4, (1.0, 0.7, 0.3, 0.8)), (0.8, (1.0, 0.93, 0.7, 1.0)), (1.0, (1, 1, 1, 1))])
    c[..., 3] *= smoothstep(0.02, 0.15, val)
    return c


def chips_4x4(n, seed=53):
    """16 irregular debris chips (concrete / wood / glass are tinted by the vertex colour)."""
    rng = np.random.default_rng(seed)
    P = Perlin3(seed)
    u, v = grid(n)
    out = []
    for i in range(16):
        # A broken piece: straight edges, and two or three fracture planes across it that never meet in the middle
        # (sectors round the centre looked like a grey wheel when a chip flew past the lens, live QA F-5-3).
        k = rng.integers(5, 8)
        ang = np.sort((np.arange(k) + rng.uniform(-0.32, 0.32, k)) * math.tau / k)
        stretch = rng.uniform(0.55, 0.9)
        rad = rng.uniform(0.655, 0.965, k)
        px, py = np.cos(ang) * rad, np.sin(ang) * rad * stretch
        dist = np.full_like(u, np.inf)      # distance to the nearest edge, positive inside
        for a in range(k):
            b = (a + 1) % k
            ex, ey = px[b] - px[a], py[b] - py[a]
            dist = np.minimum(dist, (ex * (v - py[a]) - ey * (u - px[a])) / math.hypot(ex, ey))
        nz = fbm(P, u * 4 + i, v * 4, i * 0.5, 3)
        inside = smoothstep(0.0, 0.04, dist + nz * 0.05)
        shade = 0.7 + nz * 0.35 - 0.2 * v - 0.1 * u
        for _ in range(rng.integers(2, 4)):
            t = rng.uniform(0, math.tau)
            off = rng.choice([-1, 1]) * rng.uniform(0.18, 0.4)
            side = u * math.cos(t) + v * math.sin(t) - off + nz * 0.12
            shade = shade + smoothstep(-0.02, 0.02, side) * rng.choice([-0.2, 0.14])
        shade = np.clip(shade - 0.25 * smoothstep(0.1, 0.0, dist), 0.2, 1.0)
        out.append(np.dstack([shade, shade, shade, edge_fade(inside, n, 2)]))
    return atlas(out, 4)


def blood_2x2(n, seed=61):
    """0/1 droplet clusters (metaballs), 2/3 fine mist. White shading, tinted dark red by the colour ramp."""
    rng = np.random.default_rng(seed)
    P = Perlin3(seed)
    u, v = grid(n)
    out = []
    for i in range(4):
        if i < 2:
            field = np.zeros_like(u)
            for _ in range(rng.integers(7, 12)):
                cx, cy = rng.normal(0, 0.32, 2)
                rr = rng.uniform(0.05, 0.16)
                field += rr * rr / ((u - cx) ** 2 + (v - cy) ** 2 + 1e-4)
            a = smoothstep(0.9, 1.15, field)
            shade = np.clip(0.75 + 0.25 * lit_gray(a, ambient=0.6), 0, 1)
        else:
            nz = fbm(P, u * 3 + i * 5, v * 3, i, 5) / 0.7 * 0.5 + 0.5
            a = np.clip((nz * 1.4 - 0.4) * smoothstep(1.0, 0.2, np.sqrt(u * u + v * v)), 0, 1) * 0.8
            shade = np.ones_like(a) * 0.9
        out.append(np.dstack([shade, shade, shade, edge_fade(a, n)]))
    return atlas(out, 2)


TEXTURES = {
    "T_FX_Smoke_8x8": (lambda n: smoke_8x8(n), {"frames_h": 8, "frames_v": 8, "blend": "mix", "baked_color": False, "loop": False,
                       "note": "billowing puff, grows + rises + thins; lit top-left; tint = vertex colour"}),
    "T_FX_Fire_8x8": (lambda n: fire_8x8(n), {"frames_h": 8, "frames_v": 8, "blend": "add", "baked_color": True, "loop": True,
                      "note": "seamless 64-frame flame loop, temperature ramp baked"}),
    "T_FX_Explosion_8x8": (lambda n: explosion_8x8(n), {"frames_h": 8, "frames_v": 8, "blend": "mix", "baked_color": True, "loop": False,
                           "note": "one-shot fireball -> dark smoke"}),
    "T_FX_Muzzle_2x2": (lambda n: muzzle_2x2(n * 2), {"frames_h": 2, "frames_v": 2, "blend": "add", "baked_color": True, "loop": False,
                        "note": "0/1 front star (billboard), 2/3 side cone pointing up (velocity-aligned); random frame per particle"}),
    "T_FX_Streak": (lambda n: streak(n // 2), {"frames_h": 1, "frames_v": 1, "blend": "add", "baked_color": True, "loop": False,
                    "note": "spark / tracer, head at the top; velocity-aligned quads"}),
    "T_FX_Chips_4x4": (lambda n: chips_4x4(n // 2), {"frames_h": 4, "frames_v": 4, "blend": "mix", "baked_color": False, "loop": False,
                       "note": "16 debris chips, random frame per particle"}),
    "T_FX_BulletHole_01": (lambda n: bullet_hole(n, 71)[0], {"frames_h": 1, "frames_v": 1, "blend": "decal", "kind": "decal_albedo",
                           "baked_color": False, "loop": False, "note": "Decal albedo: core, spalled crater, cracks, halo"}),
    "T_FX_BulletHole_01_N": (lambda n: normal_from_height(bullet_hole(n, 71)[1]), {"frames_h": 1, "frames_v": 1, "blend": "decal",
                             "kind": "decal_normal", "baked_color": False, "loop": False, "note": "Decal normal map (OpenGL +Y)"}),
    "T_FX_BulletHole_02": (lambda n: bullet_hole(n, 89)[0], {"frames_h": 1, "frames_v": 1, "blend": "decal", "kind": "decal_albedo",
                           "baked_color": False, "loop": False, "note": "Decal albedo, second variant"}),
    "T_FX_BulletHole_02_N": (lambda n: normal_from_height(bullet_hole(n, 89)[1]), {"frames_h": 1, "frames_v": 1, "blend": "decal",
                             "kind": "decal_normal", "baked_color": False, "loop": False, "note": "Decal normal map, second variant"}),
    "T_FX_Blood_2x2": (lambda n: blood_2x2(n), {"frames_h": 2, "frames_v": 2, "blend": "mix", "baked_color": False, "loop": False,
                       "note": "0/1 droplet clusters, 2/3 mist"}),
}


def bullet_hole(n, seed):
    """Bullet impact in masonry / concrete for a Godot Decal: black core, irregular spalled crater
    of fresh (lighter) material, radial hairline cracks, faint soot/dust halo. Returns
    (rgba albedo, height in [-1, 0]); the decal tints it per surface (modulate)."""
    rng = np.random.default_rng(seed)
    P = Perlin3(seed)
    u, v = grid(n)
    r = np.sqrt(u * u + v * v)
    th = np.arctan2(v, u)
    wob = 1.0 + 0.3 * fbm(P, np.cos(th) * 3.0 + seed, np.sin(th) * 3.0 + r * 2.0, 0.3, 4)
    rn = r / wob                                             # noisy radius: ragged crater edge
    core = smoothstep(0.13, 0.08, rn)
    crater = smoothstep(0.48, 0.3, rn)
    cracks = np.zeros_like(u)
    for _ in range(rng.integers(3, 6)):
        a = rng.uniform(0, math.tau)
        length = rng.uniform(0.35, 0.65)
        d_ang = np.angle(np.exp(1j * (th - a)))               # wrapped angle difference
        width = 0.004 + 0.01 * np.clip(1 - r / length, 0, 1)
        line = np.exp(-((d_ang * r) / np.maximum(width, 1e-3)) ** 2) * smoothstep(length, length * 0.6, r)
        cracks = np.maximum(cracks, line * smoothstep(0.1, 0.2, r))
    halo = smoothstep(0.95, 0.35, r) * 0.32
    grain = fbm(P, u * 9, v * 9, 1.7, 4) * 0.5 + 0.5
    # albedo: the spalled crater exposes fresh, LIGHT material (reads on any wall); the steep inner
    # wall right around the hole is in shadow; dust/soot halo and cracks are darker than the wall
    fresh = 0.84 * (0.82 + 0.18 * grain)
    shade = 0.36 + (fresh - 0.36) * crater
    shade = shade * (1 - 0.55 * smoothstep(0.2, 0.11, rn))
    shade = shade * (1 - 0.55 * cracks) * (1 - 0.95 * core)
    alpha = np.clip(np.maximum.reduce([core, crater * (0.7 + 0.3 * grain), cracks * 0.55, halo * grain]), 0, 1)
    height = -(0.9 * core + 0.55 * crater * smoothstep(0.42, 0.12, rn) + 0.15 * cracks) - 0.05 * grain * crater
    rgba = np.dstack([shade, shade * 0.98, shade * 0.95, edge_fade(alpha, n)])
    return rgba, np.clip(height, -1, 0)


def normal_from_height(h, strength=6.0):
    """Tangent-space normal map (OpenGL convention, +Y up, which Godot uses) from a height field."""
    gy, gx = np.gradient(h)
    nx, ny, nz = -gx * strength, gy * strength, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.dstack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, nz / ln * 0.5 + 0.5, np.ones_like(h)])


# 95 % alpha-mass radius (fraction of the half cell) of the T-FX-01 gradient discs that the particle
# scales in build_fx.gd were tuned for; a sheet whose sprite fills less of its cell gets a bigger quad.
DISC_R95 = 0.87


def r95(img, frames_h, frames_v):
    """Mean radius (fraction of the half cell) that holds 95 % of each frame's alpha mass."""
    a = img[..., 3]
    ch, cw = a.shape[0] // frames_v, a.shape[1] // frames_h
    yy, xx = np.mgrid[0:ch, 0:cw]
    rr = np.hypot((xx + 0.5) / cw * 2 - 1, (yy + 0.5) / ch * 2 - 1).ravel()
    order = np.argsort(rr)
    out = []
    for r in range(frames_v):
        for c in range(frames_h):
            w = a[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw].ravel()[order]
            if w.sum() <= 0:
                continue
            cum = np.cumsum(w)
            out.append(rr[order][np.searchsorted(cum, 0.95 * cum[-1])])
    return float(np.mean(out)) if out else 1.0


def save(img, path):
    a = np.clip(img, 0, 1)
    Image.fromarray((a * 255 + 0.5).astype(np.uint8), "RGBA").save(path, optimize=True)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--only", default="", help="comma-separated texture ids")
    ap.add_argument("--size", type=int, default=128, help="flipbook cell size in px (8x8 atlas = 8 * size)")
    args = ap.parse_args(argv)
    os.makedirs(OUT, exist_ok=True)
    only = [s for s in args.only.split(",") if s]
    manifest_path = os.path.join(OUT, "fx_textures.json")
    manifest = json.load(open(manifest_path)) if os.path.exists(manifest_path) else {}
    for tid, (fn, meta) in TEXTURES.items():
        if only and tid not in only:
            continue
        img = fn(args.size)
        p = os.path.join(OUT, tid + ".png")
        save(img, p)
        alpha = img[..., 3]
        fill = r95(img, meta["frames_h"], meta["frames_v"])
        manifest[tid] = dict(meta, size=[int(img.shape[1]), int(img.shape[0])],
                             coverage=round(float((alpha > 0.05).mean()), 3), r95=round(fill, 3),
                             quad_scale=round(float(np.clip(DISC_R95 / fill, 1.0, 2.0)), 2))
        print("[FXTEX] %-20s %4dx%-4d coverage %.3f -> %s" % (tid, img.shape[1], img.shape[0],
                                                             manifest[tid]["coverage"], os.path.relpath(p, REPO)))
    with open(manifest_path, "w") as f:
        json.dump(dict(sorted(manifest.items())), f, indent=2)
        f.write("\n")
    print("[FXTEX] RESULT: PASS (%d textures)" % len(manifest))


if __name__ == "__main__":
    main()
