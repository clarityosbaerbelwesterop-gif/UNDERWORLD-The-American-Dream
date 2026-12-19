"""Unconnected packaging study for Jason's two seated clips. No Blender dependency.

All coordinates in vehicle-local metres, Godot axes: +X left, +Y up, +Z forward.
The returned boxes describe the replacement panels, not an overlay on the old
floor/firewall. Cutter, joins to adjacent trim and mesh generation are out of scope.
"""
from typing import NamedTuple


# Measured |seat X|, seat Y, seat Z, old floor top. Sedan, police and taxi
# share one profile. Keep this study independent of profiles.py (imports bpy).
_SURVEYED = (
    (.42, .52, .10, .30),
    (.42, .46, -.26, .24),
    (.44, .78, .30, .48),
    (.46, .80, 1.10, .40),
)


class Box(NamedTuple):
    low: tuple[float, float, float]
    high: tuple[float, float, float]


def panels(seat: tuple[float, float, float], floor_y: float, *, driver: bool) -> dict[str, Box]:
    """Thin inserts from H-point, only for the six surveyed LOD0 bodies.

    Driver: 12 mm step under the raised forefoot; recess the lower firewall
    70 mm locally and return the sides and top to the existing inner face.
    Passenger: keep firewall depth. Both floors end at their inner wall face.
    The centre seam belongs to the driver side. floor_y is the old top level
    for the rear return only. Do not reuse the old full-width slab or wall.
    """
    x, y, z = map(float, seat)
    # Allow 0.1 mm for the world → vehicle round trip in Godot. Do not
    # extrapolate wheel-arch clearance to a different seat or a raised floor.
    actual = (x if driver else -x, y, z, floor_y)
    if not any(all(abs(a - b) <= .0001 for a, b in zip(actual, profile)) for profile in _SURVEYED):
        raise ValueError('Expected a surveyed front seat and floor in Godot coordinates')

    def box(x0, x1, y0, y1, z0, z1):
        # X from centreline, heights and forward offsets from seat.
        return Box((x0, y + y0, z + z0), (x1, y + y1, z + z1))

    def rear(x0, x1, level):
        bottom, top = sorted((level, floor_y - y))
        return box(x0, x1, bottom - .003, top, .442, .445)

    # Deepest boot vertices relative to the H-point: -237.94 / -253.62 mm.
    # Keep 1–2 mm under each heel. The inserts are 3 mm thick throughout.
    if not driver:
        outer = x - .240
        return {
            'floor': box(outer, 0, -.242, -.239, .445, .820),
            'wall': box(outer, 0, -.242, .160, .820, .823),
            # In the van the wheel arch sweeps in below the heel tray.
            'rear': rear(max(outer, -.695), 0, -.239),
        }
    left, right = x + .211, x - .216
    return {
        'rear': rear(0, left, -.255),
        'centre': box(0, .003, -.258, -.239, .445, .820),
        'heel': box(.003, left, -.258, -.255, .445, .697),
        'step': box(.003, left, -.258, -.243, .697, .700),
        'toe': box(.003, left, -.246, -.243, .700, .820),
        'extension': box(right, left, -.246, -.243, .820, .890),
        'inner': box(0, right, -.246, -.043, .820, .823),
        'upper': box(0, left, -.043, .160, .820, .823),
        'wall': box(right, left, -.246, -.043, .890, .893),
        'top': box(right, left, -.046, -.043, .820, .890),
        'left': box(left - .003, left, -.243, -.046, .820, .890),
        'right': box(right, right + .003, -.243, -.046, .820, .890),
    }
