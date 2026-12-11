#!/usr/bin/env python3
"""Expose small review images through GitHub check annotations when artifact hosts are blocked.

The full-resolution-per-view sheets remain in the CI artifact. These JPEG contact/detail sheets are
Base64-chunked into notice annotations so the reviewer can recover them through the GitHub API.
"""
from __future__ import annotations

import base64
import sys
from pathlib import Path

CHUNK_SIZE = 12_000
MAX_CHUNKS = 45  # leave room below the check-run annotation cap


def chunks_for(label: str, path: Path) -> list[str]:
    if not path.is_file() or path.stat().st_size == 0:
        raise SystemExit(f"review image missing or empty: {path}")
    encoded = base64.b64encode(path.read_bytes()).decode("ascii")
    pieces = [encoded[i : i + CHUNK_SIZE] for i in range(0, len(encoded), CHUNK_SIZE)]
    return [f"{label}_{i + 1:02d}_OF_{len(pieces):02d}::{piece}" for i, piece in enumerate(pieces)]


def main() -> None:
    if len(sys.argv) < 2:
        raise SystemExit("usage: publish_prop_review_annotations.py <review-image> [<review-image> ...]")
    paths = [Path(value) for value in sys.argv[1:]]
    messages: list[str] = []
    for path in paths:
        label = "UWP_PROP_GOLDBAR" if "GoldBar" in path.name else "UWP_PROP_CONTACT"
        messages.extend(chunks_for(label, path))
    if len(messages) > MAX_CHUNKS:
        raise SystemExit(f"review image payload would require {len(messages)} annotations (limit {MAX_CHUNKS})")
    for message in messages:
        title, payload = message.split("::", 1)
        print(f"::notice title={title}::{payload}")
    print(f"[PROP-REVIEW] published {len(messages)} image chunks for {len(paths)} review images")


if __name__ == "__main__":
    main()
