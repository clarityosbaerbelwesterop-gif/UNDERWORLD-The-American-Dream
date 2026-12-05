"""Terrain generator (P3, T-TERR-01): `Tools/uwp build-terrain [--only TR_ID]`.

Heightfield in numpy (ridged fbm + domain warp + thermal erosion), meshed in Blender:
  * UV0 = world planar, 1 unit = TILE_M metres (the detail textures tile seamlessly)
  * UV1 = 0..1 over the tile (lightmap / macro maps)
  * T_<id>_Splat.png next to the .glb (512^2, sampled with UV2): R = dry ground, G = rock,
    B = grass (sum 1) - read by the Godot terrain shader (Scripts/game/terrain_splat.gdshader via
    MaterialPass, material *_TerrainSplat). Without the shader the material shows the grass scan.
    (Not vertex colours: the glTF exporter writes a white COLOR_0 for colours no material uses.)
  * T_<id>_Height.png: the exact height grid (16 bit in R/G) -> TerrainTile builds a
    HeightMapShape3D at runtime (exact, cheap); UCX_<id>-colonly is only a coarse closed-slab
    fallback inside the trimesh budget
CC0 textures: Poly Haven aerial_grass_rock / dry_ground_01 / rocky_terrain_02 (fetch group "terrain").
"""
import math
import os

import bmesh
import bpy
import numpy as np

from underworld_pipeline.characters import pbr_textures as PBR

TILE_M = 8.0
TERRAINS = {
    # id: size m, grid verts per side, max height m, seed, description
    "TR_LA_SanArdo": dict(size=512.0, n=151, hmax=115.0, seed=1958, base=5.0,
                          doc="San Ardo foothills north of the LA basin: dry chaparral ridges, rock outcrops on the steep flanks"),
}


def _fbm(rng, n, octaves=6, base=3, ridged=False, gain=0.5):
    out = np.zeros((n, n), np.float64)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        g = base * (2 ** o) + 1
        grid = rng.random((g, g))
        xs = np.linspace(0, g - 1, n)
        i0 = np.floor(xs).astype(int).clip(0, g - 2)
        t = xs - i0
        t = t * t * (3 - 2 * t)
        a = grid[i0][:, i0] * (1 - t)[None, :] + grid[i0][:, i0 + 1] * t[None, :]
        b = grid[i0 + 1][:, i0] * (1 - t)[None, :] + grid[i0 + 1][:, i0 + 1] * t[None, :]
        layer = a * (1 - t)[:, None] + b * t[:, None]
        if ridged:
            layer = 1.0 - np.abs(layer * 2.0 - 1.0)
            layer = layer * layer
        out += amp * layer
        tot += amp
        amp *= gain
    return out / tot


def _thermal(h, cell, iters=60, talus_deg=34.0, k=0.25):
    """Thermal erosion: material above the talus angle slides to lower neighbours."""
    talus = math.tan(math.radians(talus_deg)) * cell
    for _ in range(iters):
        moved = np.zeros_like(h)
        for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0)):
            nb = np.roll(np.roll(h, dy, 0), dx, 1)
            d = h - nb - talus
            d = np.where(d > 0, d * k * 0.25, 0.0)
            moved -= d
            moved += np.roll(np.roll(d, -dy, 0), -dx, 1)
        h = h + moved
    return h


def heightfield(spec):
    rng = np.random.default_rng(spec["seed"])
    n, size = spec["n"], spec["size"]
    warp = _fbm(rng, n, 4, 2)
    ridge = _fbm(rng, n, 5, 2, ridged=True, gain=0.38)
    hills = _fbm(rng, n, 4, 2, gain=0.45)
    # domain warp (shift rows by a smooth field) breaks the grid-aligned look of value noise
    shift = ((warp - 0.5) * n * 0.08).astype(int)
    ridge = np.array([np.roll(ridge[i], shift[i, 0]) for i in range(n)])
    h = 0.62 * ridge + 0.38 * hills
    h = (h - h.min()) / (h.max() - h.min())
    h = h ** 1.6                                            # broad valleys, sharp crests
    h = _thermal(h * spec["hmax"], size / (n - 1), iters=220, talus_deg=33.0, k=0.5)
    return h - h.min()                                      # origin on the lowest point (TD-004)


def splat(h, cell):
    gy, gx = np.gradient(h, cell)
    slope = np.degrees(np.arctan(np.sqrt(gx * gx + gy * gy)))
    hn = (h - h.min()) / max(1e-6, h.max() - h.min())
    rock = np.clip((slope - 32.0) / 12.0, 0, 1)
    dry = np.clip((hn - 0.25) / 0.35, 0, 1) * (1 - rock)
    grass = np.clip(1.0 - rock - dry, 0, 1)
    s = rock + dry + grass + 1e-6
    return np.stack([dry / s, rock / s, grass / s], -1), slope


def _material(cache_dir, name):
    maps = PBR.find_polyhaven_maps(cache_dir, "aerial_grass_rock")
    if "diff" not in maps:
        raise SystemExit("[TERRAIN] missing CC0 set aerial_grass_rock - run fetch_sources.py --groups terrain")
    m = bpy.data.materials.new(f"M_{name}_TerrainSplat")
    nt = m.node_tree
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage")
    # load under the TD-005 name, so the glTF image (and Godot's extracted copy) is T_<id>_Grass_D
    import shutil
    import tempfile
    tmp = os.path.join(tempfile.gettempdir(), f"T_{name}_Grass_D" + os.path.splitext(maps["diff"])[1])
    shutil.copyfile(maps["diff"], tmp)
    tex.image = bpy.data.images.load(tmp)
    tex.image.name = f"T_{name}_Grass_D"
    tex.image.pack()
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.92
    return m


def build_one(tid, repo_root, cache_dir):
    spec = TERRAINS[tid]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system, sc.unit_settings.scale_length = "METRIC", 1.0
    n, size = spec["n"], spec["size"]
    cell = size / (n - 1)
    h = heightfield(spec)
    w, slope = splat(h, cell)
    root = bpy.data.objects.new(tid, None)
    sc.collection.objects.link(root)

    def grid(nn, hh, name, with_attrs):
        bm = bmesh.new()
        step = (n - 1) // (nn - 1)
        verts = []
        for j in range(nn):
            row = []
            for i in range(nn):
                x = -size / 2 + i * step * cell
                y = -size / 2 + j * step * cell
                row.append(bm.verts.new((x, y, float(hh[j * step, i * step]))))
            verts.append(row)
        for j in range(nn - 1):
            for i in range(nn - 1):
                bm.faces.new((verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i]))
        if with_attrs:
            uv0 = bm.loops.layers.uv.new("UVMap")
            uv1 = bm.loops.layers.uv.new("UVLight")
            for f in bm.faces:
                f.smooth = True
                for lp in f.loops:
                    co = lp.vert.co
                    lp[uv0].uv = (co.x / TILE_M, co.y / TILE_M)
                    lp[uv1].uv = ((co.x + size / 2) / size, (co.y + size / 2) / size)
        if not with_attrs:
            # collision: close the sheet into a slab (skirt down 12 m + bottom), so the hull is watertight
            edges = [e for e in bm.edges if e.is_boundary]
            ret = bmesh.ops.extrude_edge_only(bm, edges=edges)
            low = min(v.co.z for v in bm.verts) - 12.0
            for v in [g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)]:
                v.co.z = low
            bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        sc.collection.objects.link(ob)
        ob.parent = root
        return ob

    ob = grid(n, h, f"SM_{tid}", True)
    ob.data.materials.append(_material(cache_dir, tid))
    ob["uw_allow_uv_overlap"] = 1                         # UV0 tiles on purpose (world planar)
    ob["uw_lod_distances_m"] = [250.0, 700.0, 3000.0]      # hills are seen from far away
    grid((n - 1) // 4 + 1, h, f"UCX_{tid}-colonly", False)     # coarse fallback (budget 5000)
    # splat map: glTF flips V, so image row 0 = Blender +Y edge; columns = +X
    from PIL import Image
    sp = os.path.join(repo_root, "Assets", "Environment", "LA", tid, f"T_{tid}_Splat.png")
    os.makedirs(os.path.dirname(sp), exist_ok=True)
    Image.fromarray((np.flipud(w) * 255).astype(np.uint8)).resize((512, 512), Image.BILINEAR).save(sp, optimize=True)
    # exact height grid for Godot's HeightMapShape3D (TerrainTile): 16 bit split into R (high) and
    # G (low) so no PNG loader rounds it; row 0 = Blender +Y edge (= Godot -Z), like the splat map
    q = np.round(np.flipud(h) / max(float(h.max()), 1e-6) * 65535.0).astype(np.uint32)
    hp = np.stack([(q >> 8).astype(np.uint8), (q & 255).astype(np.uint8), np.zeros_like(q, dtype=np.uint8)], -1)
    Image.fromarray(hp).save(os.path.join(os.path.dirname(sp), f"T_{tid}_Height.png"), optimize=True)
    root["uw_height_min_m"] = round(float(h.min()), 2)
    root["uw_height_max_m"] = round(float(h.max()), 2)
    root["uw_rock_share"] = round(float((w[..., 1] > 0.5).mean()), 3)
    root["uw_slope_max_deg"] = round(float(slope.max()), 1)
    p = os.path.join(repo_root, "Blender", "Source", "Environment", "LA", tid, f"{tid}.blend")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=p, compress=True)
    print(f"[TERRAIN] {tid}: {size:.0f} m, {(n - 1) ** 2 * 2} tris, h {h.min():.0f}..{h.max():.0f} m, "
          f"rock {root['uw_rock_share'] * 100:.0f} %, max slope {slope.max():.0f} deg -> {os.path.relpath(p, repo_root)}")
    return p


def build_all(repo_root, only=None, cache_dir=None):
    cache_dir = cache_dir or os.environ.get("UWP_CACHE") or os.path.join(repo_root, ".cache", "uwp_sources")
    ids = list(TERRAINS) if not only else [s.strip() for s in only.split(",")]
    return [build_one(t, repo_root, cache_dir) for t in ids]
