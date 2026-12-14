#!/usr/bin/env python3
"""Regression tests for the facade-albedo normalisation (REQ_L9_FACADE_ALBEDO P0)."""
from __future__ import annotations

import os
import sys

import numpy as np

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "Tools"))

from underworld_pipeline.props.albedo import (  # noqa: E402
    FACADE_ALBEDO_TARGETS,
    TARGET_MAX,
    TARGET_MIN,
    linear_to_srgb,
    luminance,
    mean_linear_albedo,
    normalize_scan_albedo,
    srgb_to_linear,
)


def check(condition: bool, message: str) -> None:
    print(f"[TEST][{'PASS' if condition else 'FAIL'}] {message}")
    if not condition:
        raise AssertionError(message)


def main() -> int:
    expected_keys = {
        "stucco_cream", "stucco_peach", "stucco_mint", "stucco_sand",
        "plaster_white", "brick", "concrete_wall", "roof_tiles",
        "roof_gravel", "brownstone", "brick_ny", "limestone",
    }
    check(set(FACADE_ALBEDO_TARGETS) == expected_keys,
          "all facade scan materials have explicit calibrated targets")

    # Every neutral calibrated target must itself land in the documented
    # scene-linear RGB range.  Real scans add their own hue, but must not start
    # from a target outside the accepted PBR range.
    for key, spec in FACADE_ALBEDO_TARGETS.items():
        target = np.array(spec["srgb"], dtype=np.float32)
        low, high = spec["linear"]
        linear_mean = mean_linear_albedo(target)
        check(bool(np.all(target >= TARGET_MIN) and np.all(target <= TARGET_MAX)),
              f"{key}: target sRGB stays within [{TARGET_MIN}, {TARGET_MAX}]")
        check(low <= linear_mean <= high,
              f"{key}: neutral target linear mean {linear_mean:.3f} is in [{low}, {high}]")

    # A neutral scan with a deliberately dark mean: the old code produced a
    # 0.40-ish sRGB facade instead of the requested calibrated target.
    source_srgb = np.full((16, 16, 3), 0.45, dtype=np.float32)
    target = np.array(FACADE_ALBEDO_TARGETS["stucco_cream"]["srgb"], dtype=np.float32)
    result = normalize_scan_albedo(srgb_to_linear(source_srgb), target)

    result_mean = result.mean(axis=(0, 1))
    check(np.allclose(result_mean, target, atol=0.01),
          f"neutral scan reaches requested mean sRGB albedo {result_mean.round(3).tolist()}")
    result_linear = luminance(srgb_to_linear(result))
    check(float(result_linear.mean()) >= 0.35,
          f"stucco-like target is at least 0.35 linear (got {float(result_linear.mean()):.3f})")

    # The luminance normalisation must be a scalar: local structure remains and
    # non-clipped pixels keep the same relative modulation as the source scan.
    ramp = np.linspace(0.36, 0.64, 16, dtype=np.float32)
    varied = np.repeat(ramp[None, :, None], 16, axis=0).repeat(3, axis=2)
    structured = normalize_scan_albedo(srgb_to_linear(varied), np.array([0.50, 0.50, 0.50]))
    src_luma = luminance(varied).ravel()
    out_luma = luminance(structured).ravel()
    correlation = float(np.corrcoef(src_luma, out_luma)[0, 1])
    check(correlation > 0.99, f"scan structure survives normalisation (r={correlation:.4f})")
    check(abs(float(out_luma.mean()) - 0.50) < 0.02,
          f"normalised scan reaches requested luminance (got {float(out_luma.mean()):.3f})")

    # Target bounds are enforced independently for very dark and bright tints.
    dark = normalize_scan_albedo(srgb_to_linear(source_srgb), np.array([0.0, 0.0, 0.0]))
    bright = normalize_scan_albedo(srgb_to_linear(source_srgb), np.array([1.0, 1.0, 1.0]))
    check(abs(float(luminance(dark).mean()) - TARGET_MIN) < 0.01,
          "dark target is clamped to the PBR lower bound")
    check(abs(float(luminance(bright).mean()) - TARGET_MAX) < 0.01,
          "bright target is clamped to the PBR upper bound")

    # Degenerate scans fail loudly; they must never turn into silent grey walls.
    try:
        normalize_scan_albedo(np.zeros((4, 4, 3), dtype=np.float32), target)
    except ValueError:
        check(True, "degenerate scan is rejected loudly")
    else:
        check(False, "degenerate scan is rejected loudly")

    # Guard the colour-space conversion used by the pipeline.
    check(np.allclose(linear_to_srgb(srgb_to_linear(np.array([0.0, 0.25, 0.5, 1.0]))),
                      np.array([0.0, 0.25, 0.5, 1.0]), atol=1.0e-6),
          "sRGB/linear round trip is stable")
    print("FACADE ALBEDO TESTS: PASS")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except AssertionError as exc:
        print(f"[TEST][FAIL] {exc}")
        raise SystemExit(1)
