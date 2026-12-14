"""Colour-space-safe albedo normalisation for scanned PBR textures.

``PBR.load_image_np`` returns Blender's scene-linear float pixels for an sRGB source
image, while ``PBR.pack_np_image`` writes the supplied display-referred buffer to an
sRGB file.  Multiplying the loaded linear scan directly by an sRGB tint therefore
darkens the scan twice.  The measured result was 2--15x too dark on facade materials.

This module converts the loaded scan back to sRGB, normalises its luminance mean to
one and then applies the requested target albedo.  The target is the mean sRGB
albedo of the material; the scan still supplies all local structure and variation.
"""
from __future__ import annotations

import numpy as np

# Rec. 709 luminance weights.  The same weights are used for the source scan and
# the target tint so the normalised output keeps the requested mean luminance.
LUMA_WEIGHTS = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)

# Conservative PBR target bounds requested by the facade-albedo acceptance note.
TARGET_MIN = 0.04
TARGET_MAX = 0.90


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
