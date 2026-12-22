#!/usr/bin/env python3
"""T-LOOK-07: no shipped GLB may carry a flat stand-in where a scanned surface belongs.

Root cause it guards: the v0 LA kit built `_ph_mat` from the local CC0 cache and silently fell
back to a 0.5-grey 512 px texture when a scan was missing. ShopStucco, GarageM01 and the Awning
(300+ placements in the open world) shipped that way for two weeks; nobody saw it in a log.
The builders now fail closed (pbr_textures.require_polyhaven_maps); this test reads every
exported GLB and fails when a material named after a scanned surface has a constant albedo.

Known debt is an explicit ratchet list: it may only shrink. A new flat scan material fails.
Negative control: UW_TEXDETAIL_SABOTAGE=1 flattens one good scan in memory -> exit 1.
"""
from __future__ import annotations

import glob
import io
import json
import os
import re
import struct
import sys

import numpy as np
from PIL import Image

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SCAN = re.compile(r"stucco|brick|plaster|concrete|asphalt|wood|plank|bark|canvas|leather|denim|"
                  r"fabric|floor|gravel|roof|tile|wall", re.I)
FLAT_STD = 0.004          # max per-channel std of a 64 px thumbnail; real scans measure > 0.02
# Ratchet (2026-12-21): flat scan materials that still ship. Fix = rebuild with the cache present.
# Canvas (Bodega, Tenement, Duffel, Vest_Heavy) fixed 2026-12-21: fabric_pattern_07 had no Diffuse map.
# The TS_LA_* trim sheets are not placed anywhere yet; rebuild them with `uwp build-trims` before use.
KNOWN_FLAT = {
    ("TS_LA_Asphalt", "M_Trim_Asphalt"),
    ("TS_LA_Brick", "M_Trim_Brick"),
    ("TS_LA_Stucco", "M_Trim_Stucco"),
}
SABOTAGE_TARGET = ("SM_LA_Bldg_ShopStucco", "M_Prop_StuccoSand")


def check(condition: bool, message: str) -> bool:
    print(f"[TEST][{'PASS' if condition else 'FAIL'}] {message}")
    return condition


def read_glb(path):
    data = open(path, "rb").read()
    magic, _version, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF":
        raise ValueError(f"{path}: not a GLB")
    off, doc, binary = 12, None, b""
    while off < length:
        clen, ctype = struct.unpack_from("<II", data, off)
        off += 8
        chunk = data[off:off + clen]
        off += clen
        if ctype == 0x4E4F534A:
            doc = json.loads(chunk)
        elif ctype == 0x004E4942:
            binary = chunk
    return doc, binary


def albedo_std(doc, binary, image_index, cache):
    if image_index in cache:
        return cache[image_index]
    img = doc["images"][image_index]
    if "bufferView" not in img:
        cache[image_index] = None
        return None
    view = doc["bufferViews"][img["bufferView"]]
    start = view.get("byteOffset", 0)
    im = Image.open(io.BytesIO(binary[start:start + view["byteLength"]]))
    im.draft("RGB", (64, 64))
    im = im.convert("RGB")
    im.thumbnail((64, 64))
    std = float((np.asarray(im, dtype=np.float32) / 255.0).std(axis=(0, 1)).max())
    cache[image_index] = std
    return std


def scan(sabotage: bool):
    flat, measured = set(), 0
    for path in sorted(glob.glob(os.path.join(REPO, "Assets", "**", "*.glb"), recursive=True)):
        asset = os.path.splitext(os.path.basename(path))[0]
        doc, binary = read_glb(path)
        cache = {}
        for mat in doc.get("materials", []):
            name = mat.get("name", "")
            tex = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
            if not SCAN.search(name) or tex is None:
                continue
            source = doc["textures"][tex["index"]].get("source")
            std = None if source is None else albedo_std(doc, binary, source, cache)
            if std is None:
                continue
            measured += 1
            if sabotage and (asset, name) == SABOTAGE_TARGET:
                std = 0.0
            if std < FLAT_STD:
                flat.add((asset, name))
    return flat, measured


def main() -> int:
    sabotage = os.environ.get("UW_TEXDETAIL_SABOTAGE") == "1"
    flat, measured = scan(sabotage)
    ok = check(measured >= 70, f"scanned-surface materials measured in exported GLBs: {measured} (>= 70)")
    new = sorted(flat - KNOWN_FLAT)
    ok &= check(not new, f"no new flat stand-in on a scanned surface (new: {new})")
    fixed = sorted(KNOWN_FLAT - flat)
    ok &= check(not fixed, f"ratchet list is current - shrink KNOWN_FLAT when fixed (now detailed: {fixed})")
    for target in (("SM_LA_Bldg_ShopStucco", "M_Prop_StuccoSand"), ("SM_LA_Bldg_GarageM01", "M_Prop_StuccoCream")):
        ok &= check(target not in flat, f"{target[0]} {target[1]} carries a real scan (T-LOOK-07)")
    print(f"UWP TEXTURE DETAIL: {'PASS' if ok else 'FAIL'} ({measured} measured, {len(flat)} flat, {len(KNOWN_FLAT)} known)")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
