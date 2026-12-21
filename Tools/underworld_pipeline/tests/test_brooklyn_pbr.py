"""CPU checks for the original bank and vehicle maps. UW_BROOKLYN_PBR_SABOTAGE=flat."""
from pathlib import Path
import sys
import unittest

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from underworld_pipeline.materials.brooklyn import surface
from underworld_pipeline.props.albedo import FACADE_ALBEDO_TARGETS


class BrooklynFinishes(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.maps = {key: surface(key, 256) for key in ('limestone', 'concrete', 'concrete_wall', 'roof_gravel',
                    'metal_dark', 'window_glass', 'lacquer', 'work_paint', 'rubber')}

    def test_channels(self):
        for key, (variation, normal, orm) in self.maps.items():
            for image in (variation, normal, orm):
                self.assertEqual(image.dtype, np.float32)
                self.assertEqual(image.shape, (256, 256, 3))
                self.assertTrue(np.all(np.isfinite(image)), key)
            self.assertTrue(np.all((orm >= 0) & (orm <= 1)), key)
            self.assertGreater(orm[..., 1].std(), .003, key)
            self.assertGreater(variation.std(), .003, key)

    def test_normals(self):
        for key, (_, normal, _) in self.maps.items():
            self.assertGreater(normal[..., 0].std(), .0002, key)
            self.assertTrue(np.all(normal[..., 2] > .9), key)
            np.testing.assert_allclose(np.linalg.norm(normal * 2 - 1, axis=2), 1., atol=1e-5)

    def test_facade(self):
        for key in ('limestone', 'roof_gravel', 'concrete_wall'):
            spec = FACADE_ALBEDO_TARGETS[key]
            colour = self.maps[key][0] * spec['srgb']
            mean = np.mean(((colour + .055) / 1.055) ** 2.4)
            self.assertTrue(spec['linear'][0] < mean < spec['linear'][1], (key, mean))
            self.assertTrue(self.maps[key][2][..., 0].min() < .95)
            self.assertEqual(self.maps[key][2][..., 2].max(), 0)

    def test_finish(self):
        rough = {key: maps[2][..., 1].mean() for key, maps in self.maps.items()}
        self.assertTrue(rough['window_glass'] < rough['lacquer'] < rough['work_paint'] < rough['rubber'])
        self.assertTrue(.45 < self.maps['lacquer'][2][..., 2].mean() < .55)
        self.assertEqual(self.maps['rubber'][2][..., 2].max(), 0)

    def test_rebuild(self):
        for key, maps in self.maps.items():
            for a, b in zip(surface(key, 256), maps):
                np.testing.assert_array_equal(a, b)
        with self.assertRaises(ValueError):
            surface('unknown', 64)


if __name__ == '__main__':
    unittest.main()
