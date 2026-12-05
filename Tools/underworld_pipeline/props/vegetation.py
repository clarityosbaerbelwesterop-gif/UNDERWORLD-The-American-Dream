"""Vegetation set (T-VEG-01): geometry foliage for terrain distances (no alpha cards yet).

  SM_Veg_ChaparralBush_01  - low Californian scrub: 7 overlapping squashed leaf blobs on a dark base
  SM_Veg_ChaparralBush_02  - taller, sparser variant
  SM_Veg_OakTree_01        - coast live oak: leaning trunk, 3 limbs, broad crown of 9 leaf blobs
Seeded per asset; blobs get a slight random size/offset so instances do not read as clones.
Scattered over terrain tiles at runtime by TerrainTile.scatter() (MultiMesh).
"""
import math
import random


def _blobs(P, rng, n, spread, z0, r0, mat, squash=0.75, rand=0.25):
    for i in range(n):
        a = rng.random() * math.tau
        d = spread * math.sqrt(rng.random())
        r = r0 * (1.0 + (rng.random() - 0.5) * rand * 2)
        P.sphere((math.cos(a) * d, math.sin(a) * d, z0 + r * squash * (0.6 + 0.4 * rng.random())), r, mat,
                 segs=10, rings=6, scale=(1.0, 1.0 + (rng.random() - 0.5) * 0.3, squash))


def chaparral_bush(P):
    rng = random.Random(4101)
    P.sphere((0, 0, 0.12), 0.55, "wood_creosote", segs=8, rings=4, scale=(1.2, 1.1, 0.35), hemi=True)
    _blobs(P, rng, 7, 0.75, 0.25, 0.48, "chaparral")
    P.col_box((0, 0, 0.45), (1.6, 1.6, 0.9))


def chaparral_bush_tall(P):
    rng = random.Random(4102)
    for k in range(3):                                  # woody stems
        a = k * math.tau / 3
        P.tube([(0, 0, 0), (math.cos(a) * 0.3, math.sin(a) * 0.3, 0.9)], 0.04, "wood_creosote", segs=6)
    _blobs(P, rng, 6, 0.6, 0.75, 0.42, "chaparral", squash=0.85)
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
    _blobs(P, rng, 9, 3.2, 4.4, 1.7, "oak_leaves", squash=0.62, rand=0.3)
    P.col_box((0.2, 0.1, 1.5), (0.8, 0.8, 3.0))


VEGETATION = {
    "SM_Veg_ChaparralBush_01": (chaparral_bush, "Environment/Vegetation"),
    "SM_Veg_ChaparralBush_02": (chaparral_bush_tall, "Environment/Vegetation"),
    "SM_Veg_OakTree_01": (oak_tree, "Environment/Vegetation"),
}
