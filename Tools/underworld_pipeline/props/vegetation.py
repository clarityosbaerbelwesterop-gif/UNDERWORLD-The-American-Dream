"""Vegetation set (T-VEG-01): plants from leaf cards (foliage.py, T-LOOK-13).

  SM_Veg_ChaparralBush_01  - low Californian scrub: 7 overlapping squashed leaf blobs on a dark base
  SM_Veg_ChaparralBush_02  - taller, sparser variant
  SM_Veg_OakTree_01        - coast live oak: leaning trunk, 3 limbs, broad crown of 9 leaf blobs
  SM_Veg_PlaneTree_01      - London plane (T-VEG-02), the Brooklyn kerb tree: straight trunk with
                             camouflage bark, canopy from ~4.7 m, a high dome of 27 leaf masses that
                             leans over the road and is cut back 2.9 m behind the trunk (facades
                             stand 3 m behind the pits); front (-Y) = toward the road
                             (GPU report item 9: NY had Californian oaks)
Seeded per asset; blobs get a slight random size/offset so instances do not read as clones.
Scattered over terrain tiles at runtime by TerrainTile.scatter() (MultiMesh).
Materials of this set that are not in kit.MATERIALS (L9's table) are registered here.
"""
import math
import os
import random

import numpy as np

from . import kit
from .foliage import leaves


def _masses(rng, n, spread, z0, r0, squash=0.75, rand=0.25):
    """[(centre, radii)] of n overlapping leaf masses."""
    out = []
    for i in range(n):
        a = rng.random() * math.tau
        d = spread * math.sqrt(rng.random())
        r = r0 * (1.0 + (rng.random() - 0.5) * rand * 2)
        out.append(((math.cos(a) * d, math.sin(a) * d, z0 + r * squash * (0.6 + 0.4 * rng.random())),
                    (r, r * (1.0 + (rng.random() - 0.5) * 0.3), r * squash)))
    return out


def chaparral_bush(P):
    rng = random.Random(4101)
    P.sphere((0, 0, 0.12), 0.5, "bark_stem", segs=8, rings=4, scale=(1.2, 1.1, 0.30), hemi=True)
    leaves(P, "scrub", _masses(rng, 7, 0.75, 0.25, 0.48, 0.75), 0.52, density=9.0, seed=41, floor=0.02)
    P.col_box((0, 0, 0.45), (1.6, 1.6, 0.9))


def chaparral_bush_tall(P):
    rng = random.Random(4102)
    for k in range(3):                                  # woody stems
        a = k * math.tau / 3
        P.tube([(0, 0, 0), (math.cos(a) * 0.3, math.sin(a) * 0.3, 0.9)], 0.04, "bark_stem", segs=6)
    leaves(P, "scrub", _masses(rng, 6, 0.6, 0.75, 0.42, 0.85), 0.52, density=9.0, seed=42, floor=0.10)
    P.col_box((0, 0, 0.7), (1.4, 1.4, 1.4))


def oak_tree(P):
    rng = random.Random(4103)
    trunk = [(0, 0, 0), (0.15, 0.05, 1.4), (0.35, 0.1, 2.6)]
    P.tube(trunk, 0.32, "bark_oak", segs=10)
    limbs = [((0.35, 0.1, 2.6), (2.6, 0.8, 4.4)), ((0.35, 0.1, 2.6), (-1.9, 1.6, 4.8)), ((0.35, 0.1, 2.6), (0.6, -2.4, 4.6))]
    for a, b in limbs:
        mid = tuple((x + y) / 2 + (0.3 if i == 2 else 0.0) for i, (x, y) in enumerate(zip(a, b)))
        P.tube([a, mid, b], 0.16, "bark_oak", segs=8)
    # broad, low crown typical of coast live oaks
    crown = _masses(rng, 9, 3.2, 4.4, 1.7, 0.62, 0.3)
    crown += [((2.6, 0.8, 4.9), (1.5, 1.5, 0.95)), ((-1.9, 1.6, 5.2), (1.5, 1.4, 0.95)), ((0.6, -2.4, 5.0), (1.5, 1.5, 0.95))]   # one on every limb
    leaves(P, "oak", crown, 1.35, density=1.9, seed=43)
    P.col_box((0.2, 0.1, 1.5), (0.8, 0.8, 3.0))


# ---------------------------------------------------------------- T-VEG-02 London plane
def _cache_dir():
    root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
    return os.environ.get("UWP_CACHE") or os.path.join(root, ".cache", "uwp_sources")


def _lowpass(a, wavelength_px):
    """Periodic Gaussian low-pass (FFT): the result tiles exactly like its input."""
    f = np.fft.fftfreq(a.shape[0]).astype(np.float32)
    k2 = f[:, None] ** 2 + f[None, :] ** 2
    return np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-k2 * (wavelength_px ** 2) * 2.0))).astype(np.float32)


def _smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _gen_plane_bark(s):
    """London plane camouflage bark: the CC0 'bark_platanus' scan keeps its small flakes and cracks,
    its colour is replaced by tileable plates of brown-grey old bark, grey, olive and cream."""
    maps = kit.find_maps(_cache_dir(), "bark_platanus")
    if not maps:
        raise SystemExit("[VEG] texture set bark_platanus missing: "
                         "python3 Tools/underworld_pipeline/fetch_sources.py --groups vegetation")
    diff = kit._load(maps.get("diff"), s, False, (0.5, 0.5, 0.5))[:, :, :3]
    rough = kit._load(maps.get("rough"), s, True, (0.8,))[:, :, 0]
    nrm = kit._load(maps.get("nor"), s, True, (0.5, 0.5, 1.0))[:, :, :3].copy()
    lum = diff.mean(axis=2)
    detail = np.clip(lum / (_lowpass(lum, s / 24.0) + 1e-3), 0.6, 1.45)[:, :, None]
    rng = np.random.default_rng(4104)
    plates = _lowpass(rng.standard_normal((s, s)).astype(np.float32), s / 10.0)   # ~15 cm plates
    plates = (plates - plates.mean()) / (plates.std() + 1e-6)
    hue = _lowpass(rng.standard_normal((s, s)).astype(np.float32), s / 6.0)
    hue = (hue - hue.mean()) / (hue.std() + 1e-6)
    # sRGB-encoded, like the scans. First in-engine look (NY overcast, T-LOOK-04 haze) read as birch:
    # grey 0.58 / cream 0.80 came out near white with dark dots, so the plates sit one step darker,
    # closer together, and the cream patches are fewer.
    old = np.array([0.34, 0.31, 0.26], np.float32)
    grey = np.array([0.48, 0.48, 0.42], np.float32)
    olive = np.array([0.46, 0.46, 0.31], np.float32)
    cream = np.array([0.70, 0.66, 0.50], np.float32)
    mid = grey + (olive - grey) * _smoothstep(-0.4, 0.4, hue)[:, :, None]
    fresh = _smoothstep(0.65, 0.85, plates)[:, :, None]          # crisp plate edges
    aged = _smoothstep(-0.25, -0.05, plates)[:, :, None]
    col = old + (mid - old) * aged
    col = col + (cream - col) * fresh
    d = np.clip(col * detail, 0.0, 1.0)
    r = np.clip(rough - 0.06 * fresh[:, :, 0], 0.3, 0.95)
    # plates stand a little proud of the old bark: add their edges to the scan's normal map
    h = (aged + fresh)[:, :, 0] * 0.5
    nrm[:, :, 0] = np.clip(nrm[:, :, 0] - (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.9, 0.0, 1.0)
    nrm[:, :, 1] = np.clip(nrm[:, :, 1] + (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.9, 0.0, 1.0)
    return d, r, nrm


kit.GENERATED.setdefault("plane_bark", _gen_plane_bark)
# name: (texture source, tint, tile metres, metallic, roughness bias, normal strength) - see kit.MATERIALS
kit.MATERIALS.setdefault("bark_plane", ("gen:plane_bark", (1.0, 1.0, 1.0), 1.5, 0.0, 0.0, 1.0))
# forest_leaves_02 is a brown leaf-litter scan: the tint turns it green. (0.48, 0.66, 0.30) gave a
# linear albedo of 0.07 with almost no blue, which the closed leaf masses shade to near black under
# the NY sky; this gives ~0.12, a mid summer green like a plane's crown.
kit.MATERIALS.setdefault("plane_leaves", ("forest_leaves_02", (0.54, 0.90, 0.62), 1.5, 0.0, 0.08, 1.0))


def plane_tree(P):
    """London plane as a Brooklyn kerb tree, ~11.4 m tall, canopy from ~4.7 m.

    Built for the street: the pit sits 1 m behind the kerb and the facades 3 m behind the pit
    (all 801 NY buildings stand 9 m from the road centre), so the crown leans over the road
    (Blender -Y = Godot +Z = the front; place it turned to the road like the streetlights) and is
    cut back on the facade side: nothing reaches further than BACK_LIMIT behind the trunk.
    """
    # m behind the trunk axis (+Y), scale 1. test_street_tree: at the REQ placement (scale 0.9, turned
    # +-0.17 rad) every LOD stays >= 0.1 m off the facades 3.0 m behind the pits (3.1 left 3 mm: the
    # decimated LODs reach 6 cm further than LOD0)
    BACK_LIMIT = 2.9
    rng = random.Random(4104)
    lean = math.radians(3.0)                                                         # toward the light
    P.cyl((0, 0, 0.25), 0.44, 0.5, "bark_plane", segs=14, radius2=0.31)          # root flare
    P.cyl((0.03, -0.05, 1.95), 0.31, 2.9, "bark_plane", segs=14, radius2=0.23,
          rot=(-lean, math.radians(-0.8), 0))                                       # clear bole
    fork = (0.06, -0.18, 3.4)
    limbs = [(-90.0 - 38.0, 4.3, 40.0), (-90.0 + 34.0, 4.4, 44.0), (-90.0, 3.6, 30.0),   # over the road
             (8.0, 3.7, 40.0), (180.0 - 6.0, 3.6, 38.0), (90.0, 2.2, 22.0)]                # along / back
    for deg, length, tilt_deg in limbs:
        a = math.radians(deg + rng.uniform(-8.0, 8.0))
        tilt = math.radians(tilt_deg + rng.uniform(-4.0, 4.0))
        dx, dy, dz = math.cos(a) * math.sin(tilt), math.sin(a) * math.sin(tilt), math.cos(tilt)
        mid = (fork[0] + dx * length * 0.5, fork[1] + dy * length * 0.5, fork[2] + dz * length * 0.5 + 0.15)
        tip = (fork[0] + dx * length, fork[1] + dy * length, fork[2] + dz * length)
        P.tube([fork, mid], 0.15 if length > 3.0 else 0.11, "bark_plane", segs=9)
        P.tube([mid, tip], 0.10 if length > 3.0 else 0.07, "bark_plane", segs=8)
        if length > 3.0:
            for side in (-1.0, 1.0):                                                 # secondary branches
                b = a + side * rng.uniform(0.5, 0.8)
                bl = rng.uniform(1.5, 2.1)
                end = (mid[0] + math.cos(b) * bl * 0.7, mid[1] + math.sin(b) * bl * 0.7, mid[2] + bl * 0.7)
                if end[1] < BACK_LIMIT - 0.5:
                    P.tube([mid, end], 0.06, "bark_plane", segs=6)

    crown = []

    def mass(c, r, scale, segs=12, rings=7):
        """A leaf mass, pulled in from the facade side so it ends BACK_LIMIT behind the trunk."""
        y = min(c[1], BACK_LIMIT - r * scale[1])
        crown.append(((c[0], y, c[2]), (r * scale[0], r * scale[1], r * scale[2])))

    # crown: lumpy high dome over the road - masses on the shell of an offset ellipsoid (golden-angle
    # spiral, open underside), then the outline broken up, then filled from below
    cx, cy, cz = 0.0, -1.3, 7.5
    rx, ry, rz = 3.7, 3.9, 3.2
    n = 17
    for i in range(n):
        u = (i + 0.5) / n
        z = 1.0 - 1.7 * u
        r = math.sqrt(max(0.0, 1.0 - z * z))
        phi = i * 2.39996 + rng.uniform(-0.2, 0.2)
        k = rng.uniform(0.74, 0.92)
        mass((cx + math.cos(phi) * r * rx * k, cy + math.sin(phi) * r * ry * k, cz + z * rz * k),
             rng.uniform(1.15, 1.7),
             (1.0 + rng.uniform(-0.1, 0.1), 1.0 + rng.uniform(-0.12, 0.12), rng.uniform(0.7, 0.9)))
    for i in range(6):
        phi = i * math.tau / 6 + rng.uniform(-0.4, 0.4)
        rr = rng.uniform(0.95, 1.08)
        mass((cx + math.cos(phi) * rx * rr, cy + math.sin(phi) * ry * rr, cz + rng.uniform(-1.1, 1.5)),
             rng.uniform(0.75, 1.05), (1.0, 1.0, 0.8), segs=10, rings=6)
    for i in range(4):
        a = i * math.tau / 4 + 0.8
        mass((cx + math.cos(a) * 1.5, cy + math.sin(a) * 1.5, cz - 0.7), 1.55, (1.0, 1.0, 0.75))
    leaves(P, "plane", crown, 1.45, density=1.15, seed=44, floor=4.55,
           limit=lambda v: (max(-4.55 - v[0], 0.0) or min(4.55 - v[0], 0.0), min(BACK_LIMIT - v[1], 0.0) or max(-5.7 - v[1], 0.0), 0.0))
    # trunk only (nothing in the crown): two 0.5 m boxes, the second turned 45 deg, fit the 0.31 m
    # bole within +-4 cm all round (one 0.62 m box stood 13 cm proud of the bark at its corners)
    P.col_box((0.03, -0.05, 1.7), (0.5, 0.5, 3.4))
    P.col_box((0.03, -0.05, 1.7), (0.5, 0.5, 3.4), rot=(0, 0, math.radians(45.0)))


VEGETATION = {
    "SM_Veg_ChaparralBush_01": (chaparral_bush, "Environment/Vegetation"),
    "SM_Veg_ChaparralBush_02": (chaparral_bush_tall, "Environment/Vegetation"),
    "SM_Veg_OakTree_01": (oak_tree, "Environment/Vegetation"),
    "SM_Veg_PlaneTree_01": (plane_tree, "Environment/Vegetation"),
}
