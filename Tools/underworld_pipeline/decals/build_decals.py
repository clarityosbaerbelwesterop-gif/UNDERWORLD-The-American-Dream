"""Decal library generator (P2, T-DECAL-01): the "anti plastic look" layer for streets and walls.

Pure Python (numpy + Pillow), deterministic per decal id (seeded). For every decal it writes
  Assets/Decals/<ID>/<ID>_albedo.png   RGBA (alpha = coverage)
  Assets/Decals/<ID>/<ID>_normal.png   tangent-space normal (from a height field)   [if relief]
  Assets/Decals/<ID>/<ID>_orm.png      R=AO, G=roughness, B=metallic               [if it changes gloss]
and a Godot scene GodotProject/Scenes/Decals/<ID>.tscn (one Decal node, projection -Y, size in m).
Everything is invented: graffiti tags name the game's own fictional crews (Los Cuervos, East Hollow,
Kings of Flatbush), the manhole reads "HOLLOW CITY". No photo sources, no third-party textures.

    Tools/uwp build-decals [--only DC_A,DC_B]
"""
import argparse
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
FONT_DIRS = ["/usr/share/fonts/truetype/dejavu", "/usr/share/fonts/truetype/liberation", "/usr/share/fonts/truetype/freefont",
             "/usr/share/fonts/TTF", "/usr/share/fonts"]


# ------------------------------------------------------------------ helpers
def font(size, bold=True):
    names = ("DejaVuSans-Bold.ttf", "LiberationSans-Bold.ttf", "FreeSansBold.ttf") if bold else ("DejaVuSans.ttf",)
    for d in FONT_DIRS:
        for n in names:
            p = os.path.join(d, n)
            if os.path.isfile(p):
                return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def fbm(rng, h, w, octaves=5, base=4):
    """Fractal value noise in [0,1] (bilinear-upsampled random grids)."""
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        g = base * (2 ** o)
        grid = rng.random((g + 1, g + 1)).astype(np.float32)
        im = Image.fromarray((grid * 255).astype(np.uint8)).resize((w, h), Image.BILINEAR)
        out += amp * (np.asarray(im, np.float32) / 255.0)
        tot += amp
        amp *= 0.5
    return out / tot


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def normal_from_height(hgt, strength=4.0):
    gy, gx = np.gradient(hgt.astype(np.float32))
    nx, ny, nz = -gx * strength, gy * strength, np.ones_like(hgt)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / ln, ny / ln, nz / ln], -1)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def rgba(col, alpha):
    """col: (h,w,3) float 0..1 or a tuple; alpha (h,w) 0..1 -> uint8 RGBA."""
    h, w = alpha.shape
    c = np.broadcast_to(np.asarray(col, np.float32), (h, w, 3)) if np.ndim(col) == 1 else col
    out = np.concatenate([np.clip(c, 0, 1), np.clip(alpha, 0, 1)[..., None]], -1)
    return (out * 255).astype(np.uint8)


def blur(a, r):
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255.0


def mask_from_draw(w, h, fn):
    im = Image.new("L", (w, h), 0)
    fn(ImageDraw.Draw(im))
    return np.asarray(im, np.float32) / 255.0


# ------------------------------------------------------------------ decal recipes
def crack(rng, w, h, long=False):
    def draw(d):
        n_main = 2 if long else 4
        for _ in range(n_main):
            if long:
                x, y, ang = 0.0, h * (0.35 + 0.3 * rng.random()), 0.0
            else:
                x, y, ang = w * rng.random(), h * rng.random(), rng.random() * math.tau
            width = max(2, int(w / 220))
            for step in range(int((w if long else w * 0.6) / 6)):
                ang += rng.normal(0, 0.35)
                if long:
                    ang = 0.8 * ang
                nx, ny = x + math.cos(ang) * 6, y + math.sin(ang) * 6
                d.line((x, y, nx, ny), fill=255, width=width)
                if rng.random() < 0.05:                 # branch
                    bx, by, ba = nx, ny, ang + rng.choice([-1, 1]) * (0.6 + rng.random())
                    for _ in range(int(20 + 40 * rng.random())):
                        ba += rng.normal(0, 0.4)
                        bnx, bny = bx + math.cos(ba) * 5, by + math.sin(ba) * 5
                        d.line((bx, by, bnx, bny), fill=200, width=max(1, width - 1))
                        bx, by = bnx, bny
                x, y = nx, ny
    m = mask_from_draw(w, h, draw)
    edge = blur(m, 3) * 0.55                            # chipped, dusty border
    a = np.maximum(m, edge * 0.6)
    col = np.stack([0.11 + 0.05 * edge, 0.10 + 0.05 * edge, 0.09 + 0.04 * edge], -1)
    hgt = -blur(m, 1.5)
    return rgba(col, a * 0.92), normal_from_height(hgt, 6.0), None


def oil(rng, w, h):
    n = fbm(rng, h, w, 5, 3)
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
    blob = smooth(1.0 - r + (n - 0.5) * 0.9, 0.25, 0.55)
    core = smooth(1.0 - r + (n - 0.5) * 0.6, 0.45, 0.8)
    col = np.stack([0.05 + 0.02 * n, 0.05 + 0.02 * n, 0.055 + 0.03 * n], -1)
    a = blob * (0.45 + 0.4 * core)
    orm = np.stack([np.ones_like(a), 0.25 + 0.35 * (1 - core), np.zeros_like(a)], -1)   # oily = glossier
    return rgba(col, a), None, (orm * 255).astype(np.uint8)


def puddle(rng, w, h):
    n = fbm(rng, h, w, 5, 3)
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
    m = smooth(1.0 - r + (n - 0.5) * 1.1, 0.30, 0.42)
    col = np.full((h, w, 3), 0.06, np.float32)
    orm = np.stack([np.ones_like(m), 0.03 + 0.1 * (1 - m), np.zeros_like(m)], -1)          # mirror-wet
    return rgba(col, m * 0.55), None, (orm * 255).astype(np.uint8)


def manhole(rng, w, h, text="HOLLOW CITY  -  SEWER  -  "):
    yy, xx = np.mgrid[0:h, 0:w]
    cx, cy = w / 2, h / 2
    r = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / (w / 2)
    ang = np.arctan2(yy - cy, xx - cx)
    disc = (r < 0.97).astype(np.float32)
    rim = ((r > 0.88) & (r < 0.97)).astype(np.float32)
    ring2 = ((r > 0.62) & (r < 0.68)).astype(np.float32)
    grid = ((((xx // (w / 18)) + (yy // (h / 18))) % 2) * (r < 0.6)).astype(np.float32)   # checker lugs
    ribs = ((np.abs(np.sin(ang * 8)) > 0.92) & (r > 0.68) & (r < 0.88)).astype(np.float32)
    hgt = 0.8 * rim + 0.6 * ring2 + 0.5 * grid + 0.6 * ribs
    # text around the ring (characters placed on the circle)
    tm = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(tm)
    f = font(int(w * 0.055))
    rad = w / 2 * 0.775
    for i, ch in enumerate(text):
        a = -math.pi / 2 + i * math.tau / len(text)
        ci = Image.new("L", (int(w * 0.08), int(w * 0.08)), 0)
        ImageDraw.Draw(ci).text((ci.width / 2, ci.height / 2), ch, fill=255, font=f, anchor="mm")
        ci = ci.rotate(-math.degrees(a) - 90, resample=Image.BILINEAR)
        tm.paste(ci, (int(cx + math.cos(a) * rad - ci.width / 2), int(cy + math.sin(a) * rad - ci.height / 2)), ci)
    tmask = np.asarray(tm, np.float32) / 255.0
    hgt = np.maximum(hgt, tmask * 0.7)
    rust = fbm(rng, h, w, 5, 4)
    base = 0.17 + 0.05 * rust
    col = np.stack([base + 0.05 * rust * (1 - hgt), base * 0.95, base * 0.88], -1)
    col = col + 0.06 * hgt[..., None]                      # worn, polished high points
    orm = np.stack([1 - 0.4 * (1 - hgt) * disc, 0.62 - 0.25 * hgt, 0.55 + 0.3 * hgt], -1)
    return rgba(col, disc), normal_from_height(blur(hgt, 1.0), 3.0), (np.clip(orm, 0, 1) * 255).astype(np.uint8)


def drain(rng, w, h):
    yy, xx = np.mgrid[0:h, 0:w]
    frame = ((xx > w * 0.03) & (xx < w * 0.97) & (yy > h * 0.06) & (yy < h * 0.94)).astype(np.float32)
    slot = ((((xx / (w / 14)) % 1.0) > 0.35) & (yy > h * 0.2) & (yy < h * 0.8) & (xx > w * 0.08) & (xx < w * 0.92)).astype(np.float32)
    hgt = frame * (1 - slot)
    rust = fbm(rng, h, w, 4, 4)
    col = np.stack([0.16 + 0.07 * rust, 0.15 + 0.03 * rust, 0.14 + 0.01 * rust], -1) * (1 - 0.85 * slot[..., None])
    orm = np.stack([1 - 0.7 * slot, 0.6 * np.ones_like(slot), 0.6 * (1 - slot)], -1)
    return rgba(col, frame), normal_from_height(blur(hgt, 1.0), 5.0), (orm * 255).astype(np.uint8)


def tire_marks(rng, w, h):
    def draw(d):
        for lane in (0.33, 0.67):
            pts = []
            for i in range(60):
                t = i / 59
                x = w * (0.04 + 0.92 * t)
                y = h * (lane + 0.18 * math.sin(t * 2.2 + 0.4) * t)
                pts.append((x, y))
            d.line(pts, fill=255, width=int(h * 0.09), joint="curve")
    m = mask_from_draw(w, h, draw)
    n = fbm(rng, h, w, 5, 6)
    yy, xx = np.mgrid[0:h, 0:w]
    fade = smooth(xx / w, 0.0, 0.25) * (0.55 + 0.45 * (xx / w))
    a = blur(m, 2) * (0.35 + 0.65 * n) * fade
    col = np.full((h, w, 3), 0.035, np.float32)
    return rgba(col, a * 0.85), None, None


def _warp(m, size, shear, ph):
    """Hand-styled distortion: slant (shear) + slow waves, per-row/column shifts (same params for
    fill and outline, or they drift apart)."""
    h, w = m.shape
    out = np.empty_like(m)
    for y in range(h):
        dx = int(shear * (h / 2 - y) + size * 0.10 * np.sin(y / (size * 0.9) + ph))
        out[y] = np.roll(m[y], dx)
    res = np.empty_like(out)
    for x in range(w):
        dy = int(size * 0.08 * np.sin(x / (size * 1.3) + ph * 0.7))
        res[:, x] = np.roll(out[:, x], dy)
    return res


def graffiti(rng, w, h, words, fill=(0.85, 0.12, 0.16), outline=(0.05, 0.05, 0.06), shine=(0.95, 0.95, 0.9)):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    size = int(h * 0.62 / max(1, len(words)))
    f = font(size)
    while max(d.textlength(t, font=f) for t in words) > w * 0.86 and size > 10:
        size -= 4
        f = font(size)
    lh = size * 1.05
    y0 = h / 2 - lh * (len(words) - 1) / 2
    mask_fill = Image.new("L", (w, h), 0)
    mask_out = Image.new("L", (w, h), 0)
    df, do = ImageDraw.Draw(mask_fill), ImageDraw.Draw(mask_out)
    for i, t in enumerate(words):
        y = y0 + i * lh
        # hand-styled: per-letter jitter + rotation, like a fast spray tag
        x = w / 2 - d.textlength(t, font=f) / 2
        for ch in t:
            cw = d.textlength(ch, font=f)
            dy = rng.normal(0, size * 0.06)
            do.text((x + cw / 2, y + dy), ch, font=f, anchor="mm", fill=255, stroke_width=max(3, size // 9), stroke_fill=255)
            df.text((x + cw / 2, y + dy), ch, font=f, anchor="mm", fill=255)
            x += cw * 0.94
    shear, ph = 0.22 + 0.1 * rng.random(), rng.random() * 6.28
    fm = _warp(np.asarray(mask_fill, np.float32) / 255.0, size, shear, ph)
    om = _warp(np.asarray(mask_out, np.float32) / 255.0, size, shear, ph)
    # throw-up style: a second, lighter outer outline around the dark one
    om2 = np.clip(blur(om, max(2, size // 14)) * 3.0, 0, 1)
    # drips under the outline
    dr = Image.new("L", (w, h), 0)
    ddr = ImageDraw.Draw(dr)
    ys, xs = np.nonzero(om > 0.5)
    if len(xs):
        for _ in range(int(w / 40)):
            k = rng.integers(len(xs))
            x, y = xs[k], ys[k]
            ddr.line((x, y, x, y + rng.integers(int(h * 0.05), int(h * 0.25))), fill=200, width=max(2, size // 18))
    dm = np.asarray(dr, np.float32) / 255.0
    over = blur(om, size * 0.12) * 0.35                                     # overspray halo
    grad = np.linspace(1.0, 0.75, h, dtype=np.float32)[:, None]
    n = fbm(rng, h, w, 4, 8)
    col = np.zeros((h, w, 3), np.float32)
    for c in range(3):
        col[..., c] = outline[c] * (1 - fm) + fill[c] * fm * grad * (0.85 + 0.3 * n)
    hl = blur(fm, 1.0) * (1 - blur(fm, 4.0) * 0.0)
    ring = np.clip(om2 - om, 0, 1)
    for c in range(3):
        col[..., c] = col[..., c] * (1 - ring) + shine[c] * ring
    a = np.clip(np.maximum(np.maximum(np.maximum(om, om2), dm * 0.9), over), 0, 1)
    a = a * (0.80 + 0.2 * n)                                                # spray on rough wall
    _ = hl, shine
    return rgba(col, a), None, None


def grime(rng, w, h):
    n = fbm(rng, h, w, 6, 3)
    streak_x = fbm(rng, 1, w, 5, 12)[0]
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    top = smooth(1.0 - yy, 0.15, 1.0)                                       # dirt runs down from the top
    streaks = smooth(streak_x[None, :] * (1 - yy * 0.6), 0.45, 0.85)
    bottom = smooth(yy, 0.75, 1.0) * 0.7                                    # splash at the foot
    a = np.clip((top * 0.45 + streaks * 0.55 * top + bottom) * (0.55 + 0.45 * n), 0, 1)
    col = np.stack([0.13 + 0.05 * n, 0.12 + 0.04 * n, 0.10 + 0.03 * n], -1)
    orm = np.stack([1 - 0.5 * a, 0.92 * np.ones_like(a), np.zeros_like(a)], -1)
    return rgba(col, a * 0.75), None, (orm * 255).astype(np.uint8)


def asphalt_patch(rng, w, h):
    """A repaired square of tarmac: fresh, slightly darker asphalt with a ragged tar seam."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    n = fbm(rng, h, w, 5, 4)                       # large blotches
    grain = fbm(rng, h, w, 3, 26)                  # aggregate speckle
    px, py = (xx / w - 0.5) * 2.0, (yy / h - 0.5) * 2.0
    wob = 1.0 + 0.22 * (n - 0.5)                   # ragged outline
    d = np.maximum(np.abs(px) / (0.88 * wob), np.abs(py) / (0.80 * wob))
    m = smooth(1.0 - d, 0.0, 0.10)                # soft, chipped border
    inner = smooth(m, 0.55, 0.88)                  # fresh surface (seam = the border band)
    seam = m * (1.0 - inner)                       # black tar seal around the repair
    base = 0.085 + 0.045 * n + 0.05 * (grain - 0.5)
    col = np.stack([base, base * 0.99, base * 1.04], -1)
    col = col * (1.0 - seam[..., None]) + np.array([0.035, 0.035, 0.038]) * seam[..., None]
    hgt = 0.45 * inner - 0.55 * seam + 0.05 * (grain - 0.5)
    orm = np.stack([np.ones_like(m), 0.86 - 0.12 * inner + 0.10 * seam, np.zeros_like(m)], -1)
    return rgba(col, m * 0.95), normal_from_height(blur(hgt, 1.0), 4.0), (np.clip(orm, 0, 1) * 255).astype(np.uint8)


def tar_seam(rng, w, h):
    """A long, glossy black tar seam over a patched crack line."""
    phase = rng.random() * 6.28
    def draw(d):
        pts = []
        for i in range(90):
            t = i / 89
            x = w * (0.015 + 0.97 * t)
            y = h * (0.5 + 0.16 * math.sin(t * 4.3 + phase) + 0.05 * math.sin(t * 11.0 + phase * 2.0))
            pts.append((x, y))
        d.line(pts, fill=255, width=int(h * 0.46), joint="curve")
        for _ in range(int(w / 90)):                # squeezed-out tar blobs
            x = rng.random() * w
            y = h * (0.5 + 0.16 * math.sin(x / w * 4.3 + phase))
            r = h * rng.uniform(0.18, 0.34)
            d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    m = mask_from_draw(w, h, draw)
    n = fbm(rng, h, w, 4, 8)
    core = smooth(m, 0.35, 0.85)
    a = blur(m, 1.2) * (0.72 + 0.28 * n)
    col = np.stack([0.030 + 0.012 * n, 0.029 + 0.011 * n, 0.033 + 0.012 * n], -1)
    orm = np.stack([np.ones_like(a), 0.30 + 0.35 * (1.0 - core), np.zeros_like(a)], -1)   # wet-looking tar
    return rgba(col, a * 0.94), None, (np.clip(orm, 0, 1) * 255).astype(np.uint8)


def water_streak(rng, w, h):
    """Dirt and rust runs down the facade below a sill / window ledge."""
    n = fbm(rng, h, w, 5, 6)
    streak = fbm(rng, 1, w, 4, 18)[0]              # per-column strength
    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    top = smooth(1.0 - yy, 0.0, 0.22)              # strongest right under the ledge
    runs = smooth(streak[None, :] * (1.0 - 0.80 * yy), 0.40, 0.85)
    a = np.clip(top * (0.30 + 0.70 * runs) * (0.55 + 0.45 * n), 0, 1)
    rust = top * smooth(streak[None, :], 0.55, 0.9)
    col = np.stack([0.105 + 0.035 * n + 0.10 * rust, 0.090 + 0.030 * n + 0.05 * rust,
                    0.078 + 0.025 * n + 0.02 * rust], -1)
    orm = np.stack([1.0 - 0.45 * a, 0.90 * np.ones_like(a), np.zeros_like(a)], -1)
    return rgba(col, a * 0.80), None, (np.clip(orm, 0, 1) * 255).astype(np.uint8)


def paint_peel(rng, w, h):
    """Flaking paint: islands of bare substrate with curled, lifted edges."""
    n = fbm(rng, h, w, 5, 5)
    m = smooth(n, 0.47, 0.60)                     # flake islands
    edge = np.clip(blur(m, 1.5) - blur(m, 5.0), 0, 1)   # lifted rim
    paint = np.stack([0.30 + 0.05 * n, 0.33 + 0.05 * n, 0.31 + 0.04 * n], -1)   # old paint
    base = np.stack([0.34 + 0.08 * n, 0.31 + 0.07 * n, 0.27 + 0.06 * n], -1)    # concrete under it
    col = paint * (1.0 - m[..., None]) + base * m[..., None]
    col = col * (1.0 - edge[..., None]) + np.array([0.52, 0.50, 0.47]) * edge[..., None]
    hgt = 0.35 * m + 0.65 * edge
    orm = np.stack([1.0 - 0.30 * edge, 0.72 + 0.18 * m, np.zeros_like(m)], -1)
    return rgba(col, np.clip(m + edge * 0.9, 0, 1) * 0.92), normal_from_height(blur(hgt, 1.0), 5.0), (np.clip(orm, 0, 1) * 255).astype(np.uint8)


def gum(rng, w, h):
    """A flattened chewing-gum blob trodden into the pavement."""
    n = fbm(rng, h, w, 4, 5)
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.sqrt(((xx - w / 2) / (w / 2)) ** 2 + ((yy - h / 2) / (h / 2)) ** 2)
    m = smooth(1.0 - r + (n - 0.5) * 1.0, 0.30, 0.52)
    col = np.stack([0.46 + 0.14 * n, 0.42 + 0.12 * n, 0.37 + 0.10 * n], -1)
    orm = np.stack([np.ones_like(m), 0.38 + 0.22 * (1.0 - m), np.zeros_like(m)], -1)   # slightly glossy
    return rgba(col, m * 0.85), None, (np.clip(orm, 0, 1) * 255).astype(np.uint8)


def leaf_litter(rng, w, h):
    """Dry leaves and twigs collected along the gutter / under a wall."""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(64):
        cx, cy = rng.random() * w, rng.random() * h
        ln = w * rng.uniform(0.035, 0.085)
        wd = ln * rng.uniform(0.35, 0.6)
        ang = rng.random() * math.tau
        col = [(122, 84, 38), (146, 104, 48), (96, 62, 30), (168, 126, 62), (78, 54, 28)][rng.integers(5)]
        c = tuple(int(v) for v in col) + (255,)
        leaf = Image.new("RGBA", (int(ln * 2), int(ln * 2)), (0, 0, 0, 0))
        ImageDraw.Draw(leaf).ellipse((ln * 0.5, ln * 0.5, ln * 1.5, ln * 0.5 + wd), fill=c)
        leaf = leaf.rotate(-math.degrees(ang), resample=Image.BILINEAR)
        im.alpha_composite(leaf, (int(cx - leaf.width / 2), int(cy - leaf.height / 2)))
    for _ in range(7):                              # twigs
        x, y = rng.random() * w, rng.random() * h
        a = rng.random() * math.tau
        ln = w * rng.uniform(0.08, 0.18)
        d.line((x, y, x + math.cos(a) * ln, y + math.sin(a) * ln), fill=(62, 46, 28, 255), width=max(1, int(w / 180)))
    a = np.asarray(im, np.float32)[..., 3] / 255.0
    col = np.asarray(im, np.float32)[..., :3] / 255.0
    col = col * a[..., None] + np.array([0.10, 0.09, 0.075]) * (1.0 - a[..., None])
    return rgba(col, np.clip(a + blur(a, 5) * 0.25, 0, 1)), None, None


def curb_grime(rng, w, h):
    """The dirty gutter line along a kerb: tyre polish, dust and tar spots.
    The band sits on the top edge of the image, so it runs along the kerb."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    n = fbm(rng, h, w, 5, 5)
    edge = 0.30 + 0.22 * n                        # ragged lower boundary of the band
    band = smooth(1.0 - yy / h / edge, 0.0, 0.35)
    spots = smooth(fbm(rng, h, w, 4, 14), 0.62, 0.82) * band
    a = np.clip(band * (0.55 + 0.45 * n) + spots * 0.6, 0, 1)
    col = np.stack([0.085 + 0.045 * n, 0.080 + 0.040 * n, 0.072 + 0.035 * n], -1)
    col = col * (1.0 - spots[..., None]) + np.array([0.03, 0.03, 0.032]) * spots[..., None]
    orm = np.stack([1.0 - 0.35 * a, 0.88 - 0.22 * spots, np.zeros_like(a)], -1)
    return rgba(col, a * 0.80), None, (np.clip(orm, 0, 1) * 255).astype(np.uint8)


def stencil(rng, w, h, text="SLOW"):
    """A worn road stencil: paint eaten by traffic, letters stacked along the lane."""
    tw, th = h, w                                   # draw wide, then rotate into the canvas
    tm = Image.new("L", (tw, th), 0)
    d = ImageDraw.Draw(tm)
    size = int(th * 0.62)
    f = font(size)
    while max(d.textlength(t, font=f) for t in [text]) > tw * 0.84 and size > 10:
        size -= 4
        f = font(size)
    d.text((tw / 2, th / 2), text, font=f, fill=255, anchor="mm")
    tm = tm.rotate(90, expand=True)
    if tm.size != (w, h):
        tm = tm.resize((w, h))
    m = np.asarray(tm, np.float32) / 255.0
    n = fbm(rng, h, w, 5, 10)
    wear = smooth(fbm(rng, h, w, 4, 9), 0.30, 0.62)   # traffic eats the paint
    a = m * np.clip(0.35 + 0.75 * (1.0 - wear), 0, 1) * (0.75 + 0.25 * n)
    col = np.stack([0.72 + 0.12 * n, 0.71 + 0.12 * n, 0.66 + 0.11 * n], -1)
    orm = np.stack([np.ones_like(a), 0.80 * np.ones_like(a), np.zeros_like(a)], -1)
    return rgba(col, a * 0.85), None, (np.clip(orm, 0, 1) * 255).astype(np.uint8)


def sticker(rng, w, h, words=("HOLLOW", "CITY")):
    """A pasted sticker / flyer on a pole or a door (fictional band names)."""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((w * 0.06, h * 0.05, w * 0.94, h * 0.95), radius=int(w * 0.06), fill=(238, 232, 214, 255))
    d.rectangle((w * 0.06, h * 0.05, w * 0.94, h * 0.34), fill=(28, 28, 34, 255))
    f = font(int(h * 0.13))
    d.text((w / 2, h * 0.19), words[0], font=f, fill=(236, 226, 96, 255), anchor="mm")
    f2 = font(int(h * 0.16))
    d.text((w / 2, h * 0.62), words[1], font=f2, fill=(34, 32, 38, 255), anchor="mm")
    for i in range(3):                              # rough print lines under the name
        y = h * (0.76 + 0.06 * i)
        d.line((w * 0.20, y, w * 0.80, y), fill=(90, 86, 92, 255), width=max(1, int(h / 90)))
    a = np.asarray(im, np.float32)[..., 3] / 255.0
    col = np.asarray(im, np.float32)[..., :3] / 255.0
    n = fbm(rng, h, w, 4, 8)
    a = a * np.clip(0.55 + 0.55 * n, 0, 1)          # sun-bleached, torn edges
    return rgba(col, a), None, None


def trash(rng, w, h):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(38):
        cx, cy = rng.random() * w, rng.random() * h
        s = w * (0.015 + 0.05 * rng.random())
        kind = rng.random()
        if kind < 0.45:          # paper scraps
            c = tuple(int(v) for v in rng.integers(170, 235, 3)) + (255,)
            pts = [(cx + s * math.cos(a + rng.normal(0, 0.3)), cy + s * 0.7 * math.sin(a + rng.normal(0, 0.3)))
                   for a in np.linspace(0, math.tau, 5)[:-1] + rng.random() * 3]
            d.polygon(pts, fill=c)
        elif kind < 0.7:         # cups / cans (flattened)
            c = [(196, 32, 38, 255), (40, 70, 160, 255), (230, 230, 225, 255), (60, 140, 70, 255)][rng.integers(4)]
            d.ellipse((cx - s * 0.5, cy - s * 0.3, cx + s * 0.5, cy + s * 0.3), fill=c)
        else:                    # leaves / dirt
            c = (int(80 + 40 * rng.random()), int(60 + 30 * rng.random()), 30, 255)
            d.ellipse((cx - s * 0.3, cy - s * 0.15, cx + s * 0.3, cy + s * 0.15), fill=c)
    a = np.asarray(im, np.float32)[..., 3] / 255.0
    col = np.asarray(im, np.float32)[..., :3] / 255.0
    dirt = blur(a, 6) * 0.35
    shade = np.clip(a + dirt, 0, 1)
    col = col * a[..., None] + np.array([0.09, 0.08, 0.07]) * (1 - a[..., None])
    return rgba(col, shade), None, None


# id: (recipe, size_m (x, z), projection depth m, pixels (w, h), kind, args)
DECALS = {
    "DC_LA_Crack_01":         (crack, (2.0, 2.0), 0.12, (512, 512), "ground", {}),
    "DC_LA_Crack_02":         (crack, (3.0, 1.0), 0.12, (768, 256), "ground", {"long": True}),
    "DC_LA_OilStain_01":      (oil, (1.6, 1.6), 0.12, (512, 512), "ground", {}),
    "DC_LA_OilStain_02":      (oil, (2.6, 1.3), 0.12, (512, 256), "ground", {}),
    "DC_LA_Puddle_01":        (puddle, (2.6, 1.8), 0.12, (512, 384), "ground", {}),
    "DC_LA_Manhole_01":       (manhole, (0.9, 0.9), 0.12, (512, 512), "ground", {}),
    "DC_LA_Drain_01":         (drain, (0.9, 0.36), 0.12, (512, 192), "ground", {}),
    "DC_LA_TireMarks_01":     (tire_marks, (6.0, 2.0), 0.12, (1024, 340), "ground", {}),
    "DC_LA_Trash_01":         (trash, (2.0, 2.0), 0.12, (512, 512), "ground", {}),
    "DC_LA_Graffiti_01":      (graffiti, (3.2, 1.3), 0.3, (1024, 416), "wall", {"words": ["EAST", "HOLLOW"], "fill": (0.95, 0.62, 0.10)}),
    "DC_LA_Graffiti_02":      (graffiti, (2.4, 1.0), 0.3, (1024, 426), "wall", {"words": ["CUERVOS"], "fill": (0.08, 0.08, 0.09), "outline": (0.86, 0.86, 0.84)}),
    "DC_NY_Graffiti_01":      (graffiti, (3.0, 1.4), 0.3, (1024, 478), "wall", {"words": ["KINGS", "FLATBUSH"], "fill": (0.20, 0.45, 0.90)}),
    "DC_LA_Grime_01":         (grime, (4.0, 3.0), 0.3, (512, 384), "wall", {}),
    # --- New decals from T-LOOK-OWN-TEXTURES §3.4 (P2) ---
    "DC_LA_AsphaltPatch_01":  (asphalt_patch, (1.5, 1.5), 0.12, (512, 512), "ground", {}),
    "DC_LA_AsphaltPatch_02":  (asphalt_patch, (2.0, 1.0), 0.12, (1024, 512), "ground", {}),
    "DC_LA_TarSeam_01":       (tar_seam, (6.0, 0.4), 0.12, (1536, 128), "ground", {}),
    "DC_LA_WaterStreak_01":   (water_streak, (1.0, 3.0), 0.3, (256, 768), "wall", {}),
    "DC_LA_WaterStreak_02":   (water_streak, (0.6, 2.5), 0.3, (192, 768), "wall", {}),
    "DC_LA_PaintPeel_01":     (paint_peel, (1.5, 1.5), 0.15, (512, 512), "wall", {}),
    "DC_LA_Gum_01":           (gum, (0.3, 0.3), 0.08, (256, 256), "ground", {}),
    "DC_LA_LeafLitter_01":    (leaf_litter, (2.0, 2.0), 0.12, (512, 512), "ground", {}),
    "DC_LA_CurbGrime_01":     (curb_grime, (6.0, 0.3), 0.12, (1536, 96), "ground", {}),
    "DC_LA_Stencil_01":       (stencil, (2.5, 1.0), 0.12, (512, 1280), "ground", {"text": "SLOW"}),
    "DC_LA_Sticker_01":       (sticker, (0.4, 0.6), 0.15, (256, 384), "wall", {"words": ("HOLLOW", "CITY")}),
}


TSCN = """[gd_scene load_steps={steps} format=3]

{ext}
[node name="{id}" type="Decal"]
size = Vector3({sx}, {sy}, {sz})
{tex}albedo_mix = 1.0
normal_fade = 0.3
upper_fade = 0.15
lower_fade = 0.15
distance_fade_enabled = true
distance_fade_begin = 60.0
distance_fade_length = 15.0
metadata/uw_kind = "{kind}"
"""


def build_one(did, repo):
    fn, (sx, sz), depth, (pw, ph), kind, kw = DECALS[did]
    seed = sum(ord(c) * (i + 1) for i, c in enumerate(did)) % (2 ** 31)
    rng = np.random.default_rng(seed)
    alb, nrm, orm = fn(rng, pw, ph, **kw)
    out = os.path.join(repo, "Assets", "Decals", did)
    os.makedirs(out, exist_ok=True)
    maps = {"albedo": alb}
    if nrm is not None:
        maps["normal"] = nrm
    if orm is not None:
        maps["orm"] = orm
    for k, arr in maps.items():
        Image.fromarray(arr).save(os.path.join(out, f"{did}_{k}.png"), optimize=True)
    ext, tex = "", ""
    slots = {"albedo": "texture_albedo", "normal": "texture_normal", "orm": "texture_orm"}
    for i, k in enumerate(maps):
        ext += f'[ext_resource type="Texture2D" path="res://Assets/Decals/{did}/{did}_{k}.png" id="{i + 1}"]\n'
        tex += f'{slots[k]} = ExtResource("{i + 1}")\n'
    scn = os.path.join(repo, "GodotProject", "Scenes", "Decals", f"{did}.tscn")
    os.makedirs(os.path.dirname(scn), exist_ok=True)
    with open(scn, "w") as fh:
        fh.write(TSCN.format(steps=len(maps) + 1, ext=ext, id=did, sx=sx, sy=depth, sz=sz, tex=tex, kind=kind))
    alpha = alb[..., 3].astype(np.float32) / 255.0
    return {"id": did, "size_m": [sx, sz], "depth_m": depth, "px": [pw, ph], "kind": kind, "maps": list(maps),
            "coverage": round(float((alpha > 0.05).mean()), 3), "px_per_m": round(pw / sx, 1)}


def build_all(repo=REPO, only=None):
    ids = list(DECALS) if not only else [s.strip() for s in only.split(",")]
    bad = [i for i in ids if i not in DECALS]
    if bad:
        raise SystemExit(f"[DECALS] unknown id(s) {bad}; known: {sorted(DECALS)}")
    man = []
    for did in ids:
        info = build_one(did, repo)
        man.append(info)
        print(f"[DECALS] {did}: {info['px']} px, {info['size_m']} m, maps {info['maps']}, coverage {info['coverage']}")
    mp = os.path.join(repo, "Assets", "Decals", "decals.manifest.json")
    old = json.load(open(mp)) if os.path.isfile(mp) else {"decals": []}
    keep = [d for d in old.get("decals", []) if d["id"] not in ids]
    json.dump({"generator": "Tools/uwp build-decals", "decals": sorted(keep + man, key=lambda d: d["id"])},
              open(mp, "w"), indent=2)
    return man


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=REPO)
    ap.add_argument("--only", default=None)
    a = ap.parse_args(sys.argv[1:])
    build_all(a.repo, a.only)
