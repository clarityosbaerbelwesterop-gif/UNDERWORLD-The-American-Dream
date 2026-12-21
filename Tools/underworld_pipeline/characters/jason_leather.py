"""SK_Jason bomber, authored in UV space with wear/trim located in rest-space metres.

Maps follow pbr_textures.pack_np_image: bottom-up, sRGB albedo, linear +Y tangent
normal and linear occlusion/roughness/metallic. No source images or global RNG.
"""
from pathlib import Path

import numpy as np


def _sample(field, size, *, repeat=False):
    """Separable pixel-centred interpolation. Never wrap a Cycles bake across islands."""
    for axis in (0, 1):
        n = field.shape[axis]
        if n == size:
            continue
        x = (np.arange(size, dtype=np.float32) + 0.5) * (n / size) - 0.5
        i = np.floor(x).astype(np.int32)
        f = x - i.astype(np.float32)
        if repeat:
            f = f * f * (3 - 2 * f)
        f = f.reshape([size if j == axis else 1 for j in range(field.ndim)])
        mode = 'wrap' if repeat else 'clip'
        a = np.take(field, i, axis=axis, mode=mode)
        field = a + (np.take(field, i + 1, axis=axis, mode=mode) - a) * f
    return field


def _grain(size, seed):
    rng = np.random.default_rng(seed)

    def field(rows, cols):
        return _sample(rng.standard_normal((rows, cols), dtype=np.float32), size, repeat=True)

    # Fine branching grain in the valleys of two independent fields. Break up
    # long ridges; keep broad dye variation out of the bump altogether.
    hide = field(29, 23)
    pore = field(size, size)
    grain = field(size // 3, size // 4) + 0.23 * pore
    valley = np.exp(-7 * grain**2) * np.clip(0.63 + 0.23 * field(89, 109), 0.1, 1)
    crease = np.exp(-15 * field(size // 6, size // 12)**2)
    relief = 0.038 * pore - 0.115 * valley - 0.052 * crease
    return hide, valley, crease, relief


def _normal(height, baked_nrm):
    # Rows increase towards UV +V. Both slopes therefore have a minus sign.
    slopes = np.stack([(np.roll(height, 1, axis) - np.roll(height, -1, axis)) * 0.5
                       for axis in (1, 0)], axis=-1)
    if baked_nrm is not None:
        # Preserve the direction of folds, limit grazing cage hits and UV-edge spikes.
        xy = np.where(baked_nrm[..., 2:3] > 0.5, baked_nrm[..., :2] * 2 - 1, 0)
        xy = _sample(xy, height.shape[0])
        length = np.linalg.norm(xy, axis=2, keepdims=True)
        slopes += xy * np.minimum(0.52, 0.20 / np.maximum(length, 1e-6))
    normal = np.dstack((slopes, np.ones_like(height)))
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    return normal * 0.5 + 0.5


def jacket_maps(position, vertices, baked_nrm=None, baked_ao=None, *, seed=531):
    """Return D, N, ORM for Jason's 1K atlas; position is the Cycles XYZ pass."""
    size = position.shape[0]
    x, y, z = np.moveaxis(position, -1, 0)
    ax = np.abs(x)
    torso_z = vertices[np.abs(vertices[:, 0]) < 0.20, 2]
    hem, collar = float(torso_z.min()) + 0.055, float(torso_z.max()) - 0.045
    wrist = np.where(x > 0, vertices[:, 0].max(), -vertices[:, 0].min())
    cuff = wrist - ax - 0.062
    front = (y < -0.06) & (z > hem - 0.047)
    zip_dist = np.abs(ax - 0.073)
    zipper = front * np.clip((0.006 - zip_dist) / 0.002, 0, 1)
    neck = np.maximum(collar - z, ax - 0.115)
    edge = np.minimum(np.minimum(z - hem, neck), cuff)
    knit = np.clip(0.5 - edge / 0.008, 0, 1) * (1 - zipper)
    leather = 1 - knit - zipper
    yoke = (y > 0.04) * (ax < 0.20) * np.exp(-((z - collar + 0.095) / 0.0025)**2)

    hide, valley, crease, relief = _grain(size, seed)
    # Broken, lighter rub marks concentrate on exposed edges and flexing sleeves.
    rub = np.exp(-(edge / 0.015)**2) + front * np.exp(-((zip_dist - 0.008) / 0.006)**2)
    elbow = np.exp(-((ax / wrist - 0.68) / 0.093)**2)
    wear = np.clip((rub + 0.55 * elbow + 0.20 * yoke) * (0.66 + 0.34 * hide - 0.45 * valley), 0, 1)
    tone = 1 + 0.055 * hide - 0.098 * valley - 0.047 * crease + 0.45 * relief - 0.23 * yoke
    color = tone[..., None] * np.array([0.272, 0.210, 0.166], np.float32)
    color += wear[..., None] * np.array([0.065, 0.058, 0.046], np.float32)
    rough = np.clip(0.605 + 0.021 * hide + 0.045 * valley + 0.024 * crease - 0.058 * wear, 0.51, 0.72)
    ao = 1 - 0.061 * valley - 0.032 * crease
    if baked_ao is not None:
        ao *= 0.65 + 0.35 * _sample(baked_ao, size)

    # Matte rib knit, dark steel teeth. Only the zipper is metallic.
    ribs = 1 + 0.12 * np.cos((x + y) * 760)
    teeth = 0.75 + 0.25 * np.sin(z * 1200)
    color *= leather[..., None]
    color += (knit * ribs)[..., None] * np.array([0.113, 0.081, 0.062], np.float32)
    color += (zipper * teeth)[..., None] * np.array([0.46, 0.43, 0.40], np.float32)
    rough = leather * rough + knit * 0.89 + zipper * 0.34
    normal = _normal(relief * leather * (1 - 0.35 * wear), baked_nrm)
    return np.clip(color, 0, 1), normal, np.dstack((ao, rough, 0.88 * zipper))


def build_jacket_material(ob, mat_spec, baked_nrm=None, baked_ao=None):
    """Jason-only alternative at build_character.build_from_spec's garment dispatch."""
    from underworld_pipeline.characters import pbr_textures as pbr

    if ob.name.partition('.')[0] != 'SK_Jason_Jacket':
        raise ValueError('Jason jacket material requires SK_Jason_Jacket')
    position = pbr._bake_3d_position_uv(ob, size=int(mat_spec['texture_size']))
    vertices = np.array([v.co[:] for v in ob.data.vertices], dtype=np.float32)
    d, n, orm = jacket_maps(position, vertices, baked_nrm, baked_ao)
    return pbr.make_pbr_material(
        'M_Jason_Jacket',
        albedo_img=pbr.pack_np_image('T_Jason_Jacket_D', d, file_format='JPEG', jpeg_quality=95),
        normal_img=pbr.pack_np_image('T_Jason_Jacket_N', n, non_color=True),
        orm_img=pbr.pack_np_image('T_Jason_Jacket_ORM', orm, non_color=True),
        normal_strength=float(mat_spec['normal_strength']),
    )


def _rebake_copy(output):
    """Standalone material pass on an existing Jason .blend; no source cache required."""
    import json
    import sys
    import bpy

    root = Path(__file__).resolve().parents[3]
    sys.path.insert(0, str(root / 'Tools'))
    from underworld_pipeline.characters import clothing

    if output.exists() or output.suffix != '.blend':
        raise ValueError('Specify a new .blend path for the staged copy')
    spec = json.loads((root / 'Config/Characters/SK_Jason.json').read_text())['outfit']['jacket']
    jacket = bpy.data.objects['SK_Jason_Jacket']
    old = jacket.active_material
    images = [bpy.data.images['T_Jason_Jacket_' + suffix] for suffix in ('D', 'N', 'ORM')]
    if old.name != 'M_Jason_Jacket' or old.users != 1 or any(i.users != 1 for i in images):
        raise ValueError('Expected one dedicated Jason jacket material and three exclusive textures')

    # Bake only an unparented copy of the rest mesh. A separate scene keeps the
    # original render settings, armature, actions and frame completely untouched.
    window = bpy.context.window
    original = window.scene
    stage = bpy.data.scenes.new('JacketBake')
    mesh = jacket.data.copy()
    mesh.materials.clear()
    obj = bpy.data.objects.new(jacket.name, mesh)
    stage.collection.objects.link(obj)
    window.scene = stage
    try:
        # Match build_character.build_from_spec, bake_profiles['Jacket'].
        nrm, ao = clothing.bake_high_to_low(obj, tex_size=spec['bake_size'], fold_strength=0.002,
                                             fold_freq=28, ao_samples=12, prefix='T_Jason_Jacket')
        for block in (old, *images):
            block.name += '_previous'
        material = build_jacket_material(obj, spec, nrm, ao)
    finally:
        window.scene = original
        bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.meshes.remove(mesh)
        bpy.data.scenes.remove(stage)

    jacket.active_material = material
    bpy.data.materials.remove(old)
    for image in images:
        bpy.data.images.remove(image)
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True, copy=True)


if __name__ == '__main__':
    import sys
    _rebake_copy(Path(sys.argv[sys.argv.index('--') + 1]).resolve())
