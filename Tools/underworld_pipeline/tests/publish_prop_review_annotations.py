#!/usr/bin/env python3
"""Expose small review images through GitHub check annotations when artifact hosts are blocked.

The full-resolution-per-view sheets remain in the CI artifact. These JPEG contact/detail sheets are
Base64-chunked into notice annotations so the reviewer can recover them through the GitHub API.
GitHub Actions keeps at most ten notice annotations from this step and truncates each message at
4096 characters, so the image helper and this publisher enforce those observed API limits.
"""
from __future__ import annotations

import base64
import sys
from pathlib import Path

CHUNK_SIZE = 3_800  # safely below the 4096-character annotation message limit
MAX_ANNOTATIONS = 10  # empirically observed cap for workflow-command notices in one step
MAX_ANNOTATION_MESSAGE = 4_096


def chunks_for(label: str, path: Path) -> list[tuple[str, str]]:
    if not path.is_file() or path.stat().st_size == 0:
        raise SystemExit(f"review image missing or empty: {path}")
    encoded = base64.b64encode(path.read_bytes()).decode("ascii")
    pieces = [encoded[i : i + CHUNK_SIZE] for i in range(0, len(encoded), CHUNK_SIZE)]
    return [
        (f"{label}_{i + 1:02d}_OF_{len(pieces):02d}", piece)
        for i, piece in enumerate(pieces)
    ]


def build_messages(paths: list[Path]) -> list[tuple[str, str]]:
    messages: list[tuple[str, str]] = []
    for path in paths:
        label = "UWP_PROP_GOLDBAR" if "GoldBar" in path.name else "UWP_PROP_CONTACT"
        messages.extend(chunks_for(label, path))
    if len(messages) > MAX_ANNOTATIONS:
        raise SystemExit(
            f"review image payload would require {len(messages)} annotations "
            f"(limit {MAX_ANNOTATIONS}); reduce the API thumbnails"
        )
    for title, payload in messages:
        if len(payload) > MAX_ANNOTATION_MESSAGE:
            raise SystemExit(
                f"{title} is {len(payload)} characters "
                f"(annotation message limit {MAX_ANNOTATION_MESSAGE})"
            )
    return messages


def main() -> None:
    args = sys.argv[1:]
    check_only = bool(args and args[0] == "--check")
    if check_only:
        args = args[1:]
    if not args:
        raise SystemExit(
            "usage: publish_prop_review_annotations.py [--check] "
            "<review-image> [<review-image> ...]"
        )
    messages = build_messages([Path(value) for value in args])
    if check_only:
        max_payload = max((len(payload) for _, payload in messages), default=0)
        print(
            f"[PROP-REVIEW] annotation payload fits: {len(messages)}/{MAX_ANNOTATIONS} "
            f"notices; longest message {max_payload}/{MAX_ANNOTATION_MESSAGE} characters"
        )
        return
    for title, payload in messages:
        print(f"::notice title={title}::{payload}")
    print(f"[PROP-REVIEW] published {len(messages)} image chunks for {len(args)} review images")


if __name__ == "__main__":
    main()
