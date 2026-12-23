"""Dressed characters (T-LOOK-08): checks the shipped GLB and the texture half, no Blender needed.

UW_WARDROBE_SABOTAGE=winding|skin|licence|labels|credits|black breaks one thing after loading; the test must then fail.
"""
import json
import os
from pathlib import Path
import struct
import sys
import unittest

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from underworld_pipeline import fetch_sources as FETCH  # noqa: E402
from underworld_pipeline.characters import wardrobe_maps as MAPS  # noqa: E402

SABOTAGE = os.getenv("UW_WARDROBE_SABOTAGE", "") if __debug__ else ""
DTYPE = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        raw = path.read_bytes()
        assert raw[:4] == b"glTF", f"{path} is no GLB (git lfs pull?)"
        n = struct.unpack_from("<I", raw, 12)[0]
        self.js, self.bin = json.loads(raw[20:20 + n]), raw[20 + n + 8:]

    def array(self, i):
        a = self.js["accessors"][i]
        v = self.js["bufferViews"][a["bufferView"]]
        t, w = np.dtype(DTYPE[a["componentType"]]), WIDTH[a["type"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", t.itemsize * w)
        buf = np.frombuffer(self.bin, np.uint8, count=step * (a["count"] - 1) + t.itemsize * w, offset=off)
        idx = np.arange(a["count"])[:, None] * step + np.arange(t.itemsize * w)[None]
        return buf[idx].reshape(-1).view(t).reshape(a["count"], w)

    def mesh(self, node):
        """-> positions, normals, triangles of all primitives of a node, by exact name."""
        nd = next(x for x in self.js["nodes"] if x.get("name") == node)
        P, N, T, base = [], [], [], 0
        for pr in self.js["meshes"][nd["mesh"]]["primitives"]:
            P.append(self.array(pr["attributes"]["POSITION"]))
            N.append(self.array(pr["attributes"]["NORMAL"]))
            T.append(self.array(pr["indices"]).reshape(-1, 3).astype(np.int64) + base)
            base += len(P[-1])
        return np.concatenate(P), np.concatenate(N), np.concatenate(T)


def outward_share(P, N, T):
    """Share of the area whose front side looks the way its shading normal says."""
    g = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    area = np.linalg.norm(g, axis=1)
    return float(area[(g * N[T].sum(axis=1)).sum(axis=1) > 0].sum() / area.sum())


class DressedJason(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.glb = Glb(ROOT / "Assets/Characters/SK_Jason/SK_Jason.glb")

    def test_hair_faces_the_light(self):
        # Cards wound the wrong way are lit from behind: the first version of the hair was pitch black.
        for part in ("Hair", "Beard"):
            for lod in ("", "_LOD1", "_LOD2"):
                P, N, T = self.glb.mesh(f"SK_Jason_{part}{lod}")
                if SABOTAGE == "winding":
                    T = T[:, ::-1]
                self.assertGreater(outward_share(P, N, T), 0.93, f"{part}{lod} cards show their back side")

    def test_hair_keeps_its_cover_in_the_lods(self):
        size = {}
        for lod in ("", "_LOD1", "_LOD2"):
            P, _, T = self.glb.mesh("SK_Jason_Hair" + lod)
            size[lod] = (np.ptp(P[np.unique(T)], axis=0), len(T))
        self.assertLess(size["_LOD2"][1], 0.25 * size[""][1])
        for lod in ("_LOD1", "_LOD2"):
            self.assertTrue(np.all(size[lod][0] > 0.90 * size[""][0]), f"hair{lod} lost its outline")

    def test_no_skin_under_the_trousers(self):
        P, _, T = self.glb.mesh("SK_Jason_Body")
        if SABOTAGE == "skin":
            P = np.concatenate((P, [[0.0, 0.8, 0.0], [0.02, 0.8, 0.0], [0.0, 0.82, 0.0]]))
            T = np.concatenate((T, [[len(P) - 3, len(P) - 2, len(P) - 1]]))
        y = P[T].mean(axis=1)[:, 1]
        self.assertEqual(int(((y > 0.30) & (y < 0.88)).sum()), 0, "skin left under the jeans pokes out when he runs")

    def test_contract(self):
        names = [m["name"] for m in self.glb.js["materials"]]
        self.assertLessEqual(len(names), 10, names)
        tris = sum(self.glb.js["accessors"][pr["indices"]]["count"] // 3
                   for nd in self.glb.js["nodes"] if "mesh" in nd and "_LOD" not in nd["name"]
                   for pr in self.glb.js["meshes"][nd["mesh"]]["primitives"])
        self.assertLessEqual(tris, 40000)


class EveryBody(unittest.TestCase):
    def test_no_black_holes_in_the_clothes(self):
        # T-CHAR-03: baked in one go, the lining's shadow (0) lay on the outside of suits, cargo trousers and boots.
        import io
        from PIL import Image
        seen = 0
        for path in sorted((ROOT / "Assets/Characters").glob("SK_*/SK_*.glb")):
            glb = Glb(path)
            for m in glb.js["materials"]:
                if "occlusionTexture" not in m or any(t in m["name"] for t in ("Skin", "Hair", "Beard", "Eye", "Brow", "Teeth", "Watch")):
                    continue
                img = glb.js["images"][glb.js["textures"][m["occlusionTexture"]["index"]]["source"]]
                v = glb.js["bufferViews"][img["bufferView"]]
                raw = glb.bin[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
                ao = np.asarray(Image.open(io.BytesIO(raw)).convert("RGB").resize((128, 128)))[..., 0] / 255.0
                if SABOTAGE == "black":
                    ao = ao * 0.4
                seen += 1
                self.assertLess(float((ao < 0.12).mean()), 0.01, f"{path.stem}: {m['name']} has black patches")
        self.assertGreater(seen, 60)


class Sources(unittest.TestCase):
    def test_every_garment_is_licensed_and_fetchable(self):
        table = (ROOT / "Docs/ASSET_LICENSES.md").read_text(encoding="utf-8")
        if SABOTAGE == "licence":
            table = table.replace("mindfront_male_trousers_1", "")
        credits = {g["asset"]: g for g in json.loads(
            (ROOT / "GodotProject/Data/credits_characters.json").read_text(encoding="utf-8"))["garments"]}
        if SABOTAGE == "credits":
            credits.pop("sys:hair/ponytail01")
        found = 0
        for spec in sorted((ROOT / "Config/Characters").glob("*.json")):
            data = json.loads(spec.read_text(encoding="utf-8"))
            for ref in [g["asset"] for g in data.get("wardrobe", [])] + [data.get("hair", {}).get("asset")]:
                if not ref:
                    continue
                found += 1
                self.assertIn(ref, credits, f"{spec.name}: {ref} is missing in the game's credits")
                self.assertTrue(credits[ref]["author"] and credits[ref]["licence"].startswith("CC"), ref)
                if ref.startswith("own:"):
                    d = ROOT / "Blender/Source/Characters/Wardrobe" / ref[4:]
                    self.assertTrue(list(d.glob("*.mhclo")), f"{spec.name}: {ref} is not in the repo")
                    continue
                item = ref.rsplit("/", 1)[-1]
                self.assertIn(f"`{item}`", table, f"{spec.name}: {item} is missing in ASSET_LICENSES.md")
                if not ref.startswith("sys:"):
                    self.assertIn("mh_packs/" + ref.split("/")[0], FETCH.MAKEHUMAN_PACKS)
        self.assertGreaterEqual(found, 80)


class Maps(unittest.TestCase):
    size = 128

    def setUp(self):
        rng = np.random.default_rng(3)
        self.mask = np.zeros((self.size, self.size), bool)
        self.mask[16:112, 16:112] = True
        self.cloth = np.clip(0.4 + 0.05 * rng.standard_normal((self.size, self.size, 1)), 0, 1).repeat(3, 2).astype(np.float32)
        self.cloth[~self.mask] = [1.0, 0.45, 0.0]                         # key colour of the packs

    def test_recolour_hits_the_target_and_ignores_the_key_colour(self):
        want = np.array([0.15, 0.17, 0.21])
        out = MAPS.recolour(self.cloth, self.mask, {"color": want.tolist()})
        got = MAPS.to_srgb(MAPS.to_linear(out)[self.mask].mean(axis=0))
        np.testing.assert_allclose(got, want, atol=0.012)

    def test_labels_are_gone(self):
        dirty = self.cloth.copy()
        dirty[60:70, 40:80] = 0.95
        box = [[40 / 128, 1 - 70 / 128, 80 / 128, 1 - 60 / 128]]
        out, _ = MAPS.paint_out(dirty, None, [] if SABOTAGE == "labels" else box, self.mask)
        self.assertLess(abs(float(out[60:70, 40:80].mean()) - float(self.cloth[self.mask].mean())), 0.03)

    def test_a_zone_off_the_garment_is_an_error(self):
        import tempfile
        from PIL import Image
        with tempfile.TemporaryDirectory() as d:
            f = os.path.join(d, "d.png")
            Image.fromarray((self.cloth[::-1] * 255).astype(np.uint8)).save(f)
            poly = [[(0.2, 0.2), (0.8, 0.2), (0.8, 0.8), (0.2, 0.8)]]
            MAPS.garment_maps({"diffuse": f}, poly, {"texture_size": 64})
            with self.assertRaises(MAPS.WardrobeError):
                MAPS.garment_maps({"diffuse": f}, poly, {"texture_size": 64, "zones": [{"box": [0, 0, 0.1, 0.1], "color": [0, 0, 0]}]})


if __name__ == "__main__":
    unittest.main()
