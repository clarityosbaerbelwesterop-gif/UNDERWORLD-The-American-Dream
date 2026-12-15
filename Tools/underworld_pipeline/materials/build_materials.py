"""Own material library generator (T-LOOK-OWN-TEXTURES P1).
Generates seamless 2K/1K PBR materials from procedural noise - no external scans.
Each material: height-first -> normal/AO/curvature/wear -> albedo/roughness/metallic + .tres
"""
import os
import sys
import numpy as np
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__))
TOOLS_DIR = os.path.abspath(os.path.join(HERE, "..", ".."))
REPO_ROOT = os.path.abspath(os.path.join(TOOLS_DIR, ".."))
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

import bpy
from mathutils import Vector

from underworld_pipeline.characters import pbr_textures as PBR  # noqa: E402


# =============================================================================
# Seamless noise utilities (wrapped FBM / FFT-style)
# =============================================================================

def _wrap_coords(shape):
    """Generate wrapped coordinate grids for seamless sampling."""
    h, w = shape
    y = np.arange(h, dtype=np.float32)
    x = np.arange(w, dtype=np.float32)
    # Normalized coordinates [0, 1)
    yy, xx = np.meshgrid(y / h, x / w, indexing="ij")
    return xx, yy


def _value_noise_2d(shape, frequency=1.0, seed=0):
    """Seamless value noise using wrapped lattice gradients."""
    rng = np.random.RandomState(seed)
    # Permutation table
    perm = np.arange(256, dtype=np.int32)
    rng.shuffle(perm)
    perm = np.tile(perm, 2)
    
    h, w = shape
    xx, yy = _wrap_coords(shape)
    
    # Scale coordinates by frequency
    fx = xx * frequency
    fy = yy * frequency
    
    # Integer and fractional parts (wrapped)
    ix = (fx.astype(np.int32)) & 255
    iy = (fy.astype(np.int32)) & 255
    fx = fx - np.floor(fx)
    fy = fy - np.floor(fy)
    
    # Smoothstep interpolation
    u = fx * fx * (3.0 - 2.0 * fx)
    v = fy * fy * (3.0 - 2.0 * fy)
    
    # Hash gradients
    def hash2d(ix_, iy_):
        return perm[(perm[ix_] + iy_) & 255] / 255.0 * 2.0 - 1.0
    
    g00 = hash2d(ix, iy)
    g10 = hash2d((ix + 1) & 255, iy)
    g01 = hash2d(ix, (iy + 1) & 255)
    g11 = hash2d((ix + 1) & 255, (iy + 1) & 255)
    
    # Dot products
    d00 = g00 * fx + g00 * fy  # Simplified gradient
    d10 = g10 * (fx - 1) + g10 * fy
    d01 = g01 * fx + g01 * (fy - 1)
    d11 = g11 * (fx - 1) + g11 * (fy - 1)
    
    # Interpolate
    return (d00 * (1 - u) + d10 * u) * (1 - v) + (d01 * (1 - u) + d11 * u) * v


def _fbm_noise(shape, octaves=5, persistence=0.5, lacunarity=2.0, seed=0):
    """Fractal Brownian Motion with seamless wrapping."""
    h, w = shape
    result = np.zeros((h, w), dtype=np.float32)
    amplitude = 1.0
    frequency = 1.0
    max_amplitude = 0.0
    
    for i in range(octaves):
        result += amplitude * _value_noise_2d(shape, frequency, seed + i * 1000)
        max_amplitude += amplitude
        amplitude *= persistence
        frequency *= lacunarity
    
    return result / max_amplitude


def _periodic_noise_fft(shape, scale=1.0, seed=0):
    """FFT-based periodic noise - perfectly seamless."""
    rng = np.random.RandomState(seed)
    h, w = shape
    # White noise in frequency domain
    noise_f = rng.normal(0, 1, (h, w)) + 1j * rng.normal(0, 1, (h, w))
    # Force DC component to 0
    noise_f[0, 0] = 0
    # Apply frequency falloff
    yy, xx = np.meshgrid(np.fft.fftfreq(h), np.fft.fftfreq(w), indexing="ij")
    freq = np.sqrt(xx**2 + yy**2)
    freq[0, 0] = 1.0  # Avoid division by zero
    # Pink noise falloff (1/f)
    noise_f = noise_f / (freq ** 0.5 + 1e-6)
    # Inverse FFT
    noise = np.fft.ifft2(noise_f).real
    # Normalize
    noise = (noise - noise.min()) / (noise.max() - noise.min() + 1e-6)
    return noise.astype(np.float32)


def _voronoi_toroidal(shape, num_cells=16, seed=0):
    """Voronoi noise on a torus (seamless)."""
    rng = np.random.RandomState(seed)
    h, w = shape
    # Cell centers
    centers_x = rng.uniform(0, w, num_cells)
    centers_y = rng.uniform(0, h, num_cells)
    
    yy, xx = np.meshgrid(np.arange(h), np.arange(w), indexing="ij")
    
    min_dist = np.full((h, w), np.inf, dtype=np.float32)
    
    for cx, cy in zip(centers_x, centers_y):
        # Toroidal distance
        dx = np.abs(xx - cx)
        dy = np.abs(yy - cy)
        dx = np.minimum(dx, w - dx)
        dy = np.minimum(dy, h - dy)
        dist = np.sqrt(dx**2 + dy**2)
        min_dist = np.minimum(min_dist, dist)
    
    # Normalize
    max_d = np.sqrt((w/2)**2 + (h/2)**2)
    return min_dist / max_d


# =============================================================================
# Height -> Map derivations
# =============================================================================

def _normal_from_height(height, strength=1.0):
    """Derive normal map from height field using Sobel filter."""
    # Sobel kernels
    kx = np.array([[-1, 0, 1], [-2, 0, 2], [-1, 0, 1]], dtype=np.float32)
    ky = np.array([[-1, -2, -1], [0, 0, 0], [1, 2, 1]], dtype=np.float32)
    
    # Wrapped convolution (pad with wrap mode)
    hp = np.pad(height, 1, mode="wrap")
    
    gx = np.zeros_like(height)
    gy = np.zeros_like(height)
    
    for i in range(3):
        for j in range(3):
            gx += kx[i, j] * hp[i:i+height.shape[0], j:j+height.shape[1]]
            gy += ky[i, j] * hp[i:i+height.shape[0], j:j+height.shape[1]]
    
    gx *= strength
    gy *= strength
    
    # Normal in tangent space: (-gx, -gy, 1) normalized
    # Note: gx is positive for rightward slope, so normal X = -gx
    # gy is positive for upward slope, so normal Y = -gy (in OpenGL tangent space)
    nx = -gx
    ny = -gy
    nz = np.ones_like(height)
    
    # Normalize
    norm = np.sqrt(nx*nx + ny*ny + nz*nz)
    nx = nx / norm
    ny = ny / norm
    nz = nz / norm
    
    # Map from [-1, 1] to [0, 1] for storage
    normal = np.stack([
        nx * 0.5 + 0.5,
        ny * 0.5 + 0.5,
        nz * 0.5 + 0.5
    ], axis=2)
    
    return np.clip(normal, 0.0, 1.0)


def _ao_from_height(height, radius=16, samples=8):
    """Ambient occlusion from height field using horizon-based method."""
    h, w = height.shape
    ao = np.ones((h, w), dtype=np.float32)
    
    # Multi-scale AO
    for scale in [radius, radius // 2, radius // 4]:
        if scale < 2:
            continue
        for angle in np.linspace(0, 2*np.pi, samples, endpoint=False):
            dx = int(np.round(np.cos(angle) * scale))
            dy = int(np.round(np.sin(angle) * scale))
            if dx == 0 and dy == 0:
                continue
            # Wrapped shift
            shifted = np.roll(np.roll(height, dy, axis=0), dx, axis=1)
            diff = shifted - height
            # Horizon angle
            horiz = np.arctan2(diff, scale)
            ao = np.minimum(ao, 0.5 + 0.5 * horiz / (np.pi/4))
    
    return np.clip(ao, 0.0, 1.0)


def _curvature_from_height(height):
    """Curvature (Laplacian) for edge wear and cavity dirt."""
    # Laplacian kernel
    lap = np.array([[0, 1, 0], [1, -4, 1], [0, 1, 0]], dtype=np.float32)
    hp = np.pad(height, 1, mode="wrap")
    
    curv = np.zeros_like(height)
    for i in range(3):
        for j in range(3):
            curv += lap[i, j] * hp[i:i+height.shape[0], j:j+height.shape[1]]
    
    # Positive = convex (edges), negative = concave (cavities)
    return curv


def _macro_mask(shape, scale=0.05, seed=0):
    """Low-frequency macro variation mask (large stains, patches)."""
    return _fbm_noise(shape, octaves=3, persistence=0.5, lacunarity=2.0, seed=seed) * scale


# =============================================================================
# Material generators
# =============================================================================

def _make_material_dir(repo_root, mat_id):
    """Create output directory for a material."""
    out_dir = Path(repo_root) / "Assets" / "Materials" / "Own" / f"MAT_{mat_id}"
    out_dir.mkdir(parents=True, exist_ok=True)
    return out_dir


def _save_texture(out_dir, name, arr, non_color=False, file_format="PNG", jpeg_quality=90):
    """Save texture array to file and return packed Blender image."""
    if arr.ndim == 2:
        arr = np.stack([arr]*3, axis=2)
    if arr.shape[2] == 3:
        arr = np.concatenate([arr, np.ones_like(arr[:, :, :1])], axis=2)
    
    # Save to output directory using PIL (like height map)
    from PIL import Image
    u8 = np.clip(arr * 255.0 + 0.5, 0.0, 255.0).astype(np.uint8)
    # Blender's pixel buffer is bottom-up; PNG/JPEG are top-down.
    u8 = u8[::-1]
    if file_format == "JPEG":
        pil_img = Image.fromarray(u8[:, :, :3], mode="RGB")
        pil_img.save(out_dir / f"{name}.jpg", format="JPEG", quality=int(jpeg_quality), subsampling=0)
    else:
        if arr.shape[2] == 4:
            pil_img = Image.fromarray(u8, mode="RGBA")
        else:
            pil_img = Image.fromarray(u8[:, :, :3], mode="RGB")
        pil_img.save(out_dir / f"{name}.png", format="PNG", compress_level=6)
    
    # Also create packed Blender image for potential in-session use
    return PBR.pack_np_image(name, arr, non_color, file_format, jpeg_quality)


def _write_tres(out_dir, mat_id, tile_m, albedo_img, normal_img, orm_img):
    """Write Godot StandardMaterial3D .tres file."""
    tres_path = out_dir / f"MAT_{mat_id}.tres"
    content = f"""[gd_resource type="Material" load_steps=4 format=3 uid=uid://{mat_id.lower()}]

[ext_resource type="Texture2D" path="res://Assets/Materials/Own/MAT_{mat_id}/MAT_{mat_id}_albedo.png" id="1_albedo"]
[ext_resource type="Texture2D" path="res://Assets/Materials/Own/MAT_{mat_id}/MAT_{mat_id}_normal.png" id="2_normal"]
[ext_resource type="Texture2D" path="res://Assets/Materials/Own/MAT_{mat_id}/MAT_{mat_id}_orm.png" id="3_orm"]

[resource]
resource_name = "M_{mat_id}"
render_priority = 0
transparent = false
double_sided = false
cull_mode = 0
diffuse_mode = 0
specular_mode = 0
blend_mode = 0
depth_draw_mode = 0
grow = 0
heightmap_scale = 0.0
heightmap_deep_parallax_min_layers = 8
heightmap_deep_parallax_max_layers = 32
heightmap_deep_parallax_flip = false
albedo_texture = ExtResource("1_albedo")
normal_texture = ExtResource("2_normal")
orm_texture = ExtResource("3_orm")
uv1_scale = Vector2(1.0 / {tile_m:.6f}, 1.0 / {tile_m:.6f})
uv2_scale = Vector2(1, 1)
"""
    tres_path.write_text(content)
    print(f"[MAT] wrote {tres_path}")


def _gen_height_asphalt_worn(shape, seed=0):
    """Asphalt: aggregate speckle, polished tyre lanes, tar crack veins, patch seams."""
    h = _fbm_noise(shape, octaves=6, persistence=0.5, lacunarity=2.0, seed=seed) * 0.3
    # Aggregate speckle (high freq)
    h += _periodic_noise_fft(shape, scale=0.1, seed=seed+100) * 0.15
    # Tyre lanes (directional wear)
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    lanes = np.sin(yy * 0.02) * 0.5 + 0.5
    lanes = np.where(lanes > 0.7, lanes * 0.3, 0)
    h += lanes * 0.2
    # Tar crack veins (Voronoi edges)
    vor = _voronoi_toroidal(shape, num_cells=32, seed=seed+200)
    h += (1.0 - vor) * 0.15
    # Patch seams
    seams = _periodic_noise_fft(shape, scale=0.05, seed=seed+300)
    seams = np.where(seams > 0.9, seams * 0.5, 0)
    h += seams * 0.1
    return np.clip(h, 0.0, 1.0)


def _gen_height_asphalt_patch(shape, seed=0):
    """Asphalt patch: darker repair squares/trenches."""
    h = _fbm_noise(shape, octaves=4, persistence=0.5, lacunarity=2.0, seed=seed) * 0.2
    # Square patches
    grid = _voronoi_toroidal(shape, num_cells=8, seed=seed+100)
    h += (1.0 - grid) * 0.3
    # Trench lines
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    trenches = np.where((xx % 64 < 3) | (yy % 64 < 3), 0.4, 0)
    h += trenches
    return np.clip(h, 0.0, 1.0)


def _gen_height_sidewalk_slab(shape, seed=0):
    """Sidewalk: 1.5m slab grid, expansion joints, gum/stain blobs, edge chips."""
    h = _fbm_noise(shape, octaves=5, persistence=0.5, lacunarity=2.0, seed=seed) * 0.2
    # Slab grid (expansion joints)
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    joints = np.where((xx % 128 < 2) | (yy % 128 < 2), 0.5, 0)
    h += joints
    # Gum/stain blobs (Voronoi)
    vor = _voronoi_toroidal(shape, num_cells=20, seed=seed+100)
    blobs = np.where(vor < 0.15, (0.15 - vor) * 2, 0)
    h += blobs * 0.3
    # Edge chips
    edge = np.minimum(xx, shape[1] - xx) / shape[1] * 2
    edge = np.minimum(edge, np.minimum(yy, shape[0] - yy) / shape[0] * 2)
    h += (1.0 - edge) * 0.2 * (np.random.RandomState(seed+200).random(shape) > 0.95)
    return np.clip(h, 0.0, 1.0)


def _gen_height_curb_granite(shape, seed=0):
    """Curb: chipped top edge, tyre rub, paint wear variant."""
    h = _fbm_noise(shape, octaves=5, persistence=0.5, lacunarity=2.0, seed=seed) * 0.25
    # Chipped top edge
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    edge_chip = np.where(yy < shape[0] * 0.1, 
                         _periodic_noise_fft(shape, scale=0.2, seed=seed+100) * 0.5, 0)
    h += edge_chip
    # Tyre rub (horizontal streaks)
    tyre = np.sin(xx * 0.05) * 0.5 + 0.5
    h += (tyre > 0.8) * 0.15
    # Paint wear (yellow/red)
    paint = _voronoi_toroidal(shape, num_cells=12, seed=seed+200)
    h += (paint < 0.1) * 0.2
    return np.clip(h, 0.0, 1.0)


def _gen_height_stucco(shape, seed=0, variant=0):
    """Stucco: trowel relief, hairline cracks, water streaks, peeled patches."""
    h = _fbm_noise(shape, octaves=6, persistence=0.5, lacunarity=2.0, seed=seed+variant*100) * 0.2
    # Trowel marks (directional)
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    trowel = np.sin(xx * 0.03 + yy * 0.01) * 0.5 + 0.5
    h += (trowel - 0.5) * 0.15
    # Hairline cracks
    cracks = _voronoi_toroidal(shape, num_cells=64, seed=seed+100+variant*100)
    h += (1.0 - cracks) * 0.2
    # Water streaks (vertical)
    streaks = np.exp(-((xx % 256 - 128) / 30)**2) * 0.3
    h += streaks * (_periodic_noise_fft(shape, scale=0.1, seed=seed+200) > 0.7)
    # Peeled patches
    peel = _voronoi_toroidal(shape, num_cells=16, seed=seed+300)
    h += np.where(peel < 0.08, (0.08 - peel) * 3, 0) * 0.25
    return np.clip(h, 0.0, 1.0)


def _gen_height_brick(shape, seed=0, ny_variant=False):
    """Brick: per-brick colour jitter, mortar recess, efflorescence, soot."""
    h = _fbm_noise(shape, octaves=4, persistence=0.5, lacunarity=2.0, seed=seed) * 0.15
    # Brick grid (mortar lines)
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    # Standard brick: ~215mm x 65mm, mortar ~10mm -> ~12 bricks per meter
    # At 2m tile = 24 bricks, 2048/24 = ~85 px per brick
    mortar_v = np.where(yy % 85 < 4, 0.4, 0)
    mortar_h = np.where(xx % 170 < 4, 0.4, 0)  # Staggered every other row
    # Stagger rows
    row = (yy // 85) % 2
    mortar_h = np.where(row == 0, mortar_h, np.where(xx % 170 < 4, 0.4, 0))
    h += np.maximum(mortar_v, mortar_h)
    # Efflorescence (white salt deposits on brick faces)
    efflo = _voronoi_toroidal(shape, num_cells=32, seed=seed+100)
    h += np.where(efflo < 0.05, (0.05 - efflo) * 5, 0) * 0.2
    # Soot (dark streaks)
    soot = _fbm_noise(shape, octaves=3, persistence=0.5, lacunarity=2.0, seed=seed+200) * 0.2
    h -= soot * 0.1
    return np.clip(h, 0.0, 1.0)


def _gen_height_concrete_wall(shape, seed=0):
    """Concrete wall: form-tie holes, board marks, rust streaks."""
    h = _fbm_noise(shape, octaves=5, persistence=0.5, lacunarity=2.0, seed=seed) * 0.15
    # Board marks (horizontal)
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    boards = np.sin(yy * 0.01) * 0.5 + 0.5
    h += (boards - 0.5) * 0.2
    # Form-tie holes (periodic grid)
    ties = np.where((xx % 128 < 8) & (yy % 128 < 8), 0.6, 0)
    h -= ties * 0.3  # Holes are negative height
    # Rust streaks (vertical, from tie holes)
    rust = np.exp(-((xx % 128 - 64) / 10)**2) * 0.4
    h += rust * (_periodic_noise_fft(shape, scale=0.05, seed=seed+100) > 0.6)
    return np.clip(h, 0.0, 1.0)


def _gen_height_roof_gravel(shape, seed=0):
    """Roof gravel: small stones, tar patches."""
    h = _fbm_noise(shape, octaves=6, persistence=0.5, lacunarity=2.0, seed=seed) * 0.2
    # Gravel stones (Voronoi)
    vor = _voronoi_toroidal(shape, num_cells=200, seed=seed+100)
    h += (1.0 - vor) * 0.4
    # Tar patches
    tar = _voronoi_toroidal(shape, num_cells=20, seed=seed+200)
    h += np.where(tar < 0.15, (0.15 - tar) * 2, 0) * 0.2
    return np.clip(h, 0.0, 1.0)


def _gen_height_roof_tile(shape, seed=0):
    """Roof tile: curved tile profiles, mortar ridges."""
    h = _fbm_noise(shape, octaves=4, persistence=0.5, lacunarity=2.0, seed=seed) * 0.1
    # Tile profiles (curved)
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    tile_curve = np.sin(yy * 0.02) * 0.5 + 0.5
    h += tile_curve * 0.3
    # Mortar ridges
    mortar = np.where(yy % 100 < 3, 0.5, 0)
    h += mortar
    return np.clip(h, 0.0, 1.0)


def _gen_height_window_frame(shape, seed=0):
    """Window frame: metal/painted wood profile."""
    h = np.zeros(shape, dtype=np.float32)
    # Frame profile (rectangular with inner recess)
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    cx, cy = shape[1] // 2, shape[0] // 2
    # Outer frame
    frame_w = shape[1] // 8
    frame_h = shape[0] // 8
    in_frame = (np.abs(xx - cx) < frame_w) | (np.abs(yy - cy) < frame_h)
    in_inner = (np.abs(xx - cx) < frame_w * 0.7) & (np.abs(yy - cy) < frame_h * 0.7)
    h += np.where(in_frame & ~in_inner, 0.5, 0)
    h += np.where(in_inner, 0.2, 0)
    # Add noise
    h += _fbm_noise(shape, octaves=4, persistence=0.5, lacunarity=2.0, seed=seed) * 0.1
    return np.clip(h, 0.0, 1.0)


def _gen_height_window_glass(shape, seed=0):
    """Dirty glass: dust gradient bottom-up, streaks."""
    h = np.zeros(shape, dtype=np.float32)
    yy, xx = np.meshgrid(np.arange(shape[0]), np.arange(shape[1]), indexing="ij")
    # Dust gradient (more at bottom)
    dust = 1.0 - yy / shape[0]
    h += dust * 0.3
    # Streaks (vertical)
    streaks = _periodic_noise_fft(shape, scale=0.02, seed=seed+100)
    h += np.where(streaks > 0.9, (streaks - 0.9) * 5, 0) * 0.2
    return np.clip(h, 0.0, 1.0)


def _gen_height_metal_painted(shape, seed=0):
    """Painted metal: chipped paint over primer over steel."""
    h = _fbm_noise(shape, octaves=5, persistence=0.5, lacunarity=2.0, seed=seed) * 0.15
    # Paint chips (Voronoi)
    chips = _voronoi_toroidal(shape, num_cells=40, seed=seed+100)
    h += np.where(chips < 0.08, (0.08 - chips) * 4, 0) * 0.3
    # Scratches
    scratches = _periodic_noise_fft(shape, scale=0.01, seed=seed+200)
    h += np.where(scratches > 0.95, (scratches - 0.95) * 20, 0) * 0.1
    return np.clip(h, 0.0, 1.0)


def _gen_height_carpaint(shape, seed=0):
    """Car paint: orange peel, clear coat depth."""
    h = _fbm_noise(shape, octaves=5, persistence=0.5, lacunarity=2.0, seed=seed) * 0.08
    # Orange peel (high freq)
    h += _periodic_noise_fft(shape, scale=0.05, seed=seed+100) * 0.12
    # Flake (metallic sparkle - simulated as tiny highlights)
    flake = _voronoi_toroidal(shape, num_cells=500, seed=seed+200)
    h += np.where(flake < 0.005, 0.5, 0) * 0.1
    return np.clip(h, 0.0, 1.0)


# =============================================================================
# Main material build function
# =============================================================================

MATERIAL_SPECS = {
    # 2K world materials (near-field)
    "Asphalt_Worn":       {"size": 2048, "tile_m": 4.0, "gen_height": _gen_height_asphalt_worn,       "albedo_range": (0.07, 0.11), "rough_range": (0.82, 0.92), "metallic": 0.0},
    "Asphalt_Patch":      {"size": 2048, "tile_m": 4.0, "gen_height": _gen_height_asphalt_patch,      "albedo_range": (0.05, 0.08), "rough_range": (0.75, 0.88), "metallic": 0.0},
    "Sidewalk_Slab":      {"size": 2048, "tile_m": 3.0, "gen_height": _gen_height_sidewalk_slab,      "albedo_range": (0.28, 0.40), "rough_range": (0.75, 0.90), "metallic": 0.0},
    "Curb_Granite":       {"size": 2048, "tile_m": 2.0, "gen_height": _gen_height_curb_granite,       "albedo_range": (0.20, 0.30), "rough_range": (0.60, 0.80), "metallic": 0.0},
    "Stucco_Cream":       {"size": 2048, "tile_m": 3.0, "gen_height": lambda s, seed: _gen_height_stucco(s, seed, 0), "albedo_range": (0.35, 0.60), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Stucco_Peach":       {"size": 2048, "tile_m": 3.0, "gen_height": lambda s, seed: _gen_height_stucco(s, seed, 1), "albedo_range": (0.35, 0.60), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Stucco_Sand":        {"size": 2048, "tile_m": 3.0, "gen_height": lambda s, seed: _gen_height_stucco(s, seed, 2), "albedo_range": (0.35, 0.60), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Stucco_Mint":        {"size": 2048, "tile_m": 3.0, "gen_height": lambda s, seed: _gen_height_stucco(s, seed, 3), "albedo_range": (0.35, 0.60), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Brick_Red":          {"size": 2048, "tile_m": 2.0, "gen_height": lambda s, seed: _gen_height_brick(s, seed, False), "albedo_range": (0.15, 0.25), "rough_range": (0.80, 0.92), "metallic": 0.0},
    "Brick_NY":           {"size": 2048, "tile_m": 2.0, "gen_height": lambda s, seed: _gen_height_brick(s, seed, True),  "albedo_range": (0.12, 0.20), "rough_range": (0.80, 0.92), "metallic": 0.0},
    "Concrete_Wall":      {"size": 2048, "tile_m": 3.0, "gen_height": _gen_height_concrete_wall,      "albedo_range": (0.30, 0.45), "rough_range": (0.80, 0.95), "metallic": 0.0},
    "Window_Frame":       {"size": 2048, "tile_m": 1.0, "gen_height": _gen_height_window_frame,       "albedo_range": (0.10, 0.50), "rough_range": (0.35, 0.70), "metallic": 0.5},
    "Window_Glass_Dirty": {"size": 2048, "tile_m": 1.0, "gen_height": _gen_height_window_glass,       "albedo_range": (0.02, 0.05), "rough_range": (0.05, 0.25), "metallic": 0.0},
    "Metal_Painted":      {"size": 2048, "tile_m": 1.0, "gen_height": _gen_height_metal_painted,      "albedo_range": (0.20, 0.60), "rough_range": (0.35, 0.70), "metallic": 0.8},
    # 1K materials
    "Roof_Gravel":        {"size": 1024, "tile_m": 3.0, "gen_height": _gen_height_roof_gravel,        "albedo_range": (0.15, 0.30), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Roof_Tile":          {"size": 1024, "tile_m": 3.0, "gen_height": _gen_height_roof_tile,          "albedo_range": (0.15, 0.30), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "CarPaint_Base":      {"size": 2048, "tile_m": 1.0, "gen_height": _gen_height_carpaint,           "albedo_range": (0.20, 0.80), "rough_range": (0.25, 0.45), "metallic": 1.0},
}


def _build_material(repo_root, mat_id, spec, seed=42):
    """Build a single material from spec."""
    size = spec["size"]
    tile_m = spec["tile_m"]
    gen_height = spec["gen_height"]
    albedo_min, albedo_max = spec["albedo_range"]
    rough_min, rough_max = spec["rough_range"]
    metallic = spec["metallic"]
    
    out_dir = _make_material_dir(repo_root, mat_id)
    
    # Generate height field (deterministic per material)
    height = gen_height((size, size), seed)
    
    # Derive maps from height
    normal = _normal_from_height(height, strength=0.8)
    ao = _ao_from_height(height, radius=16)
    curvature = _curvature_from_height(height)
    macro = _macro_mask((size, size), scale=0.15, seed=seed+1000)
    
    # Edge wear (convex curvature -> lighter/rougher)
    edge_wear = np.clip(curvature * 5.0, 0.0, 1.0)
    # Cavity dirt (concave curvature -> darker/rougher)
    cavity_dirt = np.clip(-curvature * 5.0, 0.0, 1.0)
    
    # Base albedo color (target mean luminance in LINEAR space)
    # Convert linear target to sRGB for texture generation
    def linear_to_srgb(x):
        return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1.0/2.4) - 0.055)
    
    target_albedo_linear = (albedo_min + albedo_max) / 2
    target_albedo_srgb = linear_to_srgb(target_albedo_linear)
    
    # Add hue variation per material
    rng = np.random.RandomState(seed)
    hue_shift = rng.uniform(-0.05, 0.05, 3)
    
    # Build albedo: base color + height variation + macro mask + wear/dirt
    base_color = np.full((size, size, 3), target_albedo_srgb, dtype=np.float32) + hue_shift[None, None, :]
    base_color = np.clip(base_color, 0.0, 1.0)
    
    # Height variation modulates albedo (gentler modulation)
    height_mod = (0.85 + 0.15 * height[:, :, None])
    # Macro stains
    macro_mod = (1.0 - macro * 0.2)[:, :, None]
    # Edge wear (lighter)
    edge_add = edge_wear[:, :, None] * 0.1
    # Cavity dirt (darker)
    cavity_sub = cavity_dirt[:, :, None] * 0.15
    
    # Precompute modulation to adjust base color for correct final mean in LINEAR space
    # We simulate the linear conversion for the adjustment
    combined_mod = height_mod * macro_mod
    mean_combined_mod = combined_mod.mean()
    mean_edge_add = edge_add.mean()
    mean_cavity_sub = cavity_sub.mean()
    
    if mean_combined_mod > 0.01:
        # Estimate the linear mean from sRGB base
        # linear_mean ≈ srgb_mean * combined_mod_mean (rough approximation for small variations)
        target_srgb = target_albedo_srgb
        adjusted_srgb = (target_srgb - mean_edge_add + mean_cavity_sub) / mean_combined_mod
        adjusted_srgb = np.clip(adjusted_srgb, 0.0, 1.0)
        base_color = np.full((size, size, 3), adjusted_srgb, dtype=np.float32) + hue_shift[None, None, :]
        base_color = np.clip(base_color, 0.0, 1.0)
    
    albedo = base_color * combined_mod + edge_add - cavity_sub
    albedo = np.clip(albedo, 0.0, 1.0)
    
    # Roughness: base + height variation + wear/dirt
    target_rough = (rough_min + rough_max) / 2
    roughness = np.full((size, size), target_rough, dtype=np.float32)
    roughness += (1.0 - height) * 0.15  # Valleys rougher
    roughness += edge_wear * 0.15       # Edges rougher
    roughness += cavity_dirt * 0.2      # Cavities rougher
    roughness = np.clip(roughness, rough_min, rough_max)
    
    # Metallic (uniform for most, could add variation)
    metallic_map = np.full((size, size), metallic, dtype=np.float32)
    
    # ORM: R=AO, G=Roughness, B=Metallic
    orm = np.stack([ao, roughness, metallic_map], axis=2)
    
    # Height map (16-bit PNG for decals/parallax)
    height_16 = (height * 65535).astype(np.uint16)
    
    # Save textures
    print(f"[MAT] Building MAT_{mat_id} ({size}x{size})...")
    
    # Create a minimal Blender context for packing
    bpy.ops.wm.read_factory_settings(use_empty=True)
    
    albedo_img = _save_texture(out_dir, f"MAT_{mat_id}_albedo", albedo, False, "PNG")
    normal_img = _save_texture(out_dir, f"MAT_{mat_id}_normal", normal, True, "PNG")
    orm_img = _save_texture(out_dir, f"MAT_{mat_id}_orm", orm, True, "PNG")
    
    # Save height as 16-bit PNG
    from PIL import Image
    height_path = out_dir / f"MAT_{mat_id}_height.png"
    height_img = Image.fromarray(height_16)
    height_img.save(height_path)
    print(f"[MAT] saved height map: {height_path}")
    
    # Write .tres
    _write_tres(out_dir, mat_id, tile_m, albedo_img, normal_img, orm_img)
    
    return {
        "albedo_mean": float(albedo.mean()),
        "roughness_mean": float(roughness.mean()),
        "size": size,
        "tile_m": tile_m,
    }


def build_all(repo_root=REPO_ROOT, only=None, seed=42):
    """Build all materials (or subset if only specified)."""
    names = [only] if only else list(MATERIAL_SPECS.keys())
    results = {}
    for n in names:
        if n not in MATERIAL_SPECS:
            print(f"[MAT] Unknown material: {n}")
            continue
        results[n] = _build_material(repo_root, n, MATERIAL_SPECS[n], seed)
    return results


if __name__ == "__main__":
    import argparse
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=REPO_ROOT)
    ap.add_argument("--only", default=None)
    ap.add_argument("--seed", type=int, default=42)
    a = ap.parse_args(argv)
    build_all(a.repo, only=a.only, seed=a.seed)
    sys.stdout.flush()
    os._exit(0)