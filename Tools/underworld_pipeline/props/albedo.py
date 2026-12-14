"""Colour-space-safe albedo normalisation for scanned facade textures.

``PBR.load_image_np`` returns Blender's scene-linear float pixels for an sRGB source
image, while ``PBR.pack_np_image`` writes the supplied display-referred buffer to an
sRGB file.  Multiplying the loaded linear scan directly by an sRGB tint therefore
darkens the scan twice.  The measured result was 2--15x too dark on facade materials.

For the facade material family this module converts the loaded scan back to sRGB,
normalises its luminance mean to one and applies a calibrated *target sRGB albedo*.
The scan still supplies all local structure and variation.  The targets below are
display-referred values; their accepted export ranges are measured in scene-linear
RGB, as required by ``REQ_L9_FACADE_ALBEDO`` and ``T-LOOK-OWN-TEXTURES``.
"""
from __future__ import annotations

import numpy as np

# Rec. 709 luminance weights.  The same weights are used for the source scan and
# the target tint so the normalised output keeps the requested mean luminance.
LUMA_WEIGHTS = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)

# Conservative PBR target bounds requested by the facade-albedo acceptance note.
# These bounds apply to the display-referred (sRGB) target tint.
TARGET_MIN = 0.04
TARGET_MAX = 0.90

# Calibrated scan targets.  The old MATERIALS entries were multipliers (for example
# brick was 0.95 x the already-coloured scan), not target albedos.  Turning those
# multipliers into targets made brick nearly white in linear space.  These values
# preserve the original hue while putting the exported mean inside the PBR range.
#
# ``srgb`` is the target written into the albedo map.  ``linear`` is the accepted
# scene-linear RGB mean of the resulting facade texture.
FACADE_ALBEDO_TARGETS = {
    "stucco_cream": {
        "srgb": (0.8083, 0.7556, 0.6502),
        "linear": (0.35, 0.60),
    },
    "stucco_peach": {
        "srgb": (0.8190, 0.6380, 0.5173),
        "linear": (0.35, 0.50),
    },
    "stucco_mint": {
        "srgb": (0.6222, 0.7644, 0.6933),
        "linear": (0.35, 0.60),
    },
    "stucco_sand": {
        "srgb": (0.7478, 0.6782, 0.5391),
        "linear": (0.35, 0.50),
    },
    "plaster_white": {
        "srgb": (0.8499, 0.8410, 0.8145),
        "linear": (0.60, 0.75),
    },
    "brick": {
        "srgb": (0.4733, 0.4384, 0.4185),
        "linear": (0.15, 0.25),
    },
    "concrete_wall": {
        "srgb": (0.6711, 0.6636, 0.6412),
        "linear": (0.30, 0.45),
    },
    "roof_tiles": {
        "srgb": (0.4500, 0.4270, 0.4050),
        "linear": (0.15, 0.30),
    },
    "roof_gravel": {
        "srgb": (0.5253, 0.5187, 0.5056),
        "linear": (0.15, 0.30),
    },
    "brownstone": {
        "srgb": (0.4852, 0.3359, 0.2613),
        "linear": (0.10, 0.15),
    },
    "brick_ny": {
        "srgb": (0.4598, 0.3678, 0.3284),
        "linear": (0.12, 0.20),
    },
    "limestone": {
        "srgb": (0.7652, 0.7385, 0.6674),
        "linear": (0.40, 0.55),
    },
}


def linear_to_srgb(values):
    """Convert Blender's scene-linear RGB floats to display-referred sRGB."""
    x = np.asarray(values, dtype=np.float32)
    return np.where(
        x <= 0.0031308,
        x * 12.92,
        1.055 * np.power(np.maximum(x, 0.0), 1.0 / 2.4) - 0.055,
    ).astype(np.float32)


def srgb_to_linear(values):
    """Convert display-referred sRGB RGB floats to scene-linear values."""
    x = np.asarray(values, dtype=np.float32)
    return np.where(
        x <= 0.04045,
        x / 12.92,
        np.power((np.maximum(x, 0.0) + 0.055) / 1.055, 2.4),
    ).astype(np.float32)


def luminance(rgb):
    """Return Rec. 709 luminance for an RGB array."""
    rgb = np.asarray(rgb, dtype=np.float32)
    return np.sum(rgb * LUMA_WEIGHTS, axis=-1)


def mean_linear_albedo(rgb_srgb):
    """Return the scene-linear RGB mean used by the facade acceptance tables."""
    return float(np.mean(srgb_to_linear(np.asarray(rgb_srgb, dtype=np.float32))))


def normalize_scan_albedo(diffuse_linear, target_srgb):
    """Normalise a scanned albedo and apply a target mean sRGB albedo.

    ``diffuse_linear`` is the scene-linear RGB buffer returned by Blender when an
    sRGB image is loaded.  ``target_srgb`` is the material's intended mean sRGB
    albedo.  The source is first converted to sRGB, normalised by its mean
    luminance and multiplied by the target.  A non-positive/degenerate source is
    rejected loudly instead of silently producing a grey material.
    """
    source = linear_to_srgb(np.clip(np.asarray(diffuse_linear, dtype=np.float32), 0.0, 1.0))
    target = np.clip(np.asarray(target_srgb, dtype=np.float32), TARGET_MIN, TARGET_MAX)

    source_luma = luminance(source)
    mean_luma = float(np.mean(source_luma))
    if not np.isfinite(mean_luma) or mean_luma <= 1.0e-6:
        raise ValueError(f"cannot normalise scan with mean luminance {mean_luma!r}")

    # Requested formula: diffuse * (tint / mean_luminance(diffuse)).
    # The scalar normalisation keeps the scan's structure; only highlights that
    # exceed the display range are clipped.
    normalised = source * (target / mean_luma)
    return np.clip(normalised, 0.0, 1.0).astype(np.float32)
