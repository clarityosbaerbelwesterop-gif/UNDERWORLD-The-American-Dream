"""Vegetation set (T-VEG-01): geometry foliage for terrain distances and masked street-tree sprays.

  SM_Veg_ChaparralBush_01  - low Californian scrub: 7 overlapping squashed leaf blobs on a dark base
  SM_Veg_ChaparralBush_02  - taller, sparser variant
  SM_Veg_OakTree_01        - coast live oak: leaning trunk, 3 limbs, broad crown of 9 leaf blobs
  SM_Veg_PlaneTree_01      - London plane (T-VEG-02), the Brooklyn kerb tree: straight trunk with
                             exfoliating bark, branching sprays of five-lobed leaves, a high crown that
                             leans over the road and is cut back 2.9 m behind the trunk (facades
                             stand 3 m behind the pits); front (-Y) = toward the road
                             (GPU report item 9: NY had Californian oaks)
Seeded per asset; blobs get a slight random size/offset so instances do not read as clones.
Scattered over terrain tiles at runtime by TerrainTile.scatter() (MultiMesh).
Materials of this set that are not in kit.MATERIALS (L9's table) are registered here.
"""
import math
import random

from . import kit, plane_materials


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


# ---------------------------------------------------------------- T-VEG-02 London plane
kit.GENERATED.setdefault("plane_bark", plane_materials.bark)
kit.GENERATED.setdefault("plane_leaves", plane_materials.leaves)
# Both recipes generate complete sRGB colors and data maps at 1.5 m per repeat.
kit.MATERIALS.setdefault("bark_plane", ("gen:plane_bark", (1.0, 1.0, 1.0), 1.5, 0.0, 0.0, 1.0))
kit.MATERIALS.setdefault("plane_leaves", ("gen:plane_leaves", (1.0, 1.0, 1.0), 1.5, 0.0, 0.0, 1.0))


def _plane_leaf_material(P):
    """Use a PNG with a hard glTF MASK for the sprays. Kit RGB tiles normally use JPEG."""
    import numpy as np

    color, rough, normal, mask = plane_materials.leaves(kit.TEX_SIZE, with_mask=True)
    pack = kit.PBR.pack_np_image
    name = "Prop_PlaneLeaves"
    orm = np.stack((np.ones_like(rough), rough, np.zeros_like(rough)), axis=2)
    mat = kit.PBR.make_pbr_material(
        "M_" + name,
        pack(f"T_{name}_D", np.dstack((color, mask))),
        pack(f"T_{name}_N", normal, True, "JPEG", 92),
        pack(f"T_{name}_ORM", orm, True, "JPEG", 88))
    mat.use_backface_culling = False
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    diffuse = bsdf.inputs["Base Color"].links[0].from_node
    clip = nt.nodes.new("ShaderNodeMath")
    clip.operation = "GREATER_THAN"
    clip.inputs[1].default_value = 0.4
    nt.links.new(diffuse.outputs["Alpha"], clip.inputs[0])
    nt.links.new(clip.outputs[0], bsdf.inputs["Alpha"])
    P.mat_index["plane_leaves"] = len(P.mats)
    P.mats.append(mat)


def _plane_limb(P, points, radii, sides):
    """Scale each transported ring around its knot, from the collar to the shoot tip."""
    mark = P.mark()
    P.tube(points, 1, "bark_plane", segs=sides)
    verts = [v for v in P.bm.verts if v not in mark]
    for i, (p, r) in enumerate(zip(points, radii)):
        for vertex in verts[i * sides:(i + 1) * sides]:
            vertex.co = p + (vertex.co - p) * r


def _plane_spray(P, rng, origin):
    """A loose whorl of curved, double-sided sprays, each narrowing at both ends."""
    vec = kit.Vector
    angle = rng.uniform(0, math.tau)
    faces = []
    for i in range(6):
        angle += rng.uniform(2.1, 2.7)
        outward = vec((math.cos(angle), math.sin(angle), rng.uniform(-0.65, 1.5))).normalized()
        across = vec((-math.sin(angle), math.cos(angle), rng.uniform(-1.4, 1.4))).normalized()
        length = rng.uniform(0.78, 1.43)
        spread = rng.uniform(0.28, 0.54)
        droop = rng.uniform(0.08, 0.42)
        for t, width in ((0, 0.16), (0.32, 0.86), (0.73, 1), (1, 0.37)):
            center = origin + outward * (length * t) - vec((0, 0, droop * t * t))
            edge = [P.bm.verts.new(center + across * (k * spread * width * rng.uniform(0.7, 1.15)))
                    for k in (-1, 1)]
            if t:
                faces.append(P.bm.faces.new((prev[0], edge[0], edge[1], prev[1])))
            prev = edge
    P._tag(faces, "plane_leaves", smooth=True)


def plane_tree(P):
    """London plane for a Brooklyn kerb pit, leaning over the road (-Y) away from the facade."""
    vec = kit.Vector
    rng = random.Random(4104)
    # Continuous flared bole, with offsets at each fork. Keep the pavement edge clear.
    trunk = list(map(vec, [(0, 0, 0), (0, 0, 0.26), (0.03, -0.02, 0.65),
                           (0.05, -0.06, 1.7), (0.03, -0.1, 2.75), (0.1, -0.17, 3.32),
                           (-0.08, -0.26, 3.96), (0.12, -0.36, 4.65), (0.05, -0.48, 5.3)]))
    _plane_limb(P, trunk, (0.48, 0.4, 0.36, 0.335, 0.32, 0.34, 0.28, 0.23, 0.17), 16)
    # Stagger the low spreading limbs and the taller central leaders. Branch origins are
    # actual trunk knots. Each pair of lateral shoots takes a different path to the light.
    leaders = [
        (5, (-1.56, -0.5, 5.18), (-2.85, -0.46, 6.63)),
        (5, (1.17, -1.02, 5.04), (2.54, -2.57, 6.92)),
        (6, (-0.83, -1.86, 5.48), (-1.35, -3.84, 7.24)),
        (6, (1.32, 0.33, 5.66), (2.76, 0.84, 7.39)),
        (7, (-0.88, 0.65, 6.12), (-1.67, 1.05, 8.13)),
        (7, (0.8, -1.27, 6.61), (1.34, -2.06, 8.88)),
        (8, (-0.29, -0.65, 7.18), (-0.67, -0.97, 9.18)),
    ]
    def offset(a, r, h):
        return vec((math.cos(a) * r, math.sin(a) * r, h))

    tips = []
    for root, elbow, top in leaders:
        start, bend, end = trunk[root], vec(elbow), vec(top)
        direction = math.atan2(end.y - start.y, end.x - start.x)
        limb = [start, start.lerp(bend, 0.5) + offset(direction + 1.1, 0.18, 0.22),
                bend, bend.lerp(end, 0.5) + offset(direction - 1.5, 0.23, -0.13), end]
        _plane_limb(P, limb, (0.195, 0.15, 0.116, 0.082, 0.045), 8)
        tips.append(end)
        for j, k in enumerate((2, 2, 3, 4)):
            a = direction + (-1 if j % 2 else 1) * rng.uniform(0.53, 1.48)
            source = limb[k]
            shoot = source + offset(a, rng.uniform(0.87, 1.66), rng.uniform(0.77, 1.59))
            middle = source.lerp(shoot, 0.54) + offset(a - 1.3, 0.17, rng.uniform(-0.32, 0.23))
            _plane_limb(P, [source, middle, shoot], (0.076, 0.048, 0.022), 5)
            tips.append(shoot)
            for side, base in ((-1, middle), (1, middle), (1, shoot)):
                b = a + side * rng.uniform(0.75, 1.92)
                twig = base + offset(b, rng.uniform(0.43, 0.93), rng.uniform(0.14, 0.89))
                _plane_limb(P, [base, twig], (0.028, 0.009), 4)
                tips.append(twig)

    # A few long upper laterals bridge gaps between the dominant leaders, keeping
    # the underside open. Spread the highest tufts across the shoulders of the crown.
    for index, target in ((0, (-2.9, -1.84, 8.22)), (1, (2.2, -2.71, 8.65)),
                          (2, (-0.21, -3.27, 8.95)), (3, (2.38, 0.26, 9.18)),
                          (4, (-1.71, -0.48, 9.46)), (6, (0.69, 0.31, 9.65))):
        source, tip = vec(leaders[index][2]), vec(target)
        elbow = source.lerp(tip, 0.55) + vec((0.14, 0.19, 0.04))
        _plane_limb(P, [source, elbow, tip], (0.044, 0.036, 0.017), 5)
        for side in (-1, 1):
            twig = elbow + vec((0.63 * side, -0.46, 0.76))
            _plane_limb(P, [elbow, twig], (0.029, 0.009), 4)
            tips.append(twig)
        tips.append(tip)

    _plane_leaf_material(P)
    leaves_start = P.mark()
    for tip in tips:
        _plane_spray(P, rng, tip)
    for vertex in P.bm.verts:
        if vertex not in leaves_start and vertex.co.z < 5.32:
            vertex.co.z = 5.32 + (vertex.co.z - 5.32) * 0.62

    # Roll the outer shoots inward instead of clipping to a plane. Reserve facade clearance
    # for the +/-0.17 rad yaw and decimation drift (test_street_tree, 3 m to the wall).
    def limit(x, start, span):
        return x if x < start else start + span * math.tanh((x - start) / span)

    for vertex in P.bm.verts:
        p = vertex.co
        p.x = math.copysign(limit(abs(p.x), 3.06, 1.4), p.x)
        p.y = limit(p.y, 1.61, 1.27 - 0.13 * abs(p.x))
        p.z = limit(p.z, 9.94, 1.65)
    kit.bmesh.ops.triangulate(P.bm, faces=list(P.bm.faces))
    P.bm.normal_update()

    # Preserve the authored trunk collision and clearance to the pedestrian route.
    P.col_box((0.03, -0.05, 1.7), (0.5, 0.5, 3.4))
    P.col_box((0.03, -0.05, 1.7), (0.5, 0.5, 3.4), rot=(0, 0, math.radians(45.0)))


VEGETATION = {
    "SM_Veg_ChaparralBush_01": (chaparral_bush, "Environment/Vegetation"),
    "SM_Veg_ChaparralBush_02": (chaparral_bush_tall, "Environment/Vegetation"),
    "SM_Veg_OakTree_01": (oak_tree, "Environment/Vegetation"),
    "SM_Veg_PlaneTree_01": (plane_tree, "Environment/Vegetation"),
}
