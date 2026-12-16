"""T-VEG-03 offline tiles. UW_PLANE_PBR_SABOTAGE=flat or seam must fail."""
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from underworld_pipeline.props import plane_materials as plane  # noqa: E402


class PlaneMaterialsTest(unittest.TestCase):
    def test_seeded_tiles(self):
        for generate in (plane.bark, plane.leaves):
            with self.subTest(tile=generate.__name__):
                first = generate(256)
                for data, repeated in zip(first, generate(256), strict=True):
                    self.assertTrue(np.isfinite(data).all())
                    self.assertGreaterEqual(data.min(), 0)
                    self.assertLessEqual(data.max(), 1)
                    np.testing.assert_array_equal(data, repeated)
                color, rough, packed = first
                self.assertEqual(color.shape, (256, 256, 3))
                self.assertEqual(packed.shape, color.shape)
                self.assertEqual(rough.shape, color.shape[:2])
                self.assertGreater(rough.std(), 0.02)

    def test_tile_edges(self):
        # Periodic samples are adjacent at the seam, not identical.
        for generate in (plane.bark, plane.leaves):
            color = generate(256)[0]
            for axis in (0, 1):
                with self.subTest(tile=generate.__name__, axis=axis):
                    edge = np.take(color, 0, axis) - np.take(color, -1, axis)
                    typical = np.abs(np.diff(color, axis=axis)).mean()
                    self.assertLess(np.abs(edge).mean(), 2.5 * typical)

    def test_tangent_normals(self):
        for generate in (plane.bark, plane.leaves):
            with self.subTest(tile=generate.__name__):
                normal = 2 * generate(256)[2] - 1
                np.testing.assert_allclose(np.linalg.norm(normal, axis=-1), 1, atol=1e-5)
                self.assertGreater(normal[..., 2].min(), 0)
                for axis in (0, 1):
                    self.assertGreater(normal[..., axis].std(), 0.01)

    def test_cutouts(self):
        color, rough, normal, mask = plane.leaves(512, with_mask=True)
        self.assertEqual(mask.shape, (512, 512))
        self.assertTrue(np.isin(mask, [0, 1]).all())
        self.assertTrue(0.45 < mask.mean() < 0.8)
        for actual, expected in zip((color, rough, normal), plane.leaves(512), strict=True):
            np.testing.assert_array_equal(actual, expected)


if __name__ == "__main__":
    unittest.main()
