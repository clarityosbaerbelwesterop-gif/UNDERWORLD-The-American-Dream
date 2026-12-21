"""Index-only mesh checks shared by vehicle generation and tests."""
from __future__ import annotations

from typing import Iterable


def duplicate_face_indices(faces: Iterable[Iterable[int]]) -> list[int]:
    """Return later faces that repeat the same vertex set, independent of winding."""
    seen: set[tuple[int, ...]] = set()
    duplicates: list[int] = []
    for index, vertices in enumerate(faces):
        key = tuple(sorted(int(vertex) for vertex in vertices))
        if key in seen:
            duplicates.append(index)
        else:
            seen.add(key)
    return duplicates
