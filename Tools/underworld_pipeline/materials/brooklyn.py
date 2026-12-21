"""Original, tileable bank and garage finishes. Inputs are dimensions and colours only.

Godot receives tangent normals and packed occlusion/roughness/metallic channels.
Blender's pixel arrays are bottom-up, so increasing row number means increasing V.
"""
import os

import numpy as np

from ..characters.procedural_assets import normal_from_height, seamless_noise


def surface(role, size, seed=613):
    """Return neutral sRGB modulation, tangent normals, and linear ORM as three RGB images."""
    rng = np.random.default_rng(seed)
    grain = rng.random((size, size), dtype=np.float32) - .5
    field = seamless_noise(size, rng, beta=1.6, low_cut=2) - .5
    pores = seamless_noise(size, rng, beta=.9, low_cut=12) - .5
    u = np.arange(size, dtype=np.float32)[None, :] / size
    v = u.T
    ao, metal = 1., 0.
    if role == 'limestone':
        # A 3 m repeat contains six 50 cm courses. The half-bond and all
        # low-frequency layers wrap at both edges, including through the joints.
        row = np.floor(6 * v)
        x = (3 * u + .5 * (row % 2)) % 1
        y = (6 * v) % 1
        edge = np.minimum(np.minimum(x, 1 - x), .5 * np.minimum(y, 1 - y))
        mortar = np.clip(1 - edge * 105 + pores * .38, 0, 1)
        pits = np.clip((pores - .19) * 7, 0, 1)
        vein = np.sin(np.pi * 2 * (v * 8 + u * 2 + field * .8))
        height = .065 * pores + .017 * grain - .21 * mortar - .055 * pits
        tone = 1 + .14 * field + .026 * vein + .06 * pores - .135 * mortar - .075 * pits
        rough = .69 + .12 * pores + .15 * mortar + .06 * pits
        ao = 1 - .20 * mortar - .08 * pits
    elif role in ('concrete', 'concrete_wall', 'roof_gravel'):
        aggregate = role == 'roof_gravel'
        grit = np.tanh(pores * 8) * (.17 if aggregate else .055)
        tone = 1 + .18 * field + .07 * grain + grit
        height = grit + .05 * grain + .07 * field
        ao = 1 + np.minimum(grit, 0) * (.55 if aggregate else 1.15)
        rough = (.89 if aggregate else .76) + .11 * pores + .07 * grain
    elif role in ('metal_dark', 'window_glass'):
        glass = role == 'window_glass'
        streak = np.sin(2 * np.pi * (u * 49 + field * .24)) * (.5 + pores)
        tone = 1 + .11 * field + .038 * streak
        height = (.003 if glass else .03) * (pores + .5 * streak)
        rough = (.17 if glass else .41) + .12 * field + .06 * streak
        metal = 0 if glass else .84
    elif role in ('lacquer', 'work_paint'):
        # Keep the base colour as a material factor, so per-instance collection
        # paints can still override it without replacing the microstructure.
        flecks = np.clip((grain - .39) * 12, 0, 1)
        height = .022 * pores + .009 * flecks + .005 * grain
        tone = .97 + .05 * flecks + .03 * field
        rough = (.36 if role == 'work_paint' else .285) + .09 * field + .048 * grain - .045 * flecks
        metal = .48 + .12 * flecks
    elif role == 'rubber':
        wear = np.clip(.32 - field + .16 * grain, 0, 1)
        height = .068 * pores + .034 * grain - .021 * wear
        tone = 1 + .09 * grain + .16 * (wear - .32)
        rough = .86 - .14 * wear + .08 * pores
    else:
        raise ValueError(f'No Brooklyn surface recipe for {role}')
    normal = normal_from_height(height, 1.8)
    normal[..., 1] = 1. - normal[..., 1]
    orm = np.stack(np.broadcast_arrays(ao, rough, metal), axis=2).astype(np.float32)
    if __debug__ and os.environ.get('UW_BROOKLYN_PBR_SABOTAGE') == 'flat':
        normal[:] = (.5, .5, 1.)
    return np.repeat(tone[..., None], 3, axis=2).astype(np.float32), normal, np.clip(orm, 0, 1)


def material(name, role, size, rgb, strength, automotive=False):
    """Create a packed PBR material without touching the external texture cache."""
    from ..characters import pbr_textures as pbr

    variation, normal, orm = surface(role, size)
    tag = 'T_' + name.removeprefix('M_')
    coat = role in ('lacquer', 'work_paint')
    diffuse = None if coat else pbr.pack_np_image(tag + '_D', variation * rgb, False, 'JPEG', 92)
    return pbr.make_pbr_material(
        name, diffuse,
        pbr.pack_np_image(tag + '_N', normal, True, 'PNG' if automotive else 'JPEG', 94),
        pbr.pack_np_image(tag + '_ORM', orm, True, 'PNG' if automotive else 'JPEG', 92),
        base_color=(*rgb, 1.) if coat else (1., 1., 1., 1.), normal_strength=strength,
        coat_weight=1. if coat else 0., coat_roughness=.055)
