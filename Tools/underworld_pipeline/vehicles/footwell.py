"""Front footwells for the six surveyed road cars (T-VEH-06).

All coordinates in vehicle-local metres, Godot axes: +X left, +Y up, +Z forward.
The panels form one shell instead of the old floor slab and full-width firewall.
"""
from itertools import product
import os
from typing import NamedTuple


# Measured |seat X|, seat Y, seat Z, old floor top. Sedan, police and taxi
# share one profile. Keep the dimensions usable without Blender in the survey.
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
    # Keep 1–2 mm under each heel. The sheet is 3 mm thick throughout.
    if not driver:
        outer = x - .240
        result = {
            'floor': box(outer, 0, -.242, -.239, .445, .820),
            'wall': box(outer, 0, -.242, .160, .820, .823),
            # In the van the wheel arch sweeps in below the heel tray.
            'rear': rear(max(outer, -.695), 0, -.239),
            # Step out above the tightest section of the arch. An upright
            # 3 mm lip all the way up from the tray would cut the right boot.
            'lip': box(outer, outer + .003, -.239, -.221, .445, .820),
            'side': box(outer - .003, outer, -.224, .160, .442, .823),
        }
    else:
        left, right = x + .211, x - .216
        result = {
        'rear': rear(0, left, -.255),
        'centre': box(0, .003, -.258, -.239, .442, .820),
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
        'side': box(left - .003, left, -.255, .160, .445, .697),
        'side_front': box(left - .003, left, -.243, .160, .697, .820),
        # Static accelerator under the right toe and a wider, inboard brake
        # on a short mounting block. Both attach to the recessed firewall.
        'accelerator': box(x - .150, x - .098, -.205, -.097, .882, .890),
        'brake': box(x - .038, x + .068, -.174, -.108, .840, .852),
        'mount': box(x + .005, x + .025, -.157, -.125, .852, .890),
        }
    # Release-safe negative controls: debug-only and intentionally applied
    # before mesh generation so the standard geometry regression catches them.
    sabotage = os.environ.get('UW_FOOTWELL_SABOTAGE') if __debug__ else None
    if driver and sabotage == 'wall':
        low, high = result['wall']
        result['wall'] = Box((low[0], low[1], low[2] - .090), high)
    if sabotage == 'slab':
        key = 'heel' if driver else 'floor'
        low, high = result[key]
        result[key] = Box(low, (high[0], high[1] + .060, high[2]))
    if not driver and sabotage == 'arch':
        low, high = result['floor']
        result['floor'] = Box((low[0] - .010, low[1], low[2]),
                              (high[0] + .020, high[1], high[2]))
    return result


def cabin_pan(seat, floor_y, aft_z):
    """Join both returns to a thin rear deck, at the original sill height."""
    x, y, z = seat
    driver = panels(seat, floor_y, driver=True)
    passenger = panels((-x, y, z), floor_y, driver=False)
    # Leave the wheel arches clear even behind the seats. The van's tail cap
    # curves up into the cargo floor behind its last full-width station.
    van = passenger['rear'].low[0] > passenger['floor'].low[0]
    half = .695 if van else .750
    # The coupe's rear bench sits between the rear arches. Keep the deck
    # full width at the front seats, necking in only behind their tracks.
    deck = {}
    if not van and aft_z < -.95:
        deck['bench'] = Box((-.600, floor_y - .003, aft_z), (.600, floor_y, -.95))
        aft_z = -.95
    deck['deck'] = Box((-half, floor_y - .003, max(aft_z, -2.55)),
                       (half, floor_y, driver['rear'].low[2]))
    return {**deck, **{'driver_' + k: v for k, v in driver.items()},
            **{'passenger_' + k: v for k, v in passenger.items()}}


def shell_quads(parts):
    """Exact union of axis-aligned panels, without coincident internal faces.

    Split only at panel boundaries, so even partial joins (step, pedal mount,
    side returns) share edges. The Blender builder dissolves coplanar cuts.
    """
    boxes = list(parts.values())
    cuts = [sorted({round(c[i], 6) for box in boxes for c in box}) for i in range(3)]
    solid = set()
    for low, high in boxes:
        spans = [range(axis.index(round(a, 6)), axis.index(round(b, 6)))
                 for axis, a, b in zip(cuts, low, high)]
        if not all(spans):
            raise ValueError(f'Empty panel {low} .. {high}')
        solid.update(product(*spans))
    for cell in sorted(solid):
        for i, step in product(range(3), (-1, 1)):
            adjacent = list(cell)
            adjacent[i] += step
            if tuple(adjacent) in solid:
                continue
            face = []
            for u, v in ((0, 0), (1, 0), (1, 1), (0, 1)):
                corner = list(cell)
                corner[i] += int(step > 0)
                corner[(i + 1) % 3] += u
                corner[(i + 2) % 3] += v
                face.append(tuple(axis[k] for axis, k in zip(cuts, corner)))
            yield face if step > 0 else face[::-1]
