#!/usr/bin/env python3
"""T-UI-06 - turns captures of the game into the painted pictures of the loading screen.

    <venv>/bin/python Tools/underworld_pipeline/ui/loading_stills.py <captures dir> [<out dir>]

In:  LA_1.png ... NY_4.png from GodotProject/Tests/tools/capture_stills.gd.  Out: Assets/UI/Loading/*.jpg
What it does: a Kuwahara brush (every spot takes the colour of its calmest neighbourhood, edges stay hard), colours in
steps, ink where shapes meet, a grade per city, a little paper. Own pictures, own filter: nothing to license.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = Path(__file__).resolve().parents[3]
SIZE = (1920, 1080)
GRADE = {  # shadows, middle, lights (sRGB 0..1): what the light of the city does to every colour
    "LA": ((0.13, 0.07, 0.16), (0.78, 0.42, 0.33), (1.0, 0.88, 0.66)),
    "NY": ((0.05, 0.08, 0.15), (0.36, 0.45, 0.55), (0.97, 0.91, 0.80)),
}


def brush(img, r):
    """Kuwahara filter: mean of the calmest of four quarters around every pixel."""
    lum = img @ np.array([0.299, 0.587, 0.114], np.float32)
    n = r + 1
    best, out = None, None
    mean = ndi.uniform_filter(img, (n, n, 1), mode="nearest")
    m1 = ndi.uniform_filter(lum, n, mode="nearest")
    var = ndi.uniform_filter(lum * lum, n, mode="nearest") - m1 * m1
    h = n // 2
    for dy, dx in ((-h, -h), (-h, h), (h, -h), (h, h)):
        v = ndi.shift(var, (dy, dx), order=0, mode="nearest")
        c = np.stack([ndi.shift(mean[..., k], (dy, dx), order=0, mode="nearest") for k in range(3)], -1)
        if best is None:
            best, out = v, c
        else:
            take = v < best
            best = np.where(take, v, best)
            out = np.where(take[..., None], c, out)
    return out


def ink(lum, thin=1.1, wide=1.9, gain=22.0, cut=0.010):
    """Dark lines on the dark side of an edge (difference of two blurs)."""
    d = ndi.gaussian_filter(lum, thin) - ndi.gaussian_filter(lum, wide)
    return np.clip(1.0 + gain * np.minimum(d + cut, 0.0), 0.0, 1.0)


def fine(shape, path):
    """1 on faces (positions written by the capture), falling off to 0 below the shoulders."""
    m = np.zeros(shape, np.float32)
    notes = path.with_suffix(".json")
    if not notes.exists():
        return m
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]].astype(np.float32)
    for x, y, half in json.loads(notes.read_text()):
        r = max(half * shape[1], 8.0)
        d = np.hypot((xx - x * shape[1]) / r, (yy - y * shape[0]) / (r * 1.25))
        m = np.maximum(m, np.clip(1.6 - 0.6 * d, 0, 1))
    return m


def paint(path, city):
    img = Image.open(path).convert("RGB").resize(SIZE, Image.LANCZOS)
    a = np.asarray(img, np.float32) / 255.0
    lo, hi = np.percentile(a, 0.5), np.percentile(a, 99.6)
    a = np.clip((a - lo) / max(hi - lo, 1e-3), 0, 1)
    face = fine(a.shape[:2], path)[..., None]
    a = brush(brush(a, 6), 4) * (1 - face) + brush(a, 2) * face
    lum = a @ np.array([0.299, 0.587, 0.114], np.float32)
    steps = 9.0                                              # soft steps: flat fields with a short passage between them
    s = lum * steps
    f = s - np.floor(s)
    stepped = (np.floor(s) + np.clip((f - 0.5) * 3.0 + 0.5, 0, 1)) / steps
    a = a * ((stepped + 0.02) / (lum + 0.02))[..., None]
    grey = a @ np.array([0.299, 0.587, 0.114], np.float32)
    a = grey[..., None] + (a - grey[..., None]) * 1.28
    dark, mid, light = (np.array(c, np.float32) for c in GRADE[city])
    t = np.clip(grey, 0, 1)[..., None]
    tone = np.where(t < 0.5, dark + (mid - dark) * t * 2, mid + (light - mid) * (t - 0.5) * 2)
    a = a * 0.70 + tone * 0.30
    a = a * (0.25 + 0.75 * ink(ndi.gaussian_filter(lum, 0.6)))[..., None]
    rng = np.random.default_rng(7)
    paper = ndi.gaussian_filter(rng.standard_normal(SIZE[::-1]).astype(np.float32), 0.8)
    a = a * (1.0 + 0.03 * paper)[..., None]
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))


def main():
    src = Path(sys.argv[1])
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "Assets/UI/Loading"
    out.mkdir(parents=True, exist_ok=True)
    for p in sorted(src.glob("[LN][AY]_[1-9].png")):
        paint(p, p.stem[:2]).save(out / f"{p.stem}.jpg", quality=90, optimize=True)
        print(f"[STILLS] {out / p.stem}.jpg {(out / (p.stem + '.jpg')).stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
