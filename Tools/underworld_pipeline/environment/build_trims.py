"""Trim sheet library for LA Kit (T-ART-03): stucco, brick, metal, concrete, asphalt.
Each sheet is a 2048x2048 atlas with multiple trim elements for facade detailing.
"""
import os
import sys
import numpy as np

import bpy
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS_DIR = os.path.abspath(os.path.join(HERE, "..", ".."))
REPO_ROOT = os.path.abspath(os.path.join(TOOLS_DIR, ".."))
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

from underworld_pipeline.characters import pbr_textures as PBR  # noqa: E402


def _reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 1.0
    sc.render.fps, sc.render.fps_base = 30, 1.0
    return sc


def _ph_mat(cache_dir, name, ph_id, tint=(1, 1, 1), tile=2.0, tex_sz=512, rough_bias=0.0, metallic=0.0, mean_srgb=None):
    maps = PBR.find_polyhaven_maps(cache_dir, ph_id)
    if "diff" in maps:
        diff = PBR.tile_array(PBR.load_image_np(maps["diff"], None, False)[:, :, :3], tile, tile, tex_sz)
        nrm = PBR.tile_array(PBR.load_image_np(maps["nor"], None, True)[:, :, :3], tile, tile, tex_sz)
        rough = PBR.tile_array(PBR.load_image_np(maps["rough"], None, True)[:, :, 0:1], tile, tile, tex_sz)[:, :, 0]
        ao = PBR.tile_array(PBR.load_image_np(maps["ao"], None, True)[:, :, 0:1], tile, tile, tex_sz)[:, :, 0]
    else:
        diff = np.full((tex_sz, tex_sz, 3), 0.5, dtype=np.float32)
        nrm = np.full((tex_sz, tex_sz, 3), [0.5, 0.5, 1.0], dtype=np.float32)
        rough = np.full((tex_sz, tex_sz), 0.8, dtype=np.float32)
        ao = np.ones((tex_sz, tex_sz), dtype=np.float32)
    if mean_srgb is not None:
        luma = diff @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
        diff = np.repeat((luma / max(float(luma.mean()), 1e-4))[:, :, None], 3, axis=2) * np.array(mean_srgb, dtype=np.float32)[None, None, :]
    diff = np.clip(diff * np.array(tint, dtype=np.float32)[None, None, :], 0.0, 1.0)
    rough = np.clip(rough + rough_bias, 0.15, 0.96)
    orm = np.stack([ao, rough, np.full_like(rough, metallic)], axis=2)
    img_d = PBR.pack_np_image(f"T_{name}_D", diff, False, "JPEG", 88)
    img_n = PBR.pack_np_image(f"T_{name}_N", nrm, True, "PNG")
    img_orm = PBR.pack_np_image(f"T_{name}_ORM", orm, True, "JPEG", 85)
    return PBR.make_pbr_material(f"M_{name}", img_d, img_n, img_orm, normal_strength=0.9)


def _flat_mat(name, rgba, rough=0.6, met=0.0, emit=0.0):
    m = bpy.data.materials.new(f"M_{name}")
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = met
    if emit > 0 and "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = rgba
        bsdf.inputs["Emission Strength"].default_value = emit
    return m


def _box(bm, center, size, rot=(0, 0, 0), mat_idx=0, bevel=0.0):
    from mathutils import Euler
    m = Matrix.Translation(center) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    before = set(bm.faces)
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    if bevel > 0:
        edges = list({e for v in ret["verts"] for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    for f in bm.faces:
        if f not in before:
            f.material_index = mat_idx


def _finalize_mesh(bm, name, root, mats, smooth=False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = smooth
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    zmin = min(v.co.z for v in me.vertices)
    if abs(zmin) > 1e-6:
        for v in me.vertices:
            v.co.z -= zmin
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = root
    for m in mats:
        ob.data.materials.append(m)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=0.6, island_margin=0.015, correct_aspect=True, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def _add_collision(repo_root, name, root, width=10.0, depth=3.0):
    """Add a flat UCX collision box covering the trim sheet area."""
    col = bmesh.new()
    # Flat box at ground level covering the whole trim sheet
    _box(col, (0, -depth/2, 0.05), (width, depth, 0.1))
    me = bpy.data.meshes.new(f"UCX_{name}-colonly")
    col.to_mesh(me)
    col.free()
    cob = bpy.data.objects.new(f"UCX_{name}-colonly", me)
    bpy.context.scene.collection.objects.link(cob)
    cob.parent = root


def _save(repo_root, rel_cat, name):
    p = os.path.join(repo_root, "Blender", "Source", rel_cat, name, f"{name}.blend")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=p, compress=True)
    print(f"[TRIMS] saved {p}")
    return p


def build_trim_stucco(repo_root, cache_dir):
    """Stucco trim sheet: cornices, window sills, band courses, quoins, decorative brackets."""
    sc = _reset()
    name = "TS_LA_Stucco"
    root = bpy.data.objects.new(name, None)
    sc.collection.objects.link(root)

    m_stucco = _ph_mat(cache_dir, "Trim_Stucco", "plastered_wall", tint=(0.82, 0.78, 0.72), tile=4.0, rough_bias=0.05)
    m_accent = _flat_mat("Trim_StuccoAccent", (0.55, 0.48, 0.42, 1.0), rough=0.85)

    bm = bmesh.new()
    # Horizontal cornice / band course (2m long sections)
    for i in range(5):
        x = -4.0 + i * 2.0
        _box(bm, (x, -0.5, 0.15), (1.9, 0.3, 0.2), mat_idx=0, bevel=0.01)  # band course
        _box(bm, (x, -0.5, 0.35), (1.9, 0.25, 0.15), mat_idx=1, bevel=0.008)  # accent line

    # Window sill pieces (1m wide)
    for i in range(4):
        x = -3.5 + i * 2.0
        _box(bm, (x, -0.5, 1.2), (0.9, 0.35, 0.12), mat_idx=0, bevel=0.01)
        _box(bm, (x, -0.5, 1.32), (0.9, 0.25, 0.03), mat_idx=1, bevel=0.005)

    # Quoins (corner stones) - 0.5m x 0.5m x 2m tall
    for i in range(4):
        z = 0.5 + i * 2.0
        _box(bm, (-4.75, -0.5, z), (0.5, 0.5, 1.9), mat_idx=1, bevel=0.01)
        _box(bm, (4.75, -0.5, z), (0.5, 0.5, 1.9), mat_idx=1, bevel=0.01)

    # Decorative brackets (under cornice)
    for i in range(5):
        x = -4.0 + i * 2.0
        _box(bm, (x, -0.35, -0.2), (0.3, 0.4, 0.4), mat_idx=1, bevel=0.01)

    _finalize_mesh(bm, f"{name}_Mesh", root, [m_stucco, m_accent])
    _add_collision(repo_root, name, root, width=10.0, depth=3.0)
    return _save(repo_root, "Environment/LA/Trims", name)


def build_trim_brick(repo_root, cache_dir):
    """Brick trim sheet: soldier courses, rowlocks, corbelling, brick arches, keystones."""
    sc = _reset()
    name = "TS_LA_Brick"
    root = bpy.data.objects.new(name, None)
    sc.collection.objects.link(root)

    m_brick = _ph_mat(cache_dir, "Trim_Brick", "red_brick", tint=(0.58, 0.32, 0.24), tile=3.0, rough_bias=0.03)
    m_mortar = _flat_mat("Trim_Mortar", (0.72, 0.68, 0.62, 1.0), rough=0.9)

    bm = bmesh.new()
    # Soldier course (vertical bricks) - 2m sections
    for i in range(5):
        x = -4.0 + i * 2.0
        _box(bm, (x, -0.5, 0.1), (1.9, 0.12, 0.4), mat_idx=0, bevel=0.005)
        _box(bm, (x, -0.38, 0.1), (1.9, 0.03, 0.4), mat_idx=1, bevel=0.002)  # mortar joint

    # Rowlock course (horizontal bricks on edge)
    for i in range(4):
        x = -3.5 + i * 2.0
        _box(bm, (x, -0.5, 0.8), (0.9, 0.15, 0.12), mat_idx=0, bevel=0.005)
        _box(bm, (x, -0.5, 0.92), (0.9, 0.15, 0.03), mat_idx=1, bevel=0.002)

    # Corbelling (projecting brick courses)
    for i in range(3):
        x = -3.0 + i * 3.0
        _box(bm, (x, -0.65, 1.5), (1.0, 0.3, 0.2), mat_idx=0, bevel=0.005)
        _box(bm, (x, -0.65, 1.7), (1.0, 0.3, 0.03), mat_idx=1, bevel=0.002)

    # Keystone (for arches)
    _box(bm, (0, -0.5, 2.5), (0.6, 0.15, 0.6), mat_idx=1, bevel=0.02)

    _finalize_mesh(bm, f"{name}_Mesh", root, [m_brick, m_mortar])
    _add_collision(repo_root, name, root, width=10.0, depth=3.0)
    return _save(repo_root, "Environment/LA/Trims", name)


def build_trim_metal(repo_root, cache_dir):
    """Metal trim sheet: corrugated panels, flashing, drip edges, coping, vent covers."""
    sc = _reset()
    name = "TS_LA_Metal"
    root = bpy.data.objects.new(name, None)
    sc.collection.objects.link(root)

    m_metal = _ph_mat(cache_dir, "Trim_Metal", "corrugated_iron", tint=(0.45, 0.48, 0.52), tile=2.0, metallic=0.75, rough_bias=0.05)
    m_galv = _flat_mat("Trim_Galvanized", (0.65, 0.68, 0.72, 1.0), rough=0.5, met=0.8)

    bm = bmesh.new()
    # Flashing strips (2m)
    for i in range(5):
        x = -4.0 + i * 2.0
        _box(bm, (x, -0.5, 0.05), (1.9, 0.4, 0.02), mat_idx=1, bevel=0.003)

    # Drip edges
    for i in range(4):
        x = -3.5 + i * 2.0
        _box(bm, (x, -0.3, 0.5), (0.9, 0.2, 0.08), mat_idx=1, bevel=0.005)

    # Coping cap (top of parapet)
    for i in range(5):
        x = -4.0 + i * 2.0
        _box(bm, (x, -0.5, 1.0), (1.9, 0.5, 0.08), mat_idx=1, bevel=0.01)
        _box(bm, (x, -0.5, 1.08), (1.9, 0.5, 0.02), mat_idx=0, bevel=0.005)  # corrugated top

    # Vent covers
    for i in range(2):
        x = -2.0 + i * 4.0
        _box(bm, (x, -0.5, 2.2), (0.6, 0.1, 0.6), mat_idx=1, bevel=0.01)
        _box(bm, (x, -0.4, 2.2), (0.5, 0.05, 0.5), mat_idx=0, bevel=0.005)

    _finalize_mesh(bm, f"{name}_Mesh", root, [m_metal, m_galv])
    _add_collision(repo_root, name, root, width=10.0, depth=3.0)
    return _save(repo_root, "Environment/LA/Trims", name)


def build_trim_concrete(repo_root, cache_dir):
    """Concrete trim sheet: formwork patterns, control joints, reveals, coping, stair nosings."""
    sc = _reset()
    name = "TS_LA_Concrete"
    root = bpy.data.objects.new(name, None)
    sc.collection.objects.link(root)

    m_conc = _ph_mat(cache_dir, "Trim_Concrete", "concrete_pavement", tint=(0.62, 0.62, 0.60), tile=3.0, rough_bias=0.02)
    m_form = _flat_mat("Trim_Formwork", (0.48, 0.48, 0.46, 1.0), rough=0.85)

    bm = bmesh.new()
    # Control joint strips
    for i in range(5):
        x = -4.0 + i * 2.0
        _box(bm, (x, -0.5, 0.02), (1.9, 0.02, 0.04), mat_idx=1, bevel=0.001)

    # Reveal / rustication lines
    for i in range(4):
        x = -3.5 + i * 2.0
        _box(bm, (x, -0.5, 0.8), (0.9, 0.15, 0.05), mat_idx=1, bevel=0.005)

    # Parapet coping
    for i in range(5):
        x = -4.0 + i * 2.0
        _box(bm, (x, -0.5, 1.5), (1.9, 0.6, 0.12), mat_idx=0, bevel=0.01)
        _box(bm, (x, -0.5, 1.62), (1.9, 0.6, 0.02), mat_idx=1, bevel=0.005)

    # Stair nosing
    for i in range(3):
        x = -3.0 + i * 3.0
        _box(bm, (x, -0.5, 2.3), (1.0, 0.35, 0.04), mat_idx=0, bevel=0.01)
        _box(bm, (x, -0.5, 2.34), (1.0, 0.35, 0.01), mat_idx=1, bevel=0.003)

    _finalize_mesh(bm, f"{name}_Mesh", root, [m_conc, m_form])
    _add_collision(repo_root, name, root, width=10.0, depth=3.0)
    return _save(repo_root, "Environment/LA/Trims", name)


def build_trim_asphalt(repo_root, cache_dir):
    """Asphalt trim sheet: lane markers, crosswalk bars, curb cuts, patch seams, manhole frames."""
    sc = _reset()
    name = "TS_LA_Asphalt"
    root = bpy.data.objects.new(name, None)
    sc.collection.objects.link(root)

    m_asphalt = _ph_mat(cache_dir, "Trim_Asphalt", "asphalt_02", tint=(0.18, 0.18, 0.19), tile=4.0, rough_bias=0.1, mean_srgb=(0.18, 0.18, 0.19))
    m_yellow = _flat_mat("Trim_YellowLine", (0.95, 0.75, 0.05, 1.0), rough=0.3)
    m_white = _flat_mat("Trim_WhiteLine", (0.92, 0.92, 0.90, 1.0), rough=0.35)
    m_manhole = _flat_mat("Trim_Manhole", (0.25, 0.25, 0.28, 1.0), rough=0.4, met=0.6)

    bm = bmesh.new()
    # Double yellow centerline (2m segments)
    for i in range(5):
        x = -4.0 + i * 2.0
        _box(bm, (x, -0.12, 0.01), (1.9, 0.06, 0.005), mat_idx=1, bevel=0.001)
        _box(bm, (x, 0.12, 0.01), (1.9, 0.06, 0.005), mat_idx=1, bevel=0.001)

    # White lane edge lines
    for i in range(5):
        x = -4.0 + i * 2.0
        _box(bm, (x, -2.0, 0.01), (1.9, 0.1, 0.005), mat_idx=2, bevel=0.001)

    # Crosswalk bars (zebra)
    for i in range(8):
        z = -3.5 + i * 1.0
        _box(bm, (0, z, 0.01), (4.0, 0.5, 0.005), mat_idx=2, bevel=0.001)

    # Curb cut / driveway apron
    _box(bm, (-4.5, -2.0, 0.01), (1.0, 2.5, 0.005), mat_idx=2, bevel=0.001)

    # Manhole frames
    for pos in [(-3, -1), (1, 1), (-1, -3)]:
        x, z = pos
        _box(bm, (x, 0, 0.015), (0.7, 0.08, 0.7), mat_idx=3, bevel=0.01)
        _box(bm, (x, 0, 0.025), (0.55, 0.04, 0.55), mat_idx=0, bevel=0.005)

    # Patch seams
    for i in range(3):
        x = -3.0 + i * 3.0
        _box(bm, (x, 0, 0.01), (1.5, 2.0, 0.005), mat_idx=0, bevel=0.001)

    _finalize_mesh(bm, f"{name}_Mesh", root, [m_asphalt, m_yellow, m_white, m_manhole])
    _add_collision(repo_root, name, root, width=10.0, depth=3.0)
    return _save(repo_root, "Environment/LA/Trims", name)


BUILDERS = {
    "TS_LA_Stucco": build_trim_stucco,
    "TS_LA_Brick": build_trim_brick,
    "TS_LA_Metal": build_trim_metal,
    "TS_LA_Concrete": build_trim_concrete,
    "TS_LA_Asphalt": build_trim_asphalt,
}


def build_all(repo_root=REPO_ROOT, cache_dir=None, only=None):
    cache_dir = cache_dir or os.path.join(repo_root, ".cache", "uwp_sources")
    names = [only] if only else list(BUILDERS.keys())
    paths = []
    for n in names:
        print(f"[TRIMS] building {n}...")
        paths.append(BUILDERS[n](repo_root, cache_dir))
    return paths


if __name__ == "__main__":
    import argparse
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=REPO_ROOT)
    ap.add_argument("--only", default=None)
    a = ap.parse_args(argv)
    build_all(a.repo, only=a.only)
    sys.stdout.flush()
    os._exit(0)
