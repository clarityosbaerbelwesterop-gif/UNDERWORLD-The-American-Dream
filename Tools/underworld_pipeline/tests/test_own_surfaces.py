#!/usr/bin/env python3
"""T-LOOK-09: the kit's own surface maps tile, stay in range, and no shipped kit material is black by accident.
Negative control: UW_SURFACE_SABOTAGE=linear stores the maps scene-linear as sRGB (the old fault) -> FAIL."""
from __future__ import annotations

import glob
import io
import json
import os
import struct
import sys

import numpy as np
from PIL import Image

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "Tools"))
from underworld_pipeline.props import own_surfaces as O  # noqa: E402

SABOTAGE = os.environ.get("UW_SURFACE_SABOTAGE", "") == "linear"
DARK_ON_PURPOSE = ("Glass", "Plastic", "Labels", "Ballistic", "Lens", "Polymer", "Screen")
failures = 0


def check(ok, msg):
    global failures
    print(f"[TEST][{'PASS' if ok else 'FAIL'}] {msg}")
    failures += 0 if ok else 1


def base_colours(glb):
    b = open(glb, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    bin_ = b[20 + n + 8:]
    for m in j.get("materials", []):
        tex = m.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        if not m["name"].startswith("M_Prop_") or tex is None:
            continue
        view = j["bufferViews"][j["images"][j["textures"][tex["index"]]["source"]]["bufferView"]]
        o = view.get("byteOffset", 0)
        yield m["name"], np.asarray(Image.open(io.BytesIO(bin_[o:o + view["byteLength"]])).convert("RGB").resize((32, 32)), np.float32).mean()


for name, (src, rgb, *_r) in O.OVERRIDES.items():
    if not src.startswith("gen:"):
        continue
    res = O.GENERATORS[src[4:]](256)
    d, r, n = res[:3]
    ok = d.shape == (256, 256, 3) and r.shape == (256, 256) and n.shape == (256, 256, 3) and all(np.isfinite(x).all() for x in res)
    seam = max(np.abs(d[0] - d[-1]).mean(), np.abs(d[:, 0] - d[:, -1]).mean())
    inner = max(np.abs(np.diff(d, axis=0)).mean(), np.abs(np.diff(d, axis=1)).mean())
    out = np.clip(d * np.array(rgb, np.float32), 0, 1)
    if SABOTAGE:
        out = out ** 2.4
    mean = float(out.mean() * 255)
    check(ok and seam < 6 * inner + 0.03 and r.min() >= 0 and r.max() <= 1.05, f"{name}: map is sound and tiles (seam {seam:.3f}, inside {inner:.3f})")
    check(0.72 < mean / (np.mean(rgb) * 255) < 1.2, f"{name}: shows the colour it is given ({mean:.0f} of {np.mean(rgb) * 255:.0f})")

black, seen = [], 0
for glb in sorted(glob.glob(os.path.join(REPO, "Assets", "Environment", "**", "*.glb"), recursive=True) + glob.glob(os.path.join(REPO, "Assets", "Props", "**", "*.glb"), recursive=True)):
    if open(glb, "rb").read(4) != b"glTF":
        continue                                            # LFS pointer
    for mat, mean in base_colours(glb):
        seen += 1
        if mean < 16 and not any(k in mat for k in DARK_ON_PURPOSE):
            black.append(f"{os.path.basename(glb)[:-4]}:{mat[7:]}={mean:.0f}")
check(not black, f"no kit material ships black ({seen} checked){': ' if black else ''}{', '.join(black[:12])}")
print(f"[TEST] RESULT: {'PASS' if failures == 0 else 'FAIL'} ({failures} failure(s))")
sys.exit(1 if failures else 0)
