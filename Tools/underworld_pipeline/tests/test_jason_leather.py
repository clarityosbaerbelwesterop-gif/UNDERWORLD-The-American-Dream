"""CPU-only regressions. UW_JASON_LEATHER_SABOTAGE=1 restores the glossy roughness."""
import json
import os
from pathlib import Path
import sys
import unittest

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'Tools'))
from underworld_pipeline.characters.jason_leather import jacket_maps


class JasonLeatherTest(unittest.TestCase):
    # A flat leather sample isolates grain from position masks and Cycles folds.
    vertices = np.array([[0, 0, 1], [0, 0, 1.6], [-0.69, 0, 1.5], [0.70, 0, 1.5]], np.float32)

    @classmethod
    def setUpClass(cls):
        spec = json.loads((ROOT / 'Config/Characters/SK_Jason.json').read_text())
        cls.size = spec['outfit']['jacket']['texture_size']
        cls.pos = np.full((cls.size, cls.size, 3), [0.14, -0.10, 1.32], np.float32)
        cls.d, cls.n, cls.orm = jacket_maps(cls.pos, cls.vertices)
        if __debug__ and os.getenv('UW_JASON_LEATHER_SABOTAGE') == '1':
            cls.orm[..., 1] -= 0.22  # corrupt the produced map before the regular assertions

    def test_map_contract(self):
        for a in (self.d, self.n, self.orm):
            self.assertEqual(a.shape, (self.size, self.size, 3))
            self.assertEqual(a.dtype, np.float32)
            self.assertTrue(np.all((0 <= a) & (a <= 1)))
        r, g, b = self.d.mean(axis=(0, 1), dtype=np.float64)
        self.assertTrue(0.13 < b < g < r < 0.31)
        self.assertTrue(0.007 < self.d[..., 1].std() < 0.029)
        self.assertGreater(self.orm[..., 0].min(), 0.88)
        self.assertFalse(self.orm[..., 2].any())

    def test_roughness(self):
        rough = self.orm[..., 1]
        self.assertTrue(0.57 < rough.mean() < 0.68, f'leather roughness={rough.mean():.3f}')
        self.assertTrue(0.50 <= rough.min() < rough.max() <= 0.74)
        self.assertGreater(rough.std(), 0.01)

    def test_fine_unit_normals(self):
        normal = self.n * 2 - 1
        np.testing.assert_allclose(np.linalg.norm(normal, axis=2), 1, atol=2e-6)
        xy = normal[..., :2]
        rms = np.sqrt((xy**2).sum(axis=2).mean())
        self.assertTrue(0.025 < rms < 0.07)
        self.assertGreater(normal[..., 2].min(), 0.98)
        # A coarsely embossed hide retains large slopes after 8x8 mip reduction.
        m = self.size // 8
        low = xy.reshape(m, 8, m, 8, 2).mean(axis=(1, 3))
        self.assertLess(np.sqrt((low**2).sum(axis=2).mean()), 0.2 * rms)

    def test_deterministic_seed_and_seams(self):
        p = self.pos[:256, :256]
        a = jacket_maps(p, self.vertices)
        b = jacket_maps(p, self.vertices)
        c = jacket_maps(p, self.vertices, seed=42)
        for first, second, other in zip(a, b, c):
            np.testing.assert_array_equal(first, second)
            self.assertFalse(np.array_equal(first, other))
            for axis in (0, 1):
                step = np.abs(np.diff(first, axis=axis)).mean()
                seam = np.abs(first.take(0, axis=axis) - first.take(-1, axis=axis)).mean()
                self.assertLess(seam, 1.4 * step)

    def test_wear_knit_zipper(self):
        p = self.pos[:256, :256].copy()
        plain, _, _ = jacket_maps(p, self.vertices)
        p[:64, :, 0] = 0.47  # elbow
        p[64:128, :, 0] = 0.073  # front zipper
        p[128:192, :, 0] = -0.67  # cuff
        p[192:, :, 2] = 1.02  # waistband
        d, _, orm = jacket_maps(p, self.vertices)
        delta = (d[:64] - plain[:64]).mean()
        self.assertTrue(0.008 < delta < 0.04)
        self.assertGreater(orm[64:128, :, 2].min(), 0.8)
        self.assertFalse(orm[128:, :, 2].any())
        self.assertGreater(orm[128:, :, 1].min(), 0.85)

    def test_cycles_folds_and_ao(self):
        p = self.pos[:256, :256]
        nrm = np.full((128, 128, 3), [0.6, 0.50, 0.99], np.float32)
        nrm[64:] = [1, 0.5, 0.51]  # grazing cage sample
        ao = np.full((128, 128), 0.4, np.float32)
        _, normal, orm = jacket_maps(p, self.vertices, nrm, ao)
        self.assertTrue(0.54 < normal[:120, :, 0].mean() < 0.57)
        self.assertTrue(0.58 < normal[132:, :, 0].mean() < 0.61)
        self.assertTrue(0.73 < orm[..., 0].mean() < 0.80)
        np.testing.assert_allclose(np.linalg.norm(normal * 2 - 1, axis=2), 1, atol=2e-6)


if __name__ == '__main__':
    unittest.main()
