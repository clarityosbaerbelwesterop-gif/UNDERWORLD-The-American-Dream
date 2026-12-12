"""Missing LA Kit pieces for T-ART-03 completion: Awning (separate) + Fictional business signs."""
import os
import sys
import math
import argparse

import bpy
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS_DIR = os.path.abspath(os.path.join(HERE, "..", ".."))
REPO_ROOT = os.path.abspath(os.path.join(TOOLS_DIR, ".."))
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

from underworld_pipeline.props.kit import Prop  # noqa: E402
from underworld_pipeline.characters import pbr_textures as PBR  # noqa: E402


def _reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 1.0
    sc.render.fps, sc.render.fps_base = 30, 1.0
    return sc


def _ph_mat(cache_dir, name, ph_id, tint=(1, 1, 1), tile=2.0, tex_sz=512, rough_bias=0.0, metallic=0.0, mean_srgb=None):
    """Create a PBR material from Poly Haven source (same as build_la_kit.py)."""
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


def _save(repo_root, rel_cat, name):
    p = os.path.join(repo_root, "Blender", "Source", rel_cat, name, f"{name}.blend")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=p, compress=True)
    print(f"[ENV] saved {p}")
    return p


# ---------------------------------------------------------------------------------------------
# 1. SM_LA_Awning — standalone modular awning (2 m grid: 4 m wide × 1.5 m deep)
# ---------------------------------------------------------------------------------------------
def build_awning(repo_root, cache_dir):
    """Standalone modular awning kit piece. Can be placed on any building facade.
    Uses canvas material (Poly Haven fabric_pattern_07 tinted to green/red/blue variants)."""
    sc = _reset()
    name = "SM_LA_Awning"
    root = bpy.data.objects.new(name, None)
    sc.collection.objects.link(root)

    # Canvas material (Poly Haven fabric_pattern_07) - default green, can be tinted via material override
    m_canvas = _ph_mat(cache_dir, "LA_AwningCanvas", "fabric_pattern_07", tint=(0.20, 0.35, 0.18), tile=0.8, rough_bias=0.05)
    m_metal = _ph_mat(cache_dir, "LA_AwningFrame", "metal_plate", tint=(0.45, 0.45, 0.48), tile=1.5, metallic=0.75)
    m_valance = m_canvas  # textured (9/9 surfaces): valance shares M_LA_AwningCanvas

    bm = bmesh.new()

    # Awning main canopy: 4 m wide × 1.5 m deep × 0.25 m thick, sloped down 15 deg
    # Origin at building face (Y=0), extends -Y over sidewalk
    _box(bm, (0, -0.75, 3.35), (3.9, 1.4, 0.22), rot=(math.radians(14), 0, 0), mat_idx=0, bevel=0.015)

    # Metal frame bars (3 support bars along depth)
    for dy in (-0.6, 0.0, 0.6):
        _box(bm, (0, -0.75 + dy, 3.48), (3.9, 0.03, 0.03), rot=(math.radians(14), 0, 0), mat_idx=1, bevel=0.002)

    # Front valance (hanging trim at edge)
    _box(bm, (0, -1.48, 3.10), (3.9, 0.06, 0.28), rot=(math.radians(14), 0, 0), mat_idx=2, bevel=0.005)

    # Mounting brackets (2, at building face)
    for sx in (-1.5, 1.5):
        _box(bm, (sx, -0.05, 3.35), (0.12, 0.12, 0.3), mat_idx=1, bevel=0.005)

    _finalize_mesh(bm, f"{name}_Mesh", root, [m_canvas, m_metal, m_valance])

    # Authored collision: convex box around awning volume
    col = bmesh.new()
    _box(col, (0, -0.75, 3.35), (4.0, 1.5, 0.3), rot=(math.radians(14), 0, 0))
    me = bpy.data.meshes.new(f"UCX_{name}-convcolonly")
    col.to_mesh(me)
    col.free()
    cob = bpy.data.objects.new(f"UCX_{name}-convcolonly", me)
    bpy.context.scene.collection.objects.link(cob)
    cob.parent = root

    return _save(repo_root, "Environment/LA", name)


def _box(bm, center, size, rot=(0, 0, 0), mat_idx=0, bevel=0.0):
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
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.015, correct_aspect=True, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


# ---------------------------------------------------------------------------------------------
# 2. SM_LA_Sign_Wall — wall-mounted rectangular business sign with label atlas
# ---------------------------------------------------------------------------------------------
def build_sign_wall(repo_root, cache_dir):
    """Wall-mounted business sign (e.g., "VEGA LIQUOR & DELI").
    Uses label atlas system for text; backing board + optional neon tube."""
    sc = _reset()
    name = "SM_LA_Sign_Wall"
    root = bpy.data.objects.new(name, None)
    sc.collection.objects.link(root)

    # Use Prop class for label atlas support
    prop = Prop(name, "Environment/LA", cache_dir)
    prop.mat("metal_dark")      # backing board frame
    prop.mat("paint_red")       # backing board face (tinted)
    # Label: fictional business name
    prop.mat("label:SignFace:VEGA LIQUOR & DELI|fff2c2|7a1010|1024x112")

    # Backing board: 3.0 m wide × 0.6 m tall × 0.08 m thick, mounted 0.1 m off wall
    prop.box((0, -0.15, 3.5), (3.0, 0.1, 0.6), "metal_dark", bevel=0.01)   # frame depth
    prop.box((0, -0.05, 3.5), (2.9, 0.08, 0.55), "paint_red", bevel=0.005)  # face

    # Label quad (slightly in front of face)
    prop.label((0, 0.005, 3.5), (2.8, 0.5), "label:SignFace:VEGA LIQUOR & DELI|fff2c2|7a1010|1024x112", rot=(0, 0, 0))

    # Mounting brackets (2)
    for sx in (-1.3, 1.3):
        prop.box((sx, -0.2, 3.5), (0.12, 0.15, 0.12), "metal_dark", bevel=0.005)

    # Optional: subtle neon edge glow (emissive strip)
    prop.box((0, -0.05, 3.82), (2.94, 0.08, 0.02), "signal_red", bevel=0.002)

    # Collision: convex boxes around sign + brackets
    prop.col_box((0, -0.05, 3.5), (2.9, 0.18, 0.55))  # main sign face
    for sx in (-1.3, 1.3):
        prop.col_box((sx, -0.2, 3.5), (0.12, 0.15, 0.12))  # brackets

    prop.finish(repo_root, ground=True)
    return os.path.join(repo_root, "Blender", "Source", "Environment/LA", name, f"{name}.blend")


# ---------------------------------------------------------------------------------------------
# 3. SM_LA_Sign_Projecting — projecting/blade sign (perpendicular to facade)
# ---------------------------------------------------------------------------------------------
def build_sign_projecting(repo_root, cache_dir):
    """Projecting blade sign (double-sided), classic LA storefront style.
    Mounts on bracket extending from building face."""
    sc = _reset()
    name = "SM_LA_Sign_Projecting"
    root = bpy.data.objects.new(name, None)
    sc.collection.objects.link(root)

    prop = Prop(name, "Environment/LA", cache_dir)
    prop.mat("metal_dark")      # bracket & frame
    prop.mat("paint_blue")      # sign face backing
    prop.mat("label:BladeFace:COASTLINE FUEL|ffffff|c2461b|512x512")  # double-sided label

    # Mounting bracket (extends ~1.2 m from wall)
    prop.box((0.7, 0, 3.5), (1.4, 0.1, 0.12), "metal_dark", bevel=0.01)

    # Sign blade: 1.2 m wide × 1.0 m tall × 0.08 m thick, centered on bracket end
    prop.box((1.4, 0, 3.5), (0.1, 1.2, 1.0), "metal_dark", bevel=0.01)  # frame edge
    prop.box((1.4, 0, 3.5), (0.08, 1.15, 0.95), "paint_blue", bevel=0.005)  # face

    # Double-sided labels (front + back)
    prop.label((1.48, 0, 3.5), (1.1, 0.9), "label:BladeFace:COASTLINE FUEL|ffffff|c2461b|512x512", rot=(0, 0, 0))
    prop.label((1.32, 0, 3.5), (1.1, 0.9), "label:BladeFace:COASTLINE FUEL|ffffff|c2461b|512x512", rot=(0, math.pi, 0))

    # Decorative scroll brackets (top & bottom of blade)
    for vz in (4.0, 3.0):
        prop.box((1.25, 0, vz), (0.15, 0.15, 0.1), "metal_dark", bevel=0.02)

    # Collision: convex boxes around bracket + blade
    prop.col_box((0.7, 0, 3.5), (1.4, 0.1, 0.12))  # mounting bracket
    prop.col_box((1.4, 0, 3.5), (0.1, 1.2, 1.0))    # blade frame

    prop.finish(repo_root, ground=True)
    return os.path.join(repo_root, "Blender", "Source", "Environment/LA", name, f"{name}.blend")


# ---------------------------------------------------------------------------------------------
# 4. SM_LA_Sign_Pole — freestanding pole/ground sign (gas station, motel, etc.)
# ---------------------------------------------------------------------------------------------
def build_sign_pole(repo_root, cache_dir):
    """Freestanding pole sign (e.g., "SUNNY DAYS MOTEL" or "COASTLINE FUEL").
    Tall pole (8-10 m) with sign cabinet at top."""
    sc = _reset()
    name = "SM_LA_Sign_Pole"
    root = bpy.data.objects.new(name, None)
    sc.collection.objects.link(root)

    prop = Prop(name, "Environment/LA", cache_dir)
    prop.mat("metal_dark")      # pole & frame
    prop.mat("paint_red")       # sign cabinet
    prop.mat("label:PoleSign:SUNNY DAYS MOTEL|ffe9a8|b22412|1024x512")
    prop.mat("label:PoleVacancy:VACANCY|ff4fa0|1a0a12|512x128")

    # Pole: 0.18 m diameter × 9.5 m tall
    prop.cyl((0, 0, 4.75), 0.09, 9.5, "metal_dark", segs=12)

    # Sign cabinet at top: 3.6 m wide × 1.8 m tall × 0.4 m deep
    prop.box((0, 0, 9.8), (3.6, 0.4, 1.8), "paint_red", bevel=0.04)

    # Main sign label
    prop.label((0, -0.22, 9.8), (3.4, 1.6), "label:PoleSign:SUNNY DAYS MOTEL|ffe9a8|b22412|1024x512")

    # Vacancy sub-sign below
    prop.box((0, 0, 8.2), (2.4, 0.3, 0.6), "metal_dark", bevel=0.02)
    prop.label((0, -0.17, 8.2), (2.3, 0.5), "label:PoleVacancy:VACANCY|ff4fa0|1a0a12|512x128")

    # Base anchor plate
    prop.box((0, 0, 0.15), (0.6, 0.6, 0.3), "metal_dark", bevel=0.02)

    # Collision: pole + cabinet + base
    prop.col_box((0, 0, 4.75), (0.18, 0.18, 9.5))     # pole
    prop.col_box((0, 0, 9.8), (3.6, 0.4, 1.8))         # cabinet
    prop.col_box((0, 0, 8.2), (2.4, 0.3, 0.6))         # vacancy sign
    prop.col_box((0, 0, 0.15), (0.6, 0.6, 0.3))        # base plate

    prop.finish(repo_root, ground=True)
    return os.path.join(repo_root, "Blender", "Source", "Environment/LA", name, f"{name}.blend")


# ---------------------------------------------------------------------------------------------
# Build all missing pieces
# ---------------------------------------------------------------------------------------------
BUILDERS = {
    "SM_LA_Awning": build_awning,
    "SM_LA_Sign_Wall": build_sign_wall,
    "SM_LA_Sign_Projecting": build_sign_projecting,
    "SM_LA_Sign_Pole": build_sign_pole,
}


def build_all(repo_root=REPO_ROOT, cache_dir=None, only=None):
    cache_dir = cache_dir or os.path.join(repo_root, ".cache", "uwp_sources")
    names = [only] if only else list(BUILDERS.keys())
    paths = []
    for n in names:
        print(f"[ENV] building {n}...")
        paths.append(BUILDERS[n](repo_root, cache_dir))
    return paths


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=REPO_ROOT)
    ap.add_argument("--only", default=None)
    a = ap.parse_args(argv)
    build_all(a.repo, only=a.only)
    sys.stdout.flush()
    os._exit(0)