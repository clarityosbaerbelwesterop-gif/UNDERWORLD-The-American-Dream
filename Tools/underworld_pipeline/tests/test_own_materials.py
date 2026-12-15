"""Tests for T-LOOK-OWN-TEXTURES P1: own material library (build-materials).
Validates resolution, albedo/roughness ranges, seamlessness, no repetition, normal unit length.
Sabotage control via UW_MATERIAL_SABOTAGE=1.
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

from underworld_pipeline.characters import pbr_textures as PBR  # noqa: E402

# Expected specs from T-LOOK-OWN-TEXTURES §3.1
MATERIAL_SPECS = {
    # 2K world materials (near-field)
    "Asphalt_Worn":       {"size": 2048, "tile_m": 4.0, "albedo_range": (0.07, 0.11), "rough_range": (0.82, 0.92), "metallic": 0.0},
    "Asphalt_Patch":      {"size": 2048, "tile_m": 4.0, "albedo_range": (0.05, 0.08), "rough_range": (0.75, 0.88), "metallic": 0.0},
    "Sidewalk_Slab":      {"size": 2048, "tile_m": 3.0, "albedo_range": (0.28, 0.40), "rough_range": (0.75, 0.90), "metallic": 0.0},
    "Curb_Granite":       {"size": 2048, "tile_m": 2.0, "albedo_range": (0.20, 0.30), "rough_range": (0.60, 0.80), "metallic": 0.0},
    "Stucco_Cream":       {"size": 2048, "tile_m": 3.0, "albedo_range": (0.35, 0.60), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Stucco_Peach":       {"size": 2048, "tile_m": 3.0, "albedo_range": (0.35, 0.60), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Stucco_Sand":        {"size": 2048, "tile_m": 3.0, "albedo_range": (0.35, 0.60), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Stucco_Mint":        {"size": 2048, "tile_m": 3.0, "albedo_range": (0.35, 0.60), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Brick_Red":          {"size": 2048, "tile_m": 2.0, "albedo_range": (0.15, 0.25), "rough_range": (0.80, 0.92), "metallic": 0.0},
    "Brick_NY":           {"size": 2048, "tile_m": 2.0, "albedo_range": (0.12, 0.20), "rough_range": (0.80, 0.92), "metallic": 0.0},
    "Concrete_Wall":      {"size": 2048, "tile_m": 3.0, "albedo_range": (0.30, 0.45), "rough_range": (0.80, 0.95), "metallic": 0.0},
    "Window_Frame":       {"size": 2048, "tile_m": 1.0, "albedo_range": (0.10, 0.50), "rough_range": (0.35, 0.70), "metallic": 0.5},
    "Window_Glass_Dirty": {"size": 2048, "tile_m": 1.0, "albedo_range": (0.02, 0.05), "rough_range": (0.05, 0.25), "metallic": 0.0},
    "Metal_Painted":      {"size": 2048, "tile_m": 1.0, "albedo_range": (0.20, 0.60), "rough_range": (0.35, 0.70), "metallic": 0.8},
    # 1K materials
    "Roof_Gravel":        {"size": 1024, "tile_m": 3.0, "albedo_range": (0.15, 0.30), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "Roof_Tile":          {"size": 1024, "tile_m": 3.0, "albedo_range": (0.15, 0.30), "rough_range": (0.85, 0.95), "metallic": 0.0},
    "CarPaint_Base":      {"size": 2048, "tile_m": 1.0, "albedo_range": (0.20, 0.80), "rough_range": (0.25, 0.45), "metallic": 1.0},
}

SABOTAGE = os.environ.get("UW_MATERIAL_SABOTAGE", "0") == "1"


def _load_image(path):
    """Load image as float array [0,1]."""
    from PIL import Image
    img = Image.open(path)
    arr = np.array(img, dtype=np.float32) / 255.0
    if arr.ndim == 2:
        arr = np.stack([arr]*3, axis=2)
    if arr.shape[2] == 4:
        arr = arr[:, :, :3]
    return arr


def _load_normal(path):
    """Load normal map as float array [0,1]."""
    return _load_image(path)


def _load_orm(path):
    """Load ORM map as float array [0,1]."""
    return _load_image(path)


def _load_height(path):
    """Load height map as float array [0,1]."""
    from PIL import Image
    img = Image.open(path)
    if img.mode == "I;16":
        arr = np.array(img, dtype=np.float32) / 65535.0
    else:
        arr = np.array(img, dtype=np.float32) / 255.0
    return arr


def test_resolution_and_existence(repo_root):
    """Test that all materials have correct resolution and required files."""
    errors = []
    for mat_id, spec in MATERIAL_SPECS.items():
        base = Path(repo_root) / "Assets" / "Materials" / "Own" / f"MAT_{mat_id}"
        required = [
            f"MAT_{mat_id}_albedo.png",
            f"MAT_{mat_id}_normal.png",
            f"MAT_{mat_id}_orm.png",
            f"MAT_{mat_id}_height.png",
            f"MAT_{mat_id}.tres",
        ]
        for req in required:
            if not (base / req).exists():
                errors.append(f"MAT_{mat_id}: missing {req}")
                continue
        
        # Check resolution
        for tex in ["albedo", "normal", "orm"]:
            path = base / f"MAT_{mat_id}_{tex}.png"
            if path.exists():
                from PIL import Image
                with Image.open(path) as img:
                    w, h = img.size
                    if w != spec["size"] or h != spec["size"]:
                        errors.append(f"MAT_{mat_id}: {tex} resolution {w}x{h} != {spec['size']}")
    return errors


def test_albedo_roughness_ranges(repo_root):
    """Test that linear albedo mean and roughness mean are within specified ranges."""
    errors = []
    for mat_id, spec in MATERIAL_SPECS.items():
        base = Path(repo_root) / "Assets" / "Materials" / "Own" / f"MAT_{mat_id}"
        albedo_path = base / f"MAT_{mat_id}_albedo.png"
        orm_path = base / f"MAT_{mat_id}_orm.png"
        
        if not albedo_path.exists() or not orm_path.exists():
            continue
        
        albedo = _load_image(albedo_path)
        orm = _load_orm(orm_path)
        
        # Convert sRGB albedo to linear
        def srgb_to_linear(x):
            return np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)
        
        albedo_linear = srgb_to_linear(albedo)
        albedo_mean = albedo_linear.mean()
        roughness_mean = orm[:, :, 1].mean()  # G channel
        
        albedo_min, albedo_max = spec["albedo_range"]
        rough_min, rough_max = spec["rough_range"]
        
        if not (albedo_min <= albedo_mean <= albedo_max):
            errors.append(f"MAT_{mat_id}: albedo mean {albedo_mean:.4f} not in [{albedo_min}, {albedo_max}]")
        
        if not (rough_min <= roughness_mean <= rough_max):
            errors.append(f"MAT_{mat_id}: roughness mean {roughness_mean:.4f} not in [{rough_min}, {rough_max}]")
        
        # Metallic check
        metallic_mean = orm[:, :, 2].mean()
        if abs(metallic_mean - spec["metallic"]) > 0.1:
            errors.append(f"MAT_{mat_id}: metallic mean {metallic_mean:.4f} != {spec['metallic']}")
    
    return errors


def test_seamlessness(repo_root):
    """Test that textures are seamless (edge difference <= 2x interior difference)."""
    errors = []
    for mat_id, spec in MATERIAL_SPECS.items():
        base = Path(repo_root) / "Assets" / "Materials" / "Own" / f"MAT_{mat_id}"
        for tex_name in ["albedo", "normal", "orm"]:
            path = base / f"MAT_{mat_id}_{tex_name}.png"
            if not path.exists():
                continue
            arr = _load_image(path) if tex_name != "normal" else _load_normal(path)
            h, w = arr.shape[:2]
            
            # Horizontal seam (left vs right edge)
            left = arr[:, 0, :]
            right = arr[:, -1, :]
            h_diff = np.mean(np.abs(left - right))
            
            # Interior horizontal difference (column 100 vs 101)
            if w > 101:
                interior_h = np.mean(np.abs(arr[:, 100, :] - arr[:, 101, :]))
            else:
                interior_h = np.mean(np.abs(arr[:, 0, :] - arr[:, 1, :]))
            
            # Vertical seam (top vs bottom edge)
            top = arr[0, :, :]
            bottom = arr[-1, :, :]
            v_diff = np.mean(np.abs(top - bottom))
            
            # Interior vertical difference
            if h > 101:
                interior_v = np.mean(np.abs(arr[100, :, :] - arr[101, :, :]))
            else:
                interior_v = np.mean(np.abs(arr[0, :, :] - arr[1, :, :]))
            
            # Seam should be <= 2x interior variation
            max_interior = max(interior_h, interior_v)
            max_seam = max(h_diff, v_diff)
            
            if SABOTAGE:
                # In sabotage mode, we expect this to FAIL (test should catch it)
                if max_seam <= 2.0 * max_interior + 1e-4:
                    errors.append(f"MAT_{mat_id} {tex_name}: SABOTAGE - seamlessness test should have failed but passed")
            else:
                if max_seam > 2.0 * max_interior + 1e-4:
                    errors.append(f"MAT_{mat_id} {tex_name}: seam diff {max_seam:.6f} > 2x interior {max_interior:.6f}")
    return errors


def test_no_repetition_4x4(repo_root):
    """Test no visible repetition at 4x4 tile (autocorrelation peak < 0.6 at lags 0.1-0.9 tile)."""
    errors = []
    for mat_id, spec in MATERIAL_SPECS.items():
        base = Path(repo_root) / "Assets" / "Materials" / "Own" / f"MAT_{mat_id}"
        path = base / f"MAT_{mat_id}_albedo.png"
        if not path.exists():
            continue
        arr = _load_image(path)
        # Use luminance
        lum = arr @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
        h, w = lum.shape
        
        # Compute autocorrelation via FFT
        f = np.fft.fft2(lum - lum.mean())
        autocorr = np.fft.ifft2(f * np.conj(f)).real
        autocorr = np.fft.fftshift(autocorr)
        autocorr = autocorr / (autocorr.max() + 1e-6)
        
        # Check lags between 0.1 and 0.9 of tile size
        center = autocorr.shape[0] // 2, autocorr.shape[1] // 2
        tile_y, tile_x = h, w
        
        max_peak = 0.0
        for dy in range(int(0.1 * tile_y), int(0.9 * tile_y)):
            for dx in range(int(0.1 * tile_x), int(0.9 * tile_x)):
                cy, cx = center[0] + dy, center[1] + dx
                if 0 <= cy < autocorr.shape[0] and 0 <= cx < autocorr.shape[1]:
                    max_peak = max(max_peak, autocorr[cy, cx])
                # Also negative direction
                cy, cx = center[0] - dy, center[1] - dx
                if 0 <= cy < autocorr.shape[0] and 0 <= cx < autocorr.shape[1]:
                    max_peak = max(max_peak, autocorr[cy, cx])
        
        if SABOTAGE:
            if max_peak <= 0.6:
                errors.append(f"MAT_{mat_id}: SABOTAGE - autocorrelation peak {max_peak:.4f} should be > 0.6")
        else:
            if max_peak > 0.6:
                errors.append(f"MAT_{mat_id}: autocorrelation peak {max_peak:.4f} > 0.6 at 4x4 tile")
    return errors


def test_normal_unit_length(repo_root):
    """Test that normal maps are unit length (mean error < 0.02)."""
    errors = []
    for mat_id, spec in MATERIAL_SPECS.items():
        base = Path(repo_root) / "Assets" / "Materials" / "Own" / f"MAT_{mat_id}"
        path = base / f"MAT_{mat_id}_normal.png"
        if not path.exists():
            continue
        normal = _load_normal(path)
        # Convert from [0,1] to [-1,1]
        normal_ts = normal * 2.0 - 1.0
        lengths = np.linalg.norm(normal_ts, axis=2)
        mean_error = np.mean(np.abs(lengths - 1.0))
        if SABOTAGE:
            if mean_error < 0.02:
                errors.append(f"MAT_{mat_id}: SABOTAGE - normal unit length error {mean_error:.6f} should be >= 0.02")
        else:
            if mean_error >= 0.02:
                errors.append(f"MAT_{mat_id}: normal unit length mean error {mean_error:.6f} >= 0.02")
    return errors


def test_flat_colour_fraction(repo_root):
    """Test flat colour fraction < 5% (not a solid colour)."""
    errors = []
    for mat_id, spec in MATERIAL_SPECS.items():
        base = Path(repo_root) / "Assets" / "Materials" / "Own" / f"MAT_{mat_id}"
        path = base / f"MAT_{mat_id}_albedo.png"
        if not path.exists():
            continue
        arr = _load_image(path)
        # Check how many pixels are exactly the same as the mean
        mean_col = arr.mean(axis=(0, 1))
        diff = np.abs(arr - mean_col[None, None, :]).max(axis=2)
        flat_frac = np.mean(diff < 0.001)  # Essentially constant
        if SABOTAGE:
            if flat_frac < 0.05:
                errors.append(f"MAT_{mat_id}: SABOTAGE - flat fraction {flat_frac:.4f} should be >= 0.05")
        else:
            if flat_frac >= 0.05:
                errors.append(f"MAT_{mat_id}: flat colour fraction {flat_frac:.4f} >= 5%")
    return errors


def test_provenance_no_third_party(repo_root):
    """Test that no shipped material references third-party scans in ASSET_LICENSES.md."""
    errors = []
    licenses_path = Path(repo_root) / "Docs" / "ASSET_LICENSES.md"
    if not licenses_path.exists():
        return errors  # Not an error if file doesn't exist yet
    content = licenses_path.read_text()
    # Check that our materials are not listed as third-party
    for mat_id in MATERIAL_SPECS:
        if f"MAT_{mat_id}" in content and "Poly Haven" in content:
            errors.append(f"MAT_{mat_id}: found in ASSET_LICENSES.md with Poly Haven reference")
    return errors


def run_all_tests(repo_root):
    """Run all tests and return (passed, errors)."""
    all_errors = []
    
    print("[TEST] Resolution and existence...")
    all_errors.extend(test_resolution_and_existence(repo_root))
    
    print("[TEST] Albedo/roughness ranges...")
    all_errors.extend(test_albedo_roughness_ranges(repo_root))
    
    print("[TEST] Seamlessness...")
    all_errors.extend(test_seamlessness(repo_root))
    
    print("[TEST] No repetition at 4x4...")
    all_errors.extend(test_no_repetition_4x4(repo_root))
    
    print("[TEST] Normal unit length...")
    all_errors.extend(test_normal_unit_length(repo_root))
    
    print("[TEST] Flat colour fraction...")
    all_errors.extend(test_flat_colour_fraction(repo_root))
    
    print("[TEST] Provenance (no third-party)...")
    all_errors.extend(test_provenance_no_third_party(repo_root))
    
    return len(all_errors) == 0, all_errors


if __name__ == "__main__":
    # Handle blender's -- argument separator
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    repo = argv[0] if argv else REPO_ROOT
    print(f"[TEST] Running own material tests on {repo}")
    print(f"[TEST] Sabotage mode: {SABOTAGE}")
    passed, errors = run_all_tests(repo)
    if passed:
        print("[TEST] ALL TESTS PASSED")
        sys.exit(0)
    else:
        print(f"[TEST] FAILED: {len(errors)} errors")
        for e in errors:
            print(f"  - {e}")
        sys.exit(1)