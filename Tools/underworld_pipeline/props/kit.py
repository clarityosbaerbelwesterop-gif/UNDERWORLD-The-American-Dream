"""Prop kit (P2, T-PROP-01): geometry primitives, CC0 material library, UVs, collision, save.

Studio practice this follows (Production plan §1, "tool screenshots"):
  * Material library instead of per-asset textures (Substance/trim-sheet workflow): every prop
    draws from the same CC0 Poly Haven sets, so the city reads as one place.
  * Constant texel density (Zen UV / TexTools "texel density"): UV0 is a world-space box
    projection - 1 UV unit = `tile_m` metres of the material - so a hydrant and a dumpster
    show the same paint grain. UV0 therefore tiles and overlaps on purpose
    (`uw_allow_uv_overlap`), exactly like a trim/tiling workflow.
  * UV1 is a unique, non-overlapping lightmap layout (Godot imports it as UV2 for LightmapGI).
  * Bevelled hard edges (catch the light at game distance, DECALmachine/Hard Ops habit).
  * Authored convex collision boxes (UCX_*-convcolonly) - cheap, never closes openings.
  * Labels/signage are separate quads with 0..1 "fit" UVs and generated text textures
    (original names only - no real brands).
Everything is plain bpy/bmesh; no add-ons.
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

from ..characters import pbr_textures as PBR
from . import own_surfaces
from .albedo import FACADE_ALBEDO_TARGETS, normalize_scan_albedo

NEUTRAL_SCAN_KEYS = {"canvas", "roof_tiles"}   # T-LOOK-07: scans used for luminance only (target sRGB mean)
TEX_SIZE = 512          # per material; 512 px over 1-2 m = 256-512 px/m (budget min 128)

# name: (poly haven id | None, tint/colour rgb, tile metres, metallic, roughness bias / value, normal strength)
MATERIALS = {
    "asphalt":        ("asphalt_02",        (1.20, 1.18, 1.15), 3.0, 0.0, 0.0, 0.9),   # T-DECAL-01: sun-bleached
    "concrete":       ("concrete_pavement", (0.84, 0.82, 0.78), 2.0, 0.0, 0.0, 0.9),
    "concrete_dirty": ("dirty_concrete",    (0.86, 0.84, 0.80), 2.0, 0.0, 0.0, 0.9),
    "metal_dark":     ("metal_plate",       (0.30, 0.32, 0.34), 1.0, 0.85, 0.0, 0.7),
    "metal_galv":     ("metal_plate",       (0.66, 0.68, 0.70), 1.0, 0.90, -0.05, 0.6),
    "metal_rust":     ("rusty_metal_02",    (1.00, 1.00, 1.00), 1.0, 0.45, 0.0, 1.0),
    "metal_green":    ("green_metal_rust",  (1.00, 1.00, 1.00), 1.5, 0.30, 0.0, 1.0),
    "metal_blue":     ("blue_metal_plate",  (1.00, 1.00, 1.00), 1.0, 0.40, 0.0, 0.8),
    "corrugated":     ("corrugated_iron",   (0.85, 0.85, 0.86), 2.0, 0.60, 0.0, 1.0),
    "wood":           ("wood_planks",       (0.92, 0.86, 0.78), 1.2, 0.0, 0.0, 1.0),
    "wood_worn":      ("worn_planks",       (0.95, 0.90, 0.84), 1.2, 0.0, 0.0, 1.0),
    "wood_creosote":  ("bark_brown_02",     (0.42, 0.33, 0.26), 1.5, 0.0, 0.05, 0.8),
    "plywood":        ("plywood",           (1.00, 1.00, 1.00), 1.2, 0.0, 0.0, 0.8),
    "rubber":         ("rubber_tiles",      (0.22, 0.22, 0.22), 0.6, 0.0, 0.10, 0.6),
    # T-LOOK-07: fabric_pattern_07 has no Diffuse map on Poly Haven (only col_* variants of a
    # checkered picnic cloth), so canvas/rag shipped as flat grey. hessian_380 is a fine woven jute
    # with real thread-level albedo variation (CV 0.12); canvas uses it desaturated and normalised to
    # a khaki target sRGB (NEUTRAL_SCAN_KEYS) so per-instance accent tints read as red/blue/green awnings.
    "canvas":         ("hessian_380", (0.50, 0.48, 0.40), 0.4, 0.0, 0.05, 0.8),
    "ballistic":      ("denim_fabric_04",   (0.16, 0.17, 0.18), 0.25, 0.0, 0.05, 1.0),
    "leather":        ("fabric_leather_02", (0.55, 0.45, 0.38), 0.5, 0.0, 0.0, 0.9),
    "foliage":        ("forest_leaves_02",  (0.78, 0.92, 0.70), 1.0, 0.0, 0.05, 1.0),
    # vegetation (T-VEG-01): leaf-litter scan tinted to Californian chaparral / live-oak greens
    "chaparral":      ("forest_leaves_02",  (0.42, 0.52, 0.30), 1.2, 0.0, 0.08, 1.0),
    "oak_leaves":     ("forest_leaves_02",  (0.36, 0.48, 0.26), 1.5, 0.0, 0.08, 1.0),
    "bark_oak":       ("bark_brown_02",     (0.46, 0.40, 0.34), 1.0, 0.0, 0.05, 1.0),
    # painted / plastic surfaces: flat colour + borrowed micro-normal + roughness from a set
    "paint_red":      ("metal_plate",       (0.55, 0.06, 0.04), 1.0, 0.10, "flat:0.42", 0.5),
    "paint_yellow":   ("metal_plate",       (0.78, 0.58, 0.08), 1.0, 0.10, "flat:0.45", 0.5),
    "paint_green":    ("metal_plate",       (0.08, 0.24, 0.14), 1.0, 0.10, "flat:0.45", 0.5),
    "paint_black":    ("metal_plate",       (0.035, 0.036, 0.04), 1.0, 0.20, "flat:0.38", 0.5),
    "paint_white":    ("metal_plate",       (0.78, 0.78, 0.76), 1.0, 0.10, "flat:0.40", 0.5),
    "paint_blue":     ("metal_plate",       (0.06, 0.16, 0.42), 1.0, 0.10, "flat:0.40", 0.5),
    "plastic_black":  (None, (0.03, 0.03, 0.032), 1.0, 0.0, 0.45, 0.0),
    "plastic_grey":   (None, (0.22, 0.22, 0.23), 1.0, 0.0, 0.50, 0.0),
    "plastic_olive":  (None, (0.18, 0.20, 0.13), 1.0, 0.0, 0.55, 0.0),
    "gold":           (None, (1.00, 0.77, 0.34), 1.0, 1.0, 0.22, 0.0),
    "chrome":         (None, (0.85, 0.86, 0.88), 1.0, 1.0, 0.12, 0.0),
    "glass":          (None, (0.12, 0.15, 0.16), 1.0, 0.0, 0.05, 0.0),
    "paper_brown":    (None, (0.42, 0.31, 0.20), 1.0, 0.0, 0.85, 0.0),
    "tape_tan":       (None, (0.58, 0.47, 0.30), 1.0, 0.0, 0.40, 0.0),
    "paint_road_white": (None, (0.80, 0.80, 0.78), 1.0, 0.0, 0.75, 0.0),
    "paint_road_yellow": (None, (0.85, 0.64, 0.14), 1.0, 0.0, 0.72, 0.0),
    # building library (T-BLDG-01).  Facade scan tints are calibrated target
    # sRGB albedos, not legacy multipliers (T-LOOK-OWN-TEXTURES P0).
    "stucco_cream":   ("plastered_wall",    FACADE_ALBEDO_TARGETS["stucco_cream"]["srgb"], 3.0, 0.0, 0.0, 0.8),
    "stucco_peach":   ("plastered_wall",    FACADE_ALBEDO_TARGETS["stucco_peach"]["srgb"], 3.0, 0.0, 0.0, 0.8),
    "stucco_mint":    ("plastered_wall",    FACADE_ALBEDO_TARGETS["stucco_mint"]["srgb"], 3.0, 0.0, 0.0, 0.8),
    "stucco_sand":    ("plastered_wall",    FACADE_ALBEDO_TARGETS["stucco_sand"]["srgb"], 3.0, 0.0, 0.0, 0.8),
    "plaster_white":  ("white_plaster_02",  FACADE_ALBEDO_TARGETS["plaster_white"]["srgb"], 3.0, 0.0, 0.0, 0.7),
    "brick":          ("red_brick_03",      FACADE_ALBEDO_TARGETS["brick"]["srgb"], 2.0, 0.0, 0.0, 1.0),
    "concrete_wall":  ("concrete_wall_008", FACADE_ALBEDO_TARGETS["concrete_wall"]["srgb"], 3.0, 0.0, 0.0, 0.8),
    "roof_tiles":     ("clay_roof_tiles_02", FACADE_ALBEDO_TARGETS["roof_tiles"]["srgb"], 2.0, 0.0, 0.0, 1.0),
    "roof_gravel":    ("gravel_concrete",   FACADE_ALBEDO_TARGETS["roof_gravel"]["srgb"], 3.0, 0.0, 0.0, 0.8),
    # New York set (T-NY-01): brownstone = plaster scan tinted to Triassic sandstone, darker NY brick, limestone
    "brownstone":     ("plastered_wall",    FACADE_ALBEDO_TARGETS["brownstone"]["srgb"], 2.5, 0.0, 0.05, 0.9),
    "brick_ny":       ("red_brick_03",      FACADE_ALBEDO_TARGETS["brick_ny"]["srgb"], 2.0, 0.0, 0.0, 1.0),
    "limestone":      ("white_plaster_02",  FACADE_ALBEDO_TARGETS["limestone"]["srgb"], 3.0, 0.0, 0.0, 0.7),
    "window_glass":   (None, (0.045, 0.06, 0.07), 1.0, 0.0, 0.06, 0.0),
    "store_glass":    (None, (0.045, 0.06, 0.07), 1.0, 0.0, 0.06, 0.0),   # T-OW-19: swapped for clear glass while the shop is streamed in
    "curtain_glass":  ("gen:curtain",       (0.06, 0.09, 0.12), 3.0, 0.0, 0.08, 0.0),
    "rollup_door":    ("gen:rollup",        (0.62, 0.64, 0.66), 2.0, 0.70, 0.35, 1.0),
    # weapon library (T-WPN-01): small tiles -> ~2000 px/m on hand-held objects
    "gunmetal":       ("metal_plate",       (0.22, 0.23, 0.25), 0.25, 0.85, -0.05, 0.0),   # T-WPN-03: no diamond-plate normal
    "steel_bright":   (None,                (0.80, 0.81, 0.83), 0.20, 1.00, 0.20, 0.0),   # T-WPN-05: flat polished steel (the plate scan's diamonds showed through)   # T-WPN-03: polished stainless (the scan alone rendered black)
    # hero weapons (T-WPN-03): engraved bright steel + ebony grips with gold-inlaid scrollwork
    "steel_engraved": ("gen:scroll",        (0.72, 0.74, 0.77), 0.035, 1.00, 0.0, 1.0),
    "grip_engraved":  ("gen:scroll_grip",   (1.00, 1.00, 1.00), 0.045, 0.0, 0.0, 1.0),
    "polymer":        ("rubber_tiles",      (0.055, 0.055, 0.06), 0.12, 0.0, 0.05, 0.4),
    "anodized":       ("metal_plate",       (0.075, 0.076, 0.08), 0.25, 0.55, "flat:0.40", 0.0),   # T-WPN-04 hard-anodised receivers
    "cerakote_fde":   ("rubber_tiles",      (0.47, 0.38, 0.27), 0.10, 0.0, "flat:0.62", 0.12),    # flat dark earth furniture (flat albedo: the rubber scan blackened it)
    "polymer_grip":   ("rubber_tiles",      (0.06, 0.06, 0.065), 0.035, 0.0, 0.12, 1.0),          # fine stipple texture
    "cerakote_od":    ("rubber_tiles",      (0.27, 0.30, 0.21), 0.10, 0.0, "flat:0.62", 0.12),    # olive drab chassis
    "blued":          ("metal_plate",       (0.10, 0.11, 0.13), 0.25, 0.9, "flat:0.30", 0.0),      # polished blued shotgun steel
    "parkerized":     ("metal_plate",       (0.16, 0.165, 0.17), 0.25, 0.8, "flat:0.55", 0.0),     # matte phosphate barrels
    "wood_stock":     ("worn_planks",       (0.62, 0.40, 0.24), 0.35, 0.0, -0.15, 0.6),
    "olive_paint":    ("metal_plate",       (0.20, 0.23, 0.14), 0.20, 0.30, 0.10, 0.5),
    "grip_tape":      ("rubber_tiles",      (0.08, 0.08, 0.085), 0.08, 0.0, 0.10, 0.8),
    "rag":            ("hessian_380", (0.62, 0.56, 0.46), 0.15, 0.0, 0.05, 0.9),
    "glass_bottle":   (None, (0.08, 0.20, 0.10), 1.0, 0.0, 0.06, 0.0),
    "lens":           (None, (0.04, 0.06, 0.10), 1.0, 0.3, 0.04, 0.0),
}

# Procedural (trim-style) maps: name -> fn(size) -> (diffuse rgb multiplier, roughness, normal rgb)
def _gen_curtain(s):
    """Curtain wall: dark glass with aluminium mullions every 1.5 m and a spandrel band per 3 m."""
    d = np.ones((s, s, 3), np.float32)
    r = np.full((s, s), 0.06, np.float32)
    px = s // 2                                    # 1.5 m at tile 3 m
    w = max(2, s // 96)
    for x in range(0, s, px):
        d[:, x:x + w, :] = (6.0, 6.0, 6.2)         # x tint ~0.06 -> ~0.36 aluminium
        r[:, x:x + w] = 0.35
    d[:s // 10, :, :] = (3.0, 3.0, 3.0)            # spandrel/floor band
    r[:s // 10, :] = 0.5
    d[s // 10:s // 10 + w, :, :] = (6.0, 6.0, 6.2)
    n = np.tile(np.array([0.5, 0.5, 1.0], np.float32), (s, s, 1))
    return d, r, n


def _gen_rollup(s):
    """Roll-up door: horizontal slats every ~8 cm (normal map from a sine profile)."""
    v = np.linspace(0, 2 * np.pi * 24, s, dtype=np.float32)
    slope = np.cos(v)[:, None] * np.ones((1, s), np.float32)
    n = np.stack([np.full((s, s), 0.5, np.float32), 0.5 + 0.35 * slope, np.full((s, s), 0.9, np.float32)], axis=2)
    d = (0.85 + 0.15 * np.sin(v))[:, None, None] * np.ones((1, s, 3), np.float32)
    r = np.full((s, s), 0.4, np.float32)
    return d, r, n


def _scroll_mask(s, seed=11):
    """Seamless engraver's scrollwork (T-WPN-03): spiral volutes with acanthus-like leaf curls,
    cut lines only (0..1). Drawn 3x3 wrapped so the tile repeats without seams. Original pattern."""
    from PIL import Image, ImageDraw, ImageFilter
    import random
    rng = random.Random(seed)
    im = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(im)
    lw = max(2, s // 150)
    units = []
    for _ in range(16):
        units.append((rng.random() * s, rng.random() * s, s * (0.06 + 0.05 * rng.random()), rng.random() * math.tau, rng.choice((-1, 1))))
    # a continuous sinuous main stem the volutes hang off (engravers' "running scroll")
    for ox in (-s, 0, s):
        for oy in (-s, 0, s):
            for row in range(3):
                y0 = (row + 0.5) * s / 3.0
                stem = [(ox + x, oy + y0 + s * 0.06 * math.sin(x / s * math.tau * 2 + row)) for x in range(0, s + 1, max(1, s // 64))]
                d.line(stem, fill=255, width=lw)
    for (cx, cy, R, a0, sg) in units:
        for ox in (-s, 0, s):
            for oy in (-s, 0, s):
                pts = []
                for k in range(90):                              # volute: shrinking spiral
                    t = k / 89.0
                    a = a0 + sg * t * math.tau * 1.6
                    r = R * (1.0 - 0.85 * t)
                    pts.append((cx + ox + math.cos(a) * r, cy + oy + math.sin(a) * r))
                d.line(pts, fill=255, width=lw)
                for k in range(0, 80, 11):                       # leaf curls off the spiral
                    x, y = pts[k]
                    a = a0 + sg * (k / 89.0) * math.tau * 1.6 + sg * 1.2
                    L = R * 0.35 * (1.0 - k / 120.0)
                    leaf = [(x + math.cos(a + sg * u * 1.4) * L * u, y + math.sin(a + sg * u * 1.4) * L * u) for u in (0, 0.35, 0.7, 1.0)]
                    d.line(leaf, fill=255, width=max(1, lw - 1))
                    d.ellipse((leaf[-1][0] - lw, leaf[-1][1] - lw, leaf[-1][0] + lw, leaf[-1][1] + lw), fill=255)
    im = im.filter(ImageFilter.GaussianBlur(max(0.8, s / 700.0)))
    return np.asarray(im, np.float32) / 255.0


def _nrm_from(h, strength):
    gy, gx = np.gradient(h)
    n = np.stack([-gx * strength, gy * strength, np.ones_like(h)], axis=2)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5


def _gen_scroll(s):
    """Engraved bright steel: cut lines darker + rougher, relief in the normal map."""
    m = _scroll_mask(s)
    d = np.repeat((1.0 - 0.6 * m)[:, :, None], 3, axis=2)
    r = 0.16 + 0.40 * m
    return d, r, _nrm_from(-m, 6.0)


def _gen_scroll_grip(s):
    """Ebony grip panel with gold-inlaid scrollwork; returns a metallic map (gold = metal)."""
    m = _scroll_mask(s, seed=29)
    ebony = np.array([0.075, 0.066, 0.060], np.float32)
    gold = np.array([1.00, 0.77, 0.34], np.float32)
    d = ebony[None, None, :] * (1 - m[:, :, None]) + gold[None, None, :] * m[:, :, None]
    r = 0.42 - 0.20 * m
    return d, r, _nrm_from(m, 4.0), m


GENERATED = {"curtain": _gen_curtain, "rollup": _gen_rollup, "scroll": _gen_scroll, "scroll_grip": _gen_scroll_grip, **own_surfaces.GENERATORS}
MATERIALS.update(own_surfaces.OVERRIDES)   # T-LOOK-09: own maps instead of scans that shipped nearly black
# name: (rgb, strength)
EMISSIVE = {
    "lamp_sodium": ((1.0, 0.78, 0.42), 4.0),
    "signal_red": ((1.0, 0.08, 0.05), 3.0),
    "signal_amber": ((1.0, 0.55, 0.05), 0.4),
    "signal_green": ((0.10, 1.0, 0.55), 0.4),
    "screen": ((0.20, 0.32, 0.45), 0.6),
    "light_panel": ((0.95, 0.95, 0.90), 1.5),
    "lamp_globe_green": ((0.25, 1.0, 0.45), 2.5),
}
FONT_DIRS = ("/usr/share/fonts/truetype/dejavu", "/usr/share/fonts/truetype/liberation", "/usr/share/fonts/truetype/freefont")


def find_maps(cache_dir, ph_id):
    d = os.path.join(cache_dir, "textures", ph_id or "")
    out = {}
    if not ph_id or not os.path.isdir(d):
        return out
    for fn in sorted(os.listdir(d)):
        low, fp = fn.lower(), os.path.join(d, fn)
        for key, tags in (("diff", ("_diff_", "_diffuse_", "_albedo_")), ("nor", ("_nor_gl_",)),
                          ("rough", ("_rough_",)), ("ao", ("_ao_",)), ("metal", ("_metal_",))):
            if any(t in low for t in tags):
                out[key] = fp
    return out


class Prop:
    """One prop = one root empty + one mesh (+ optional extra parts) + UCX collision."""

    def __init__(self, name, category, cache_dir):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        sc = bpy.context.scene
        sc.unit_settings.system, sc.unit_settings.scale_length = "METRIC", 1.0
        sc.render.fps = 30
        self.name, self.category, self.cache_dir = name, category, cache_dir
        self.root = bpy.data.objects.new(name, None)
        sc.collection.objects.link(self.root)
        self.bm = bmesh.new()
        self.uvmode = self.bm.faces.layers.int.new("uvmode")      # 0 world box, 1 fit
        self.label_id = self.bm.faces.layers.int.new("label_id")  # -1 none, else index into self.labels
        self.labels = []                                           # [(name, text, fg, bg, w, h)]
        self.mats, self.mat_index = [], {}
        self.cols = []
        self.missing_textures = []

    # ---------------------------------------------------------------- parts (weapons, vehicles)
    def part(self, name):
        """Switch the active mesh to part `name` (separate object at finish, e.g. Slide/Magazine)."""
        if not hasattr(self, "_parts"):
            self._parts = {"__main__": (self.bm, self.uvmode, self.label_id)}
        if name not in self._parts:
            bm = bmesh.new()
            self._parts[name] = (bm, bm.faces.layers.int.new("uvmode"), bm.faces.layers.int.new("label_id"))
        self.bm, self.uvmode, self.label_id = self._parts[name]
        return self

    # ---------------------------------------------------------------- materials
    def mat(self, key):
        if key in self.mat_index:
            return self.mat_index[key]
        if key.startswith("label:"):
            # every label of a prop lives in ONE atlas material (trim-sheet style): fewer materials
            # and draw calls, power-of-two texture; UVs are remapped into the atlas in finish().
            _, lname, spec = key.split(":", 2)
            text, fg, bg, wh = (spec.split("|") + ["", "", "", ""])[:4]
            w, h = (int(x) for x in (wh or "512x128").split("x"))
            self.labels.append((lname, text, fg or "ffffff", bg or "0b5d2e", w, h))
            self.mat_index[key] = ("label", len(self.labels) - 1)
            return self.mat_index[key]
        elif key in EMISSIVE:
            rgb, strength = EMISSIVE[key]
            m = bpy.data.materials.new(f"M_Prop_{_pascal(key)}")
            m.use_nodes = True
            b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            b.inputs["Base Color"].default_value = (*rgb, 1.0)
            b.inputs["Roughness"].default_value = 0.2
            b.inputs["Emission Color"].default_value = (*rgb, 1.0)
            b.inputs["Emission Strength"].default_value = strength
        else:
            m = self._pbr_material(key)
        self.mats.append(m)
        self.mat_index[key] = len(self.mats) - 1
        return self.mat_index[key]

    def _pbr_material(self, key):
        ph, rgb, _tile, metallic, rough, nstr = MATERIALS[key]
        name = f"Prop_{_pascal(key)}"
        if self.name == 'SM_NY_Bldg_Bank':
            from ..materials.brooklyn import material
            # The legacy glass and pavement swatches were multipliers, not albedos.
            colour = {'window_glass': (.17, .205, .225), 'concrete': (.60, .59, .55)}.get(key, rgb)
            return material('M_' + name, key, TEX_SIZE, colour, max(nstr, .05))
        if ph and ph.startswith("gen:"):
            s_ = TEX_SIZE
            res = GENERATED[ph[4:]](s_)
            dm, r, nrm = res[:3]
            s_ = r.shape[0]                    # a generator may return a larger map (T-OW-19 goods)
            met = res[3] if len(res) > 3 else np.full((s_, s_), metallic, np.float32)   # T-WPN-03 inlays
            if dm.shape[2] == 4:               # T-LOOK-13: cut-out leaves. Alpha through ROUND = glTF alphaMode MASK
                img = PBR.pack_np_image(f"T_{name}_D", dm, False, "PNG")
                m = PBR.make_pbr_material(f"M_{name}", img, roughness=float(r.mean()), alpha_mode="CLIP")
                bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
                source = bsdf.inputs["Alpha"].links[0].from_socket
                cut = m.node_tree.nodes.new("ShaderNodeMath")
                cut.operation = "ROUND"
                m.node_tree.links.new(source, cut.inputs[0])
                m.node_tree.links.new(cut.outputs[0], bsdf.inputs["Alpha"])
                m.use_backface_culling = False
                return m
            diff = np.clip(dm * np.array(rgb, np.float32), 0, 1)
            r = np.clip(r + (float(rough) if not isinstance(rough, str) else 0.0) * 0.0, 0.05, 0.97)
            orm = np.stack([np.ones((s_, s_), np.float32), r, met], axis=2)
            img_d = PBR.pack_np_image(f"T_{name}_D", diff, False, "JPEG", 88)
            img_n = PBR.pack_np_image(f"T_{name}_N", nrm, True, "JPEG", 92)
            img_o = PBR.pack_np_image(f"T_{name}_ORM", orm, True, "JPEG", 88)
            return PBR.make_pbr_material(f"M_{name}", img_d, img_n, img_o, normal_strength=max(nstr, 0.01))
        maps = find_maps(self.cache_dir, ph)
        s = TEX_SIZE
        flat_rough = isinstance(rough, str) and rough.startswith("flat:")
        if ph and (not maps or (not flat_rough and "diff" not in maps)):
            # T-LOOK-07: a scan without a colour map used to become flat 0.5 grey and ship.
            self.missing_textures.append(ph)
        if ph and maps and not flat_rough:
            loaded_diffuse = _load(maps.get("diff"), s, False, (0.5, 0.5, 0.5))[:, :, :3]
            if key in NEUTRAL_SCAN_KEYS:
                # T-LOOK-07: keep the weave, drop the scan's own hue, land on the target sRGB mean.
                grey = loaded_diffuse @ np.array([0.2126, 0.7152, 0.0722], np.float32)
                diff = normalize_scan_albedo(np.repeat(grey[:, :, None], 3, axis=2), np.array(rgb, np.float32))
            elif key in FACADE_ALBEDO_TARGETS:
                # Facade tints are calibrated target sRGB albedos.  Scans are
                # loaded scene-linear by Blender, so convert them back to sRGB,
                # normalise their mean luminance and then apply the target.
                # Other scan families keep their legacy multiplier semantics;
                # normalising asphalt/road scans here would wash them out.
                diff = normalize_scan_albedo(
                    loaded_diffuse,
                    np.array(rgb, np.float32),
                )
            else:
                diff = loaded_diffuse * np.array(rgb, np.float32)
            r = np.clip(_load(maps.get("rough"), s, True, (0.8,))[:, :, 0] + float(rough), 0.08, 0.97)
        else:
            diff = np.ones((s, s, 3), np.float32) * np.array(rgb, np.float32)
            base_r = float(rough.split(":")[1]) if flat_rough else float(rough)
            if ph and maps:
                # painted surface: keep a little of the set's roughness breakup (wear, grime)
                var = _load(maps.get("rough"), s, True, (0.5,))[:, :, 0]
                r = np.clip(base_r + 0.25 * (var - var.mean()), 0.08, 0.97)
                ao_var = _load(maps.get("ao"), s, True, (1.0,))[:, :, 0]
                diff = diff * (0.82 + 0.18 * ao_var[:, :, None])
            else:
                r = np.full((s, s), base_r, np.float32)
        nrm = _load(maps.get("nor"), s, True, (0.5, 0.5, 1.0))[:, :, :3] if maps else np.tile(np.array([0.5, 0.5, 1.0], np.float32), (s, s, 1))
        ao = _load(maps.get("ao"), s, True, (1.0,))[:, :, 0] if maps else np.ones((s, s), np.float32)
        orm = np.stack([ao, r, np.full_like(r, metallic)], axis=2)
        img_d = PBR.pack_np_image(f"T_{name}_D", np.clip(diff, 0, 1), False, "JPEG", 86)
        img_n = PBR.pack_np_image(f"T_{name}_N", nrm, True, "JPEG", 92)
        img_o = PBR.pack_np_image(f"T_{name}_ORM", orm, True, "JPEG", 86)
        return PBR.make_pbr_material(f"M_{name}", img_d, img_n, img_o, normal_strength=nstr)

    # ---------------------------------------------------------------- primitives
    def _tag(self, faces, mat, uvmode=0, smooth=False):
        mi = self.mat(mat)
        lid = -1
        if isinstance(mi, tuple):              # label -> atlas material (index resolved in finish)
            lid, mi, uvmode = mi[1], self._atlas_slot(), 1
        for f in faces:
            f.material_index = mi
            f[self.uvmode] = uvmode
            f[self.label_id] = lid
            f.smooth = smooth

    def _atlas_slot(self):
        if "__labels__" not in self.mat_index:
            m = bpy.data.materials.new(f"M_Prop_{self.name.split('_', 1)[1]}_Labels")
            self.mats.append(m)
            self.mat_index["__labels__"] = len(self.mats) - 1
        return self.mat_index["__labels__"]

    def _new_faces(self, before):
        return [f for f in self.bm.faces if f not in before]

    def mark(self):
        return set(self.bm.verts)

    def transform_since(self, mark, fn):
        """Apply fn(Vector) -> Vector to every vertex created after `mark`."""
        for v in self.bm.verts:
            if v not in mark:
                v.co = fn(v.co.copy())

    def weld(self, mark):
        """Join the loose quads made since `mark` into sheets: col_exact() leaves single loose faces out."""
        bmesh.ops.remove_doubles(self.bm, verts=[v for v in self.bm.verts if v not in mark], dist=0.0005)

    def box(self, center, size, mat, bevel=0.0, rot=(0, 0, 0), uv="world"):
        before = set(self.bm.faces)
        m = Matrix.Translation(center) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1.0))
        ret = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        if bevel > 0:
            edges = list({e for v in ret["verts"] for e in v.link_edges})
            bmesh.ops.bevel(self.bm, geom=edges, offset=min(bevel, 0.45 * min(size)), segments=1,
                            affect="EDGES", clamp_overlap=True)
        self._tag(self._new_faces(before), mat, uvmode=1 if uv == "fit" else 0)

    def cyl(self, center, radius, depth, mat, segs=16, rot=(0, 0, 0), radius2=None, caps=True, smooth=True):
        """Cylinder/cone along local Z, centred on `center`."""
        before = set(self.bm.faces)
        m = Matrix.Translation(center) @ Euler(rot).to_matrix().to_4x4()
        bmesh.ops.create_cone(self.bm, cap_ends=caps, cap_tris=False, segments=segs, radius1=radius,
                              radius2=radius if radius2 is None else radius2, depth=depth, matrix=m)
        new = self._new_faces(before)
        self._tag(new, mat, smooth=smooth)
        for f in new:                      # caps flat, sides smooth
            if len(f.verts) > 4:
                f.smooth = False

    def lathe(self, profile, mat, segs=20, center=(0, 0, 0), smooth=True, cap_top=True, cap_bottom=True):
        """Revolve [(radius, z), ...] (bottom -> top) around Z."""
        before = set(self.bm.faces)
        c = Vector(center)
        rings = []
        for r, z in profile:
            if r < 1e-6:
                pole = self.bm.verts.new(c + Vector((0, 0, z)))
                rings.append([pole] * segs)
            else:
                rings.append([self.bm.verts.new(c + Vector((math.cos(2 * math.pi * i / segs) * r,
                                                            math.sin(2 * math.pi * i / segs) * r, z)))
                              for i in range(segs)])
        for a, b in zip(rings, rings[1:]):
            for i in range(segs):
                j = (i + 1) % segs
                quad = [a[i], a[j], b[j], b[i]]
                uniq = []
                for v in quad:
                    if v not in uniq:
                        uniq.append(v)
                if len(uniq) >= 3:
                    self.bm.faces.new(uniq)
        if cap_bottom and profile[0][0] > 1e-4:
            self.bm.faces.new(rings[0][::-1])
        if cap_top and profile[-1][0] > 1e-4:
            self.bm.faces.new(rings[-1])
        new = self._new_faces(before)
        self._tag(new, mat, smooth=smooth)
        for f in new:
            if len(f.verts) > 4:
                f.smooth = False

    def wall(self, origin, normal, length, height, mat, openings=(), reveal_mat=None, depth=0.25):
        """Outer face of a wall with rectangular openings (no back faces: buildings are closed).
        origin = outer bottom-left corner seen from outside; normal = outward unit vector in XY.
        openings: [(u0, u1, v0, v1), ...] in wall metres. Each opening gets 4 reveal faces of
        `depth` (window/door reveal) - the opening itself stays open for glass/doors behind it."""
        n = Vector(normal).normalized()
        up = Vector((0, 0, 1))
        u = up.cross(n).normalized()                 # u x up = n  -> outward winding
        o = Vector(origin)
        us = sorted({0.0, length, *[c for op in openings for c in op[:2]]})
        vs = sorted({0.0, height, *[c for op in openings for c in op[2:]]})
        P = lambda uu, vv, dd=0.0: o + u * uu + up * vv - n * dd
        before = set(self.bm.faces)
        for a, b in zip(us, us[1:]):
            for c, d in zip(vs, vs[1:]):
                cu, cv = (a + b) / 2, (c + d) / 2
                if any(op[0] < cu < op[1] and op[2] < cv < op[3] for op in openings):
                    continue
                vv_ = [self.bm.verts.new(P(a, c)), self.bm.verts.new(P(b, c)), self.bm.verts.new(P(b, d)), self.bm.verts.new(P(a, d))]
                self.bm.faces.new(vv_)
        self._tag(self._new_faces(before), mat)
        before = set(self.bm.faces)
        for (u0, u1, v0, v1) in openings:
            corners = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
            for k in range(4):
                (a1, b1), (a2, b2) = corners[k], corners[(k + 1) % 4]
                # reveal faces point into the opening
                q = [self.bm.verts.new(P(a2, b2)), self.bm.verts.new(P(a1, b1)),
                     self.bm.verts.new(P(a1, b1, depth)), self.bm.verts.new(P(a2, b2, depth))]
                self.bm.faces.new(q)
        self._tag(self._new_faces(before), reveal_mat or mat)

    def quad(self, p0, p1, p2, p3, mat, uvmode=0):
        """Single quad, winding p0->p1->p2->p3 (CCW seen from the visible side)."""
        before = set(self.bm.faces)
        self.bm.faces.new([self.bm.verts.new(Vector(p)) for p in (p0, p1, p2, p3)])
        self._tag(self._new_faces(before), mat, uvmode=uvmode)

    def shell_arc(self, a0, a1, rx, ry, z0, z1, thick, mat, segs=10, top_dip=0.0, ry_front=None):
        """Curved armour/clothing panel: elliptical arc a0..a1 (radians, 0 = +X, -pi/2 = front -Y),
        closed thick slab. top_dip lowers the top edge at the arc centre (neck scoop)."""
        before = set(self.bm.faces)
        outer, inner = [], []
        for i in range(segs + 1):
            t = i / segs
            a = a0 + (a1 - a0) * t
            dip = top_dip * math.sin(math.pi * t) ** 2
            ca, sa = math.cos(a), math.sin(a)
            ry_a = ry_front if (ry_front is not None and sa < 0) else ry
            o_b = self.bm.verts.new((ca * rx, sa * ry_a, z0))
            o_t = self.bm.verts.new((ca * rx, sa * ry_a, z1 - dip))
            i_b = self.bm.verts.new((ca * (rx - thick), sa * (ry_a - thick), z0))
            i_t = self.bm.verts.new((ca * (rx - thick), sa * (ry_a - thick), z1 - dip))
            outer.append((o_b, o_t))
            inner.append((i_b, i_t))
        for k in range(segs):
            (ob0, ot0), (ob1, ot1) = outer[k], outer[k + 1]
            (ib0, it0), (ib1, it1) = inner[k], inner[k + 1]
            self.bm.faces.new((ob0, ob1, ot1, ot0))          # outside
            self.bm.faces.new((ib1, ib0, it0, it1))          # inside
            self.bm.faces.new((ot0, ot1, it1, it0))          # top
            self.bm.faces.new((ob1, ob0, ib0, ib1))          # bottom
        self.bm.faces.new((inner[0][0], outer[0][0], outer[0][1], inner[0][1]))
        self.bm.faces.new((outer[-1][0], inner[-1][0], inner[-1][1], outer[-1][1]))
        self._tag(self._new_faces(before), mat, smooth=True)

    def tube(self, points, radius, mat, segs=8, closed_ends=True):
        """Sweep a circle along a polyline (poles with bends, handles, cables, rails)."""
        before = set(self.bm.faces)
        pts = [Vector(p) for p in points]
        pts = [p for k, p in enumerate(pts) if k == 0 or (p - pts[k - 1]).length > 1e-5]
        if len(pts) < 2:
            return
        rings = []
        u = None
        t_prev = None
        for k, p in enumerate(pts):
            t = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
            if u is None:
                ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
                u = t.cross(ref).normalized()
            else:
                # parallel transport (rotation-minimising frame): no twisted / bow-tie quads at bends
                u = t_prev.rotation_difference(t) @ u
                u = (u - t * u.dot(t)).normalized()
            t_prev = t
            v = t.cross(u).normalized()
            # keep the ring in the bisector plane at bends so the tube keeps its radius
            rings.append([self.bm.verts.new(p + (u * math.cos(2 * math.pi * i / segs) + v * math.sin(2 * math.pi * i / segs)) * radius)
                          for i in range(segs)])
        for a, b in zip(rings, rings[1:]):
            for i in range(segs):
                j = (i + 1) % segs
                self.bm.faces.new((a[i], a[j], b[j], b[i]))
        if closed_ends:
            self.bm.faces.new(rings[0][::-1])
            self.bm.faces.new(rings[-1])
        new = self._new_faces(before)
        self._tag(new, mat, smooth=True)
        for f in new:
            if len(f.verts) > 4:
                f.smooth = False

    def sphere(self, center, radius, mat, segs=12, rings=8, scale=(1, 1, 1), hemi=False):
        before = set(self.bm.faces)
        m = Matrix.Translation(center) @ Matrix.Diagonal((*scale, 1.0))
        bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=rings, radius=radius, matrix=m)
        new = self._new_faces(before)
        if hemi:
            cz = center[2]
            kill = [f for f in new if f.calc_center_median().z < cz - 1e-4]
            bmesh.ops.delete(self.bm, geom=kill, context="FACES")
            new = [f for f in new if f.is_valid]
        self._tag(new, mat, smooth=True)

    def label(self, center, size_xy, mat, rot=(0, 0, 0), double=False):
        """Flat quad facing -Y (TD-004 front) with 0..1 UVs; rot rotates it."""
        before = set(self.bm.faces)
        m = Matrix.Translation(center) @ Euler(rot).to_matrix().to_4x4()
        w, h = size_xy[0] * 0.5, size_xy[1] * 0.5
        vs = [self.bm.verts.new(m @ Vector(p)) for p in ((-w, 0, -h), (w, 0, -h), (w, 0, h), (-w, 0, h))]
        self.bm.faces.new(vs)
        if double:
            vs2 = [self.bm.verts.new(m @ Vector(p)) for p in ((w, 0.0005, -h), (-w, 0.0005, -h), (-w, 0.0005, h), (w, 0.0005, h))]
            self.bm.faces.new(vs2)
        self._tag(self._new_faces(before), mat, uvmode=1)

    def card(self, center, size_xy, mat, rot=(0, 0, 0)):
        """Double-sided foliage/fabric card (world UV)."""
        before = set(self.bm.faces)
        m = Matrix.Translation(center) @ Euler(rot).to_matrix().to_4x4()
        w, h = size_xy[0] * 0.5, size_xy[1] * 0.5
        a = [self.bm.verts.new(m @ Vector(p)) for p in ((-w, 0, -h), (w, 0, -h), (w, 0, h), (-w, 0, h))]
        self.bm.faces.new(a)
        b = [self.bm.verts.new(m @ Vector(p)) for p in ((w, 0.002, -h), (-w, 0.002, -h), (-w, 0.002, h), (w, 0.002, h))]
        self.bm.faces.new(b)
        self._tag(self._new_faces(before), mat)

    # ---------------------------------------------------------------- collision
    def col_box(self, center, size, rot=(0, 0, 0)):
        self.cols.append(("box", center, size, rot))

    def col_exact(self):
        """Street furniture people brush past and shoot around: the drawn triangles are the collision
        (-colonly trimesh, T-QA-27). Replaces the boxes."""
        self.cols = [("exact",) + ((0, 0, 0),) * 3]

    def socket(self, name, loc):
        """Named empty (SOCKET_*) parented to the root; loc in asset metres before grounding."""
        if not name.startswith("SOCKET_"):
            raise ValueError(f"{self.name}: socket names start with SOCKET_ (TD-005), got {name}")
        if not hasattr(self, "sockets"):
            self.sockets = {}
        self.sockets[name] = tuple(loc)

    def col_slab(self, size_xy, top_z):
        """Walkable flat slab, trimesh (-colonly), top exactly at `top_z` (B-PT-01 rule)."""
        self.cols.append(("slab", (0, 0, top_z * 0.5), (size_xy[0], size_xy[1], top_z), (0, 0, 0)))

    # ---------------------------------------------------------------- label atlas
    def _build_label_atlas(self):
        """Shelf-pack all labels into one power-of-two atlas; returns UV rects (u0, v0, u1, v1)."""
        pad = 4
        width = 1024 if max(l[4] for l in self.labels) > 512 or len(self.labels) > 4 else 512
        x = y = shelf_h = 0
        places = []
        for (_n, _t, _fg, _bg, w, h) in self.labels:
            w, h = min(w, width), h
            if x + w > width:
                x, y, shelf_h = 0, y + shelf_h + pad, 0
            places.append((x, y, w, h))
            x += w + pad
            shelf_h = max(shelf_h, h)
        height = 1
        while height < y + shelf_h:
            height *= 2
        atlas = np.zeros((height, width, 4), np.float32)
        atlas[:, :, 3] = 1.0
        rects = []
        for (n, t, fg, bg, w, h), (px, py, pw, ph) in zip(self.labels, places):
            img = text_image(t, fg, bg, pw, ph)                     # bottom-up rows
            # atlas rows are bottom-up too: place label rows from the top of the atlas downwards
            r0 = height - py - ph
            atlas[r0:r0 + ph, px:px + pw, :] = img
            rects.append(((px + 0.5) / width, (r0 + 0.5) / height, (px + pw - 0.5) / width, (r0 + ph - 0.5) / height))
        tag = self.name.split("_", 1)[1]
        img = PBR.pack_np_image(f"T_Prop_{tag}_Labels_D", atlas, False, "JPEG", 90)
        m = self.mats[self.mat_index["__labels__"]]
        new = PBR.make_pbr_material(m.name + "_tmp", img, None, None, roughness=0.45, metallic=0.0)
        name = m.name
        self.mats[self.mat_index["__labels__"]] = new
        bpy.data.materials.remove(m)
        new.name = name
        return rects

    # ---------------------------------------------------------------- finish
    def finish(self, repo_root, ground=True, before_save=None):
        """Build the mesh object(s) + collision and save Blender/Source/<cat>/<name>/<name>.blend.
        Parts (P.part(...)) become separate objects named after the part (Frame, Slide, ...).
        before_save(P, objects) may add sockets/rigs before the file is written."""
        parts = getattr(self, "_parts", {"__main__": (self.bm, self.uvmode, self.label_id)})
        all_verts = [v for (bm, _u, _l) in parts.values() for v in bm.verts]
        # No global recalc_face_normals: primitives are built with outward winding, and a recalc
        # flips isolated label quads / two-sided cards (they would vanish under back-face culling).
        zmin = min(v.co.z for v in all_verts) if ground else 0.0
        if ground and abs(zmin) > 1e-6:
            for v in all_verts:
                v.co.z -= zmin
        # T-NY-01: an asset that deliberately reaches below grade (stairwell) keeps its origin at
        # grade and declares how deep it goes - the validator allows exactly that much.
        below = 0.0 if ground else max(0.0, -min(v.co.z for v in all_verts))
        rects = self._build_label_atlas() if self.labels else []
        objects = {}
        tris = 0
        for pname, (bm, uvl, lid) in parts.items():
            if not bm.faces:
                bm.free()
                continue
            if self.name == 'SM_NY_Bldg_Bank' and not (__debug__ and os.getenv('UW_BROOKLYN_PBR_SABOTAGE') == 'caps'):
                # The portico's 16-sided caps otherwise prevent tangent export
                # for the entire mesh, including the limestone normal map.
                caps = [face for face in bm.faces if len(face.verts) > 4]
                if caps:
                    bmesh.ops.triangulate(bm, faces=caps)
            uv0 = bm.loops.layers.uv.new("UVMap")
            for f in bm.faces:
                if f[uvl] >= 2:                 # a leaf card: one of the four twigs, corners in order
                    q = f[uvl] - 2
                    for lp, (u, v) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                        lp[uv0].uv = ((q % 2 + u) * 0.5, (q // 2 + v) * 0.5)
                elif f[uvl] < 0:                # strip n of a label that bends around a body (armor.patch)
                    n, k = divmod(-f[uvl], 64)
                    u0, v0, u1, v1 = rects[f[lid]] if f[lid] >= 0 else (0.0, 0.0, 1.0, 1.0)
                    for lp, (u, v) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                        lp[uv0].uv = (u0 + (u1 - u0) * (n + u) / k, v0 + (v1 - v0) * v)
                elif f[uvl] == 1:
                    _fit_uv(f, uv0, rects[f[lid]] if f[lid] >= 0 else None)
                else:
                    _world_uv(f, uv0, _tile_for(self.mats[f.material_index]))
            oname = f"{self.name}_Mesh" if pname == "__main__" else pname
            if pname.startswith("Leaves"):
                oname = f"{self.name}_{pname}"
            me = bpy.data.meshes.new(oname)
            bm.to_mesh(me)
            bm.free()
            ob = bpy.data.objects.new(oname, me)
            bpy.context.scene.collection.objects.link(ob)
            ob.parent = self.root
            for m in self.mats:
                me.materials.append(m)
            ob["uw_allow_uv_overlap"] = 1        # UV0 tiles on purpose (world-space texel density)
            if "leaf_normal" in me.attributes:   # light the crown as one body
                normals = [tuple(d.vector) for d in me.attributes["leaf_normal"].data]
                me.attributes.remove(me.attributes["leaf_normal"])
                me.normals_split_custom_set_from_vertices(normals)
            _lightmap_uv(ob)
            objects[pname] = ob
            if below > 0.0:
                ob["uw_below_grade_m"] = round(below + 0.01, 3)
            tris += sum(len(pg.vertices) - 2 for pg in me.polygons)
        if self.name == 'SM_NY_Bldg_Bank':
            main = objects['__main__']
            distances = (0., 40., 100., 300.)
            for level in range(3):
                obj = main if level == 0 else objects[f'{main.name}_LOD{level}']
                if level:
                    obj.parent = main
                obj['uw_lod'] = level
                obj['uw_visibility_range'] = list(distances[level:level + 2])
                if obj.data.validate(clean_customdata=False):
                    raise ValueError(f'{obj.name}: invalid bank mesh before export')
        if "Leaves" in objects:                  # T-LOOK-13: levels of detail made from the same crown
            distances = (0.0, 40.0, 100.0, 450.0)
            for level in range(3):
                obj = objects["Leaves" + (f"_LOD{level}" if level else "")]
                if level:
                    obj.parent = objects["Leaves"]
                obj["uw_lod"] = level
                obj["uw_visibility_range"] = list(distances[level:level + 2])
        for i, (kind, c, s, r) in enumerate(self.cols):
            if kind == "exact":
                cme = bpy.data.meshes.new(f"UCX_{self.name}-colonly")
                cbm = bmesh.new()
                for part, ob in objects.items():
                    if not part.startswith("Leaves") and not part.endswith("_Wires") and ("uw_lod" not in ob or ob["uw_lod"] == 0):
                        cbm.from_mesh(ob.data)
                # Label cards lie on a body that is solid already; open ends (wire, domes) get a lid.
                bmesh.ops.delete(cbm, geom=[f for f in cbm.faces if all(e.is_boundary for e in f.edges)], context="FACES")
                bmesh.ops.holes_fill(cbm, edges=[e for e in cbm.edges if e.is_boundary], sides=0)
                for layers in (cbm.loops.layers.uv, cbm.faces.layers.int):
                    for layer in list(layers.values()):
                        layers.remove(layer)
                for f in cbm.faces:
                    f.material_index = 0
                cbm.to_mesh(cme)
                cbm.free()
                co = bpy.data.objects.new(cme.name, cme)
                bpy.context.scene.collection.objects.link(co)
                co.parent = self.root
                continue
            cz = c[2] - (zmin if ground and kind != "slab" else 0.0)
            hint = "-colonly" if kind == "slab" else "-convcolonly"
            cname = f"UCX_{self.name}_{i:02d}{hint}"
            cbm = bmesh.new()
            place = Matrix.Translation((c[0], c[1], cz)) @ Euler(r).to_matrix().to_4x4() @ Matrix.Diagonal((*s, 1.0))
            bmesh.ops.create_cube(cbm, size=1.0, matrix=place)
            cme = bpy.data.meshes.new(cname)
            cbm.to_mesh(cme)
            cbm.free()
            co = bpy.data.objects.new(cname, cme)
            bpy.context.scene.collection.objects.link(co)
            co.parent = self.root
        for sname, loc in getattr(self, "sockets", {}).items():
            so = bpy.data.objects.new(sname, None)
            bpy.context.scene.collection.objects.link(so)
            so.parent = self.root
            so.location = (loc[0], loc[1], loc[2] - (zmin if ground else 0.0))
        if self.missing_textures:
            raise RuntimeError(f"{self.name}: CC0 texture sets missing in cache: {sorted(set(self.missing_textures))} "
                               f"(run Tools/underworld_pipeline/fetch_sources.py --groups props)")
        if before_save:
            before_save(self, objects)
        p = os.path.join(repo_root, "Blender", "Source", self.category, self.name, f"{self.name}.blend")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=p, compress=True)
        print(f"[PROPS] saved {os.path.relpath(p, repo_root)} ({tris} tris, {len(self.mats)} materials, "
              f"{len(objects)} part(s), {len(self.cols)} collision)")
        return p


# -------------------------------------------------------------------- helpers
def _pascal(key):
    return "".join(w.capitalize() for w in key.replace("-", "_").split("_"))


def _load(path, size, non_color, fallback):
    if not path:
        a = np.ones((size, size, 4), np.float32)
        a[:, :, :len(fallback)] = np.array(fallback, np.float32)
        return a
    return PBR.load_image_np(path, (size, size), non_color)


def _tile_for(mat):
    key = mat.name[len("M_Prop_"):] if mat.name.startswith("M_Prop_") else ""
    for k, v in MATERIALS.items():
        if _pascal(k) == key:
            return float(v[2])
    return 1.0


def _world_uv(f, layer, tile):
    n = f.normal
    ax = max(range(3), key=lambda i: abs(n[i]))
    for loop in f.loops:
        co = loop.vert.co
        if ax == 0:
            u, v = co.y * (1 if n.x > 0 else -1), co.z
        elif ax == 1:
            u, v = co.x * (-1 if n.y > 0 else 1), co.z
        else:
            u, v = co.x, co.y * (1 if n.z > 0 else -1)
        loop[layer].uv = (u / tile, v / tile)


def _fit_uv(f, layer, rect=None):
    """0..1 UVs over the face, oriented so text reads correctly: u = world-up x normal (side
    faces) or +X (top/bottom faces), v = normal x u. Independent of vertex order."""
    n = f.normal.normalized()
    up = Vector((0, 0, 1))
    if abs(n.z) > 0.9:
        u_ax = Vector((1, 0, 0)) if n.z > 0 else Vector((-1, 0, 0))
    else:
        u_ax = up.cross(n).normalized()
    v_ax = n.cross(u_ax).normalized()
    us = [l.vert.co.dot(u_ax) for l in f.loops]
    vs = [l.vert.co.dot(v_ax) for l in f.loops]
    umin, vmin = min(us), min(vs)
    du, dv = (max(us) - umin) or 1.0, (max(vs) - vmin) or 1.0
    u0, v0, u1, v1 = rect or (0.0, 0.0, 1.0, 1.0)
    for l, uu, vv in zip(f.loops, us, vs):
        l[layer].uv = (u0 + (u1 - u0) * (uu - umin) / du, v0 + (v1 - v0) * (vv - vmin) / dv)


def _lightmap_uv(ob):
    me = ob.data
    lm = me.uv_layers.new(name="UVMap_Lightmap")
    me.uv_layers.active = lm
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    me.uv_layers.active = me.uv_layers["UVMap"]
    me.uv_layers["UVMap"].active_render = True


def text_image(text, fg_hex, bg_hex, w, h):
    """RGBA float image with centred text (DejaVu/Liberation from the system; original wording only)."""
    from PIL import Image, ImageDraw, ImageFont
    fg = tuple(int(fg_hex[i:i + 2], 16) for i in (0, 2, 4))
    bg = tuple(int(bg_hex[i:i + 2], 16) for i in (0, 2, 4))
    img = Image.new("RGB", (w, h), bg)
    d = ImageDraw.Draw(img)
    font_path = None
    for fd in FONT_DIRS:
        for fn in ("DejaVuSans-Bold.ttf", "LiberationSans-Bold.ttf", "FreeSansBold.ttf"):
            if os.path.isfile(os.path.join(fd, fn)):
                font_path = os.path.join(fd, fn)
                break
        if font_path:
            break
    lines = text.split("\\n")
    size = int(h * 0.62 / max(1, len(lines)))
    while True:
        font = ImageFont.truetype(font_path, size) if font_path else ImageFont.load_default()
        widths = [d.textlength(l, font=font) for l in lines]
        if max(widths) <= w * 0.9 or size <= 8 or not font_path:
            break
        size -= 2
    border = max(2, h // 32)
    d.rectangle([border, border, w - 1 - border, h - 1 - border], outline=fg, width=max(1, border // 2))
    total = size * len(lines) * 1.15
    y = (h - total) / 2
    for l, lw in zip(lines, widths):
        d.text(((w - lw) / 2, y), l, fill=fg, font=font)
        y += size * 1.15
    arr = np.asarray(img, dtype=np.float32) / 255.0
    arr = arr[::-1, :, :]                    # Blender pixel rows start at the bottom
    return np.concatenate([arr, np.ones((h, w, 1), np.float32)], axis=2)
