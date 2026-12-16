#!/usr/bin/env python3
"""Check capture evidence, not visual quality. No third-party dependencies."""
import hashlib
import struct
import sys
from pathlib import Path

EXPECTED = ("street_midday", "street_low_midday", "street_golden", "aerial_midday")


def main(directory: Path) -> int:
    hashes = set()
    for shot in EXPECTED:
        path = directory / f"look_ci_{shot}.png"
        data = path.read_bytes()
        if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
            raise ValueError(f"{path}: not a PNG with a valid header")
        width, height = struct.unpack(">II", data[16:24])
        if (width, height) != (1280, 720):
            raise ValueError(f"{path}: expected 1280x720, got {width}x{height}")
        digest = hashlib.sha256(data).hexdigest()
        if digest in hashes:
            raise ValueError(f"{path}: duplicate frame")
        hashes.add(digest)
        print(f"{shot}: {width}x{height}, sha256={digest}")
    print("REVIEW_FRAMES: PASS (file integrity checks only; visual review still required)")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: check_review_frames.py <capture-directory>")
    try:
        raise SystemExit(main(Path(sys.argv[1])))
    except (OSError, ValueError) as exc:
        raise SystemExit(f"REVIEW_FRAMES: FAIL: {exc}")
