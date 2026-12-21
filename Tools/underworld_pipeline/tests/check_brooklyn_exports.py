"""Inspect the three scratch exports, including every reduced bank mesh.

Usage: python check_brooklyn_exports.py /absolute/path/to/scratch/Assets
Negative control: set UW_BROOKLYN_PBR_SABOTAGE=caps during build-buildings.
"""
import json
from pathlib import Path
import sys
import unittest


def read_glb(folder, name):
    raw = (ROOT / folder / name / (name + '.glb')).read_bytes()
    if raw[:4] != b'glTF' or raw[16:20] != b'JSON':
        raise ValueError(f'{name} is not a GLB')
    return json.loads(raw[20:20 + int.from_bytes(raw[12:16], 'little')])


class BrooklynExports(unittest.TestCase):
    def test_bank(self):
        doc = read_glb('Environment/NY', 'SM_NY_Bldg_Bank')
        levels = (0, 40, 100, 300)
        nodes = {node['name']: node for node in doc['nodes']}
        for level in range(3):
            name = 'SM_NY_Bldg_Bank_Mesh' + (f'_LOD{level}' if level else '')
            node = nodes[name]
            self.assertEqual(node['extras']['uw_visibility_range'], list(levels[level:level+2]))
            self.assertEqual(node['extras']['uw_lod'], level)
            primitives = doc['meshes'][node['mesh']]['primitives']
            self.assertTrue(all('TANGENT' in p['attributes'] for p in primitives), name)
            count = sum(doc['accessors'][p['indices']]['count'] // 3 for p in primitives)
            if not level:
                budget = count
            self.assertGreater(count, 0)
            self.assertLessEqual(count, budget * (1., .5, .2)[level])
        self.assertTrue(any(i['name'] == 'T_Prop_Limestone_N' for i in doc['images']))

    def test_garage(self):
        for car in ('VH_Muscle_01', 'VH_Pickup_01'):
            doc = read_glb('Vehicles', car)
            materials = {m['name']: m for m in doc['materials']}
            for part in ('Paint', 'Tire'):
                mat = materials[f'M_{car}_{part}']
                for slot, suffix in ((mat['normalTexture'], 'N'),
                                     (mat['pbrMetallicRoughness']['metallicRoughnessTexture'], 'ORM')):
                    source = doc['textures'][slot['index']]['source']
                    self.assertEqual(doc['images'][source]['name'], f'T_{car}_{part}_{suffix}')
            # A fixed colour map would tint the runtime red and green overrides a second time.
            self.assertNotIn('baseColorTexture', materials[f'M_{car}_Paint']['pbrMetallicRoughness'])
            for mesh in doc['meshes']:
                if mesh['name'].startswith(('Wheel_', 'Body')):
                    self.assertTrue(all('TANGENT' in p['attributes'] for p in mesh['primitives']), mesh['name'])


if __name__ == '__main__':
    ROOT = Path(sys.argv.pop(1))
    unittest.main()
