"""UW_Bomber: Jason's worn leather bomber as a garment of our own (T-LOOK-08).

    blender -b --factory-startup --python-exit-code 1 --python Tools/underworld_pipeline/characters/build_bomber.py -- [--out DIR]

Pattern: the CC0 fisherman sweater by MRT/toigo (torso and set-in sleeves only). Everything that makes it
a bomber is ours: opened front, stand-up rib collar, rib hem and cuffs, zip, yoke, pockets, the cloth
simulation that puts in the folds, and the leather. Output is a MakeHuman-style garment
(.obj + .mhclo + maps) in Blender/Source/Characters/Wardrobe/UW_Bomber, so it fits every body.
Reference: Docs/ArtDirection/Concepts/CA_Jason_Turnaround_v01.jpg.
"""
import argparse
import json
import math
import os
import sys
import time

import bpy  # first: with the bpy wheel, bmesh and mathutils only exist after it
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "Tools"))
from underworld_pipeline.characters import jason_leather as LEATHER  # noqa: E402
from underworld_pipeline.characters import mh_loader as MH  # noqa: E402
from underworld_pipeline.characters import pbr_textures as PBR  # noqa: E402
from underworld_pipeline.characters import uv_raster as R  # noqa: E402
from underworld_pipeline.characters import wardrobe as W  # noqa: E402

BASE = "shirts01/clothes/toigo_fisherman_sweater"
LEATHER_P, RIB, ZIP = 0, 1, 2          # material zones, stored in the second UV layer's faces
SIZE = 2048
ZIP_W = 0.0105


def smoothstep(a, b, x):
    t = np.clip((np.asarray(x, dtype=np.float64) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# --------------------------------------------------------------------------- pattern
def islands(bm, uv):
    def key(l):
        return (l.vert.index, round(l[uv].uv.x, 4), round(l[uv].uv.y, 4))
    seen, out = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        stack, comp = [f], []
        seen.add(f)
        while stack:
            g = stack.pop()
            comp.append(g)
            for l in g.loops:
                for m in l.edge.link_loops:
                    if m.face not in seen and {key(l), key(l.link_loop_next)} == {key(m), key(m.link_loop_next)}:
                        seen.add(m.face)
                        stack.append(m.face)
        out.append(comp)
    return out


def ring_from(edges):
    """Ordered vertices of an open or closed chain of edges."""
    nb = {}
    for e in edges:
        a, b = e.verts
        nb.setdefault(a, []).append(b)
        nb.setdefault(b, []).append(a)
    ends = [v for v, n in nb.items() if len(n) == 1]
    v = ends[0] if ends else next(iter(nb))
    out, prev = [v], None
    while True:
        nxt = [w for w in nb[v] if w is not prev and w not in out[1:]]
        if not nxt or (nxt[0] is out[0]):
            break
        prev, v = v, nxt[0]
        out.append(v)
    return out, not ends


def band(bm, ring, closed, rows, zone, zone_l, st_l, uv, u0, v0):
    """Quads from `ring` through `rows` (lists of positions); st layer = metres along, 0..1 across."""
    lengths = [0.0]
    pts = ring + ([ring[0]] if closed else [])
    for a, b in zip(pts, pts[1:]):
        lengths.append(lengths[-1] + (a.co - b.co).length)
    prev = ring
    n = len(ring)
    height = [0.0]
    faces = []
    for r, row in enumerate(rows):
        cur = [bm.verts.new(p) for p in row]
        height.append(height[-1] + sum((c.co - p.co).length for c, p in zip(cur, prev)) / n)
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            f = bm.faces.new((prev[i], prev[j], cur[j], cur[i]))
            f[zone_l] = zone
            f.smooth = True
            s = (lengths[i], lengths[i + 1], lengths[i + 1], lengths[i])
            t = (height[r], height[r], height[r + 1], height[r + 1])
            for l, a, b in zip(f.loops, s, t):
                l[st_l].uv = (a, b)
                l[uv].uv = (u0 + a, v0 + b)
            faces.append(f)
        prev = cur
    return faces, prev


HIP_Y = -0.025


def hip_hull(obs, z0, z1, bins=96):
    """Largest radius around the hips per direction, smoothed: the shape a rib band is stretched over."""
    r = np.zeros(bins)
    for ob in obs:
        for v in ob.data.vertices:
            if z0 < v.co.z < z1 and abs(v.co.x) < 0.25:
                a = math.atan2(v.co.y - HIP_Y, v.co.x)
                k = int(round(a / (2 * math.pi) * bins)) % bins
                r[k] = max(r[k], math.hypot(v.co.x, v.co.y - HIP_Y))
    ang = np.arange(bins) / bins * 2 * math.pi
    pts = np.stack([np.cos(ang) * r, np.sin(ang) * r], 1)
    # support function of the convex hull, then back to a radius per direction
    fine = np.arange(720) / 720 * 2 * math.pi
    sup = (np.cos(fine)[:, None] * pts[:, 0] + np.sin(fine)[:, None] * pts[:, 1]).max(1)

    def radius(a):
        c = np.cos(fine - a)
        ok = c > 0.2
        return float((sup[ok] / c[ok]).min())
    return radius


def trim_shirt(ob, x_max=0.215, z_max=1.44):
    """Sleeve ends and the thick shirt collar would dent the jacket; there the shirt yields, not the leather."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    gone = [f for f in bm.faces if abs(f.calc_center_median().x) > x_max or f.calc_center_median().z > z_max]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()


def build_pattern(mh, arm, body, watch, worn):
    asset = W.find_asset(os.path.join(ROOT, ".cache", "uwp_sources"), ROOT, BASE)
    src, _ = mh.load_mhclo(asset["mhclo"], "UW_Bomber", inherit_shapes=False)
    src.vertex_groups.clear()
    bm = bmesh.new()
    bm.from_mesh(src.data)
    uv = bm.loops.layers.uv.active
    st_l = bm.loops.layers.uv.new("ST")
    zone_l = bm.faces.layers.int.new("zone")
    # keep front, back and the two sleeves; the knitted bands go
    keep = [c for c in islands(bm, uv) if len(c) > 200]
    if len(keep) != 4:
        raise W.WardrobeError(f"{BASE}: expected 4 large pattern pieces, found {len(keep)}")
    keep = {f for c in keep for f in c}
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in keep], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()

    # ease: a jacket stands off the shirt, most around the waist (blouson)
    nrm = {v: v.normal.copy() for v in bm.verts}
    for v in bm.verts:
        ax = abs(v.co.x)
        sleeve = float(smoothstep(0.19, 0.24, ax))
        blouse = float(smoothstep(1.24, 1.09, v.co.z)) * (1 - sleeve)
        neck = float(smoothstep(1.49, 1.55, v.co.z)) * (1 - sleeve)
        ease = 0.018 * (1 - sleeve) + 0.013 * sleeve + 0.014 * blouse - 0.008 * neck
        v.co += nrm[v] * ease

    # straight body: chest, waist and hem of a blouson are about equally wide
    rows = {}
    for v in bm.verts:
        if abs(v.co.x) < 0.20:
            rows.setdefault(round(v.co.z / 0.03), []).append(abs(v.co.x))
    half = {k: max(r) for k, r in rows.items()}
    for v in bm.verts:
        ax = abs(v.co.x)
        if ax < 0.205 and v.co.z < 1.36:
            k = round(v.co.z / 0.03)
            now = max(half.get(k, ax), half.get(k - 1, 0), half.get(k + 1, 0))
            want = 0.196 + 0.010 * float(smoothstep(1.10, 1.32, v.co.z))
            v.co.x *= 1 + max(0.0, want / now - 1) * float(smoothstep(1.37, 1.30, v.co.z))

    # the sweater hugs the spine; leather spans it, or the surplus would fold into a ridge there
    for _ in range(26):
        co = {v: v.co.copy() for v in bm.verts}
        for v in bm.verts:
            if v.is_boundary or abs(v.co.x) > 0.19 or v.co.z > 1.47:
                continue
            m = sum((co[e.other_vert(v)] for e in v.link_edges), Vector()) / len(v.link_edges)
            v.co = v.co.lerp(m, 0.5)

    # sleeves end above the watch, with room for a 5.5 cm rib cuff
    for s, name in ((1, "Left"), (-1, "Right")):
        bone = arm.data.bones[f"{name}LowerArm"]
        el, wr = Vector(bone.head_local), Vector(bone.tail_local)
        d = (wr - el).normalized()
        if s > 0:
            limit = min((p.co - el).dot(d) for p in watch.data.vertices) - 0.004 - 0.055
        ends = [v for v in bm.verts if v.is_boundary and v.co.x * s > 0.35]
        cut = sum((v.co - el).dot(d) for v in ends) / len(ends) - limit
        for v in bm.verts:
            if v.co.x * s > 0.25:
                along = (v.co - el).dot(d)
                v.co -= d * cut * float(smoothstep(-0.05, limit + cut, along))
        print(f"[BOMBER] sleeve {name} shortened by {cut * 1000:.0f} mm")

    # front opening along the centre line
    mid = [e for e in bm.edges if not e.is_boundary and all(abs(v.co.x) < 2.5e-3 and v.co.y < 0 for v in e.verts)]
    bmesh.ops.split_edges(bm, edges=mid)
    bm.verts.ensure_lookup_table()
    for v in bm.verts:
        ax = abs(v.co.x)
        if v.co.y > 0.0 or ax > 0.175 or not v.link_faces:
            continue
        side = 1.0 if sum(f.calc_center_median().x for f in v.link_faces) > 0 else -1.0
        z = v.co.z
        gap = 0.052 + 0.034 * float(smoothstep(1.50, 1.38, z)) - 0.004 * float(smoothstep(1.15, 1.03, z))
        front = float(smoothstep(0.0, -0.05, v.co.y))
        v.co.x = side * (ax + front * gap * max(0.0, 1.0 - ax / 0.175))

    # chains: neck, hem, cuffs, two front edges
    def border(pred):
        return [e for e in bm.edges if e.is_boundary and pred(e)]

    def edge_mid(e):
        return (e.verts[0].co + e.verts[1].co) * 0.5
    front_e = border(lambda e: edge_mid(e).y < -0.05 and 0.03 < abs(edge_mid(e).x) < 0.12
                     and abs((e.verts[0].co - e.verts[1].co).normalized().z) > 0.6)
    fs = set(front_e)
    neck_e = border(lambda e: e not in fs and edge_mid(e).z > 1.45)
    hem_e = border(lambda e: e not in fs and edge_mid(e).z < 1.12 and abs(edge_mid(e).x) < 0.25)
    cuff_e = {s: border(lambda e, s=s: e not in fs and edge_mid(e).x * s > 0.35) for s in (1, -1)}

    trees = [(W._bvh(body), 0.0)] + [(W._bvh(o), 0.007) for o in worn]

    def off_body(p, dist):
        for tree, need in trees:
            loc, n, _, far = tree.find_nearest(p)
            d, need = (p - loc).dot(n), need or dist
            if d < need and far < 0.05:
                p = p + n * (need - d)
        return p

    # rib collar: stands 4 cm, follows the neck
    ring, closed = ring_from(neck_e)
    for _ in range(12):
        co = [v.co.copy() for v in ring]
        for i in range(1, len(ring) - 1):
            ring[i].co = off_body(co[i].lerp((co[i - 1] + co[i + 1]) / 2, 0.5), 0.011)
    # the leather next to it starts clear of the shoulders as well
    for v in bm.verts:
        if v.co.z > 1.40 and v not in ring:
            v.co = off_body(v.co, 0.010)
    print(f"[BOMBER] neck {len(neck_e)} edges, ring {len(ring)}, ends {tuple(round(c, 3) for c in ring[0].co)} {tuple(round(c, 3) for c in ring[-1].co)}")
    rows = []
    for h, lean in ((0.012, -0.003), (0.025, -0.009), (0.038, -0.014)):
        row = []
        for v in ring:
            out = Vector((v.co.x, (v.co.y + 0.02) * 0.9, 0)).normalized()
            row.append(off_body(v.co + Vector((0, -0.16, 1.0)).normalized() * h + out * lean, 0.010))
        rows.append(row)
    done = [set(band(bm, ring, closed, rows, RIB, zone_l, st_l, uv, 1.2, 0.0)[1])]
    # rib hem 6 cm, hugs the hips
    ring, closed = ring_from(hem_e)
    level = max(v.co.z for v in ring) - 0.004
    for v in ring:
        v.co.z = level
    hull = hip_hull([body] + worn, level - 0.075, level + 0.015)
    for v in bm.verts:
        if v.co.z < level + 0.12 and abs(v.co.x) < 0.26 and v.co.z > level + 1e-4:
            x, y = v.co.x, v.co.y - HIP_Y
            a, r = math.atan2(y, x), math.hypot(x, y)
            k = 1.0 - (v.co.z - level) / 0.12
            want = hull(a) + 0.016
            if r < want:
                v.co.x, v.co.y = math.cos(a) * (r + (want - r) * k), HIP_Y + math.sin(a) * (r + (want - r) * k)
    rows = []
    for h, k in ((0.006, 0.15), (0.022, 0.80), (0.042, 1.0), (0.060, 1.0)):
        row = []
        for v in ring:
            x, y = v.co.x, v.co.y - HIP_Y
            r = math.hypot(x, y)
            want = hull(math.atan2(y, x)) + 0.007
            r = r + (want - r) * k if want < r else want
            a = math.atan2(y, x)
            row.append(Vector((math.cos(a) * r, HIP_Y + math.sin(a) * r, level - h)))
        rows.append(row)
    done.append(set(band(bm, ring, closed, rows, RIB, zone_l, st_l, uv, 1.2, 0.1)[1]))
    # rib cuffs, end above the watch
    for s, name in ((1, "Left"), (-1, "Right")):
        bone = arm.data.bones[f"{name}LowerArm"]
        d = (Vector(bone.tail_local) - Vector(bone.head_local)).normalized()
        ring, closed = ring_from(cuff_e[s])
        c = sum((v.co for v in ring), Vector()) / len(ring)
        length = 0.055
        rows = []
        for k, (h, shrink) in enumerate(((0.10, 0.97), (0.40, 0.80), (0.70, 0.76), (1.0, 0.77))):
            row = []
            for v in ring:
                p = v.co + d * (length * h - (v.co - c).dot(d) * h)
                axis = c + d * (p - c).dot(d)
                row.append(off_body(axis + (p - axis) * shrink, 0.0055))
            rows.append(row)
        band(bm, ring, closed, rows, RIB, zone_l, st_l, uv, 1.2, 0.2 + (0.1 if s < 0 else 0.0))
    # zip tape on both front edges, from the hem's end to the top of the collar
    bm.edges.ensure_lookup_table()
    front_e = border(lambda e: edge_mid(e).y < 0 and abs(edge_mid(e).x) < 0.2
                     and not any(e.verts[0] in d and e.verts[1] in d for d in done))
    for s in (1, -1):
        ring, closed = ring_from([e for e in front_e if edge_mid(e).x * s > 0])
        print(f"[BOMBER] front {s:+d}: ring {len(ring)}, ends {tuple(round(c, 3) for c in ring[0].co)} {tuple(round(c, 3) for c in ring[-1].co)}")
        rows = [[v.co + Vector((-s * ZIP_W, -0.002, 0)) for v in ring]]
        band(bm, ring, closed, rows, ZIP, zone_l, st_l, uv, 1.2, 0.4 + (0.05 if s < 0 else 0.0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # outside is outside: the back of the jacket must look backwards
    back = [f for f in bm.faces if f.calc_center_median().y > 0.05 and abs(f.normal.y) > 0.7]
    if sum(f.normal.y for f in back) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(src.data)
    bm.free()
    for p in src.data.polygons:
        p.use_smooth = True
    return src


def layout_uv(ob):
    """Panels keep the sweater's sewing pattern; bands are already metric. Same texel density, no rotation."""
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    me = ob.data
    zone = me.attributes["zone"].data
    me.uv_layers.active = me.uv_layers[0]
    me.uv_layers[0].active_render = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.seams_from_islands()
    bpy.ops.object.mode_set(mode="OBJECT")
    # the opened front changed its shape: unwrap the leather again along the pattern's own seams
    for p in me.polygons:
        p.select = zone[p.index].value == LEATHER_P
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0)
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, rotate_method="CARDINAL", margin=0.004, margin_method="FRACTION", shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


# --------------------------------------------------------------------------- cloth
def subdivide(ob):
    sub = ob.modifiers.new("Sub", "SUBSURF")
    sub.levels = sub.render_levels = 1
    sub.boundary_smooth = "PRESERVE_CORNERS"
    sub.uv_smooth = "NONE"
    W._apply(ob, sub)


def simulate(ob, colliders, frames=60, self_collision=True):
    """Drape the pattern on the body. Folds are simulated on 1 cm quads, then subdivided once more."""
    t0 = time.time()
    subdivide(ob)
    me = ob.data
    n = len(me.vertices)
    P = np.empty(n * 3)
    me.vertices.foreach_get("co", P)
    P = P.reshape(n, 3)
    zone = np.empty(len(me.polygons), dtype=np.int32)
    me.attributes["zone"].data.foreach_get("value", zone)
    is_band, is_zip = np.zeros(n, bool), np.zeros(n, bool)
    for p in me.polygons:
        if zone[p.index] == RIB:
            is_band[list(p.vertices)] = True
        elif zone[p.index] == ZIP:
            is_zip[list(p.vertices)] = True
    ax = np.abs(P[:, 0])
    # rest shape: more leather than room, so it folds; sleeves most of all
    sh, el = np.array([0.20, 0.03, 1.49]), np.array([0.49, -0.20, 1.155])
    d = (el - sh) / np.linalg.norm(el - sh)
    Q = P * np.array([np.sign(1), 1, 1])
    Q[:, 0] = ax
    s = np.clip(((Q - sh) @ d) / np.linalg.norm(el - sh), 0, 1.2)
    sleeve = smoothstep(0.20, 0.25, ax)
    rest = Q + (sleeve * s * 0.070 * np.linalg.norm(el - sh))[:, None] * d
    torso = 1 - sleeve
    rest[:, 2] -= torso * smoothstep(1.46, 1.05, Q[:, 2]) * 0.014
    c = np.array([0.0, -0.02])
    grow_w = (torso * smoothstep(1.50, 1.30, Q[:, 2]) * (~is_band) * smoothstep(0.03, -0.03, Q[:, 1]))[:, None] * 0.015
    rest[:, :2] += (rest[:, :2] - c) * grow_w
    rest[:, 0] *= np.sign(P[:, 0]) + (P[:, 0] == 0)
    # uneven leather: without it both sides would fold like a mirror
    rng = np.random.default_rng(1207)
    N = np.empty(n * 3)
    me.vertices.foreach_get("normal", N)
    N = N.reshape(n, 3)
    wob = np.zeros(n)
    for f, a in ((9, 0.0022), (17, 0.0014), (31, 0.0007)):
        for _ in range(3):
            k = rng.normal(size=3)
            k *= f * 2 * math.pi / np.linalg.norm(k) / 2.2
            wob += a / 1.7 * np.sin(P @ k + rng.uniform(0, 6.28))
    start = P + N * (wob * (~is_band))[:, None]
    ob.shape_key_add(name="Basis", from_mix=False)
    kb = ob.shape_key_add(name="Rest", from_mix=False)
    kb.data.foreach_set("co", rest.ravel())
    ob.data.shape_keys.key_blocks[0].data.foreach_set("co", start.ravel())
    me.vertices.foreach_set("co", start.ravel())
    pin = ob.vertex_groups.new(name="Pin")
    collar = P[is_band & (P[:, 2] > 1.42)]
    near = np.array([np.min(np.linalg.norm(collar - p, axis=1)) if p[2] > 1.42 else 1.0 for p in P])
    w = np.maximum(is_band * 1.0, 0.7 * smoothstep(0.022, 0.004, near))
    for i in np.nonzero(w > 1e-3)[0]:
        pin.add([int(i)], float(w[i]), "REPLACE")
    for col in colliders:
        m = col.modifiers.new("Collision", "COLLISION")
        m.settings.thickness_outer = 0.004
        m.settings.thickness_inner = 0.02
        m.settings.cloth_friction = 8
    cl = ob.modifiers.new("Cloth", "CLOTH")
    st = cl.settings
    st.quality = 7
    st.mass = 0.45
    st.air_damping = 2.0
    st.tension_stiffness = 60
    st.compression_stiffness = 45
    st.shear_stiffness = 25
    st.bending_stiffness = 6.0
    st.tension_damping = st.compression_damping = st.shear_damping = 20
    st.bending_damping = 2.0
    st.vertex_group_mass = "Pin"
    st.pin_stiffness = 1.0
    st.rest_shape_key = kb
    cl.collision_settings.collision_quality = 4
    cl.collision_settings.distance_min = 0.004
    cl.collision_settings.use_self_collision = self_collision
    cl.collision_settings.self_distance_min = 0.004
    skip = ob.vertex_groups.new(name="Zip")
    skip.add([int(i) for i in np.nonzero(is_zip)[0]], 1.0, "REPLACE")
    cl.collision_settings.vertex_group_self_collisions = "Zip"
    cl.point_cache.frame_start, cl.point_cache.frame_end = 1, frames
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
        if f in (2, 5, 10, 20, 40):
            print(f"[BOMBER] frame {f}: {time.time() - t0:.0f} s", flush=True)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg).to_mesh()
    out = np.empty(n * 3)
    ev.vertices.foreach_get("co", out)
    out = out.reshape(n, 3)
    ob.evaluated_get(dg).to_mesh_clear()
    ob.modifiers.remove(cl)
    ob.shape_key_clear()
    ob.vertex_groups.clear()
    me.attributes.new("pattern", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", P.ravel().astype(np.float32))
    nb = neighbours(me)
    out = np.where(is_band[:, None], out, smooth_field(out, nb, 1, 0.3))
    out = straighten_front(me, out, zone)
    me.vertices.foreach_set("co", out.ravel())
    me.update()
    game = bpy.data.objects.new("UW_Bomber_Game", me.copy())
    bpy.context.scene.collection.objects.link(game)
    subdivide(ob)
    print(f"[BOMBER] cloth: {n} vertices, {frames} frames, moved mean {np.linalg.norm(out - start, axis=1).mean() * 1000:.1f} mm, "
          f"max {np.linalg.norm(out - start, axis=1).max() * 1000:.1f} mm")
    me = ob.data
    fine, pattern = np.empty(len(me.vertices) * 3), np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", fine)
    me.attributes["pattern"].data.foreach_get("vector", pattern)
    return pattern.reshape(-1, 3), fine.reshape(-1, 3), game


def straighten_front(me, co, zone):
    """A zip is stiff: even out both front edges, let 4 cm of leather follow, and lay the zip tape along them."""
    co = co.copy()
    st = np.empty(len(me.loops) * 2)
    me.uv_layers["ST"].data.foreach_get("uv", st)
    st = st.reshape(-1, 2)
    lv = np.empty(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", lv)
    nb = neighbours(me)
    edge_all, delta = np.zeros(len(co), bool), np.zeros_like(co)
    for side in (1, -1):
        t_of, s_of = {}, {}
        for p in me.polygons:
            if zone[p.index] == ZIP and p.center.x * side > 0:
                for li in p.loop_indices:
                    s_of[int(lv[li])], t_of[int(lv[li])] = st[li]
        edge = sorted((v for v, t in t_of.items() if t < 1e-5), key=lambda v: s_of[v])
        c = co[edge]
        s = np.array([s_of[v] for v in edge])
        flat = c.copy()
        for _ in range(60):
            flat[1:-1] += 0.5 * ((flat[:-2] + flat[2:]) / 2 - flat[1:-1])
        flat = flat * 0.8 + c * 0.2
        delta[edge] = flat - c
        edge_all[edge] = True
        for v, t in t_of.items():
            p = np.array([np.interp(s_of[v], s, flat[:, k]) for k in range(3)])
            co[v] = p + np.array([-side * t, -0.18 * t, 0.0])
    # the leather behind the zip follows softly
    fade = smooth_field(edge_all.astype(float), nb, 14, 0.5)
    spread = smooth_field(delta, nb, 14, 0.5) / np.maximum(fade, 1e-4)[:, None]
    is_zip = np.zeros(len(co), bool)
    for p in me.polygons:
        if zone[p.index] == ZIP:
            is_zip[list(p.vertices)] = True
    follow = np.clip(fade / 0.25, 0, 1) * ~is_zip
    return co + spread * follow[:, None]


def neighbours(me):
    e = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", e)
    e = e.reshape(-1, 2)
    return np.concatenate([e[:, 0], e[:, 1]]), np.concatenate([e[:, 1], e[:, 0]])


def smooth_field(x, nb, rounds, factor=0.5):
    i, j = nb
    n = len(x)
    cnt = np.bincount(i, minlength=n).astype(np.float64)
    x = np.asarray(x, dtype=np.float64).copy()
    for _ in range(rounds):
        if x.ndim == 1:
            avg = np.bincount(i, x[j], n) / cnt
        else:
            avg = np.stack([np.bincount(i, x[j, k], n) / cnt for k in range(x.shape[1])], 1)
        x += (avg - x) * factor
    return x


# --------------------------------------------------------------------------- textures
def line_distance(p, a, b):
    """2D distance of points p[...,2] to the segment a-b, and the position along it in metres."""
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    ab = b - a
    n = float(np.linalg.norm(ab))
    t = np.clip(((p - a) @ ab) / (n * n), 0, 1)
    return np.linalg.norm(p - (a + t[..., None] * ab), axis=-1), t * n


def leather_maps(hi, pattern, folded, lo, size=SIZE):
    """D, N, ORM from the fine mesh (folds, cavities) and the pattern (seams, pockets, ribs, zip)."""
    me = hi.data
    me.calc_loop_triangles()
    T = np.empty(len(me.loop_triangles) * 3, dtype=np.int64)
    me.loop_triangles.foreach_get("loops", T)
    T = T.reshape(-1, 3)
    TP = np.empty(len(me.loop_triangles), dtype=np.int64)
    me.loop_triangles.foreach_get("polygon_index", TP)
    LV = np.empty(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", LV)

    def loops_uv(m, name_or_i):
        a = np.empty(len(m.loops) * 2)
        m.uv_layers[name_or_i].data.foreach_get("uv", a)
        return a.reshape(-1, 2)
    U, ST = loops_uv(me, 0), loops_uv(me, "ST")
    zone = np.empty(len(me.polygons), dtype=np.int32)
    me.attributes["zone"].data.foreach_get("value", zone)
    Nv = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("normal", Nv)
    Nv = Nv.reshape(-1, 3)
    nb = neighbours(me)
    fine = ((folded - smooth_field(folded, nb, 6)) * Nv).sum(1)
    broad = ((folded - smooth_field(folded, nb, 60)) * Nv).sum(1)
    V = LV[T]
    # one raster for everything that comes from the fine mesh
    attr = np.concatenate([Nv[V], pattern[V], ST[T], fine[V][..., None], broad[V][..., None],
                           np.repeat(zone[TP][:, None, None] == RIB, 3, 1), np.repeat(zone[TP][:, None, None] == ZIP, 3, 1)], -1)
    img, mask = R.raster(U[T], attr, size)
    border = R.border_distance(mask, 40)
    img, _ = R.grow(img, mask, 12)
    n_hi = img[..., 0:3]
    pat = img[..., 3:6]
    s, t = img[..., 6], img[..., 7]
    cav, bulge = img[..., 8] * 1000, img[..., 9] * 1000           # millimetres
    rib, zipm = img[..., 10] > 0.5, img[..., 11] > 0.5
    leather = ~(rib | zipm)

    # texels per metre of the leather panels
    A = U[T[zone[TP] == LEATHER_P]] * size
    B = pattern[V[zone[TP] == LEATHER_P]]
    a2 = np.abs((A[:, 1, 0] - A[:, 0, 0]) * (A[:, 2, 1] - A[:, 0, 1]) - (A[:, 2, 0] - A[:, 0, 0]) * (A[:, 1, 1] - A[:, 0, 1])).sum() / 2
    a3 = np.linalg.norm(np.cross(B[:, 1] - B[:, 0], B[:, 2] - B[:, 0]), axis=1).sum() / 2
    ppm = math.sqrt(a2 / a3)
    print(f"[BOMBER] {ppm:.0f} px/m, UV use {mask.mean() * 100:.0f} %")

    # ---- seams as signed ridges: d = distance (m) to the seam line, run = metres along it
    x, y, z = pat[..., 0], pat[..., 1], pat[..., 2]
    ax = np.abs(x)
    torso = ax < 0.215
    back, front = (y > 0.0) & torso, (y <= 0.0) & torso
    seams = [(border / ppm, (pat @ np.array([0.62, 0.55, 0.56], np.float32)), leather)]
    yoke = 1.462 - 0.55 * np.maximum(ax - 0.02, 0) ** 2 / 0.2
    seams.append((np.abs(z - yoke), x, leather & back))
    panel_x = 0.150 - 0.030 * smoothstep(1.40, 1.10, z).astype(np.float32)
    seams.append((np.where(z < yoke, np.abs(ax - panel_x) * 0.96, 1.0), z, leather & back))
    height = np.zeros((size, size), np.float32)                    # millimetres
    dark = np.zeros_like(height)
    worn = np.zeros_like(height)
    thread = np.zeros_like(height)
    for d, run, where in seams:
        g = np.exp(-(d / 0.0011) ** 2) * where
        lip = np.exp(-((d - 0.0042) / 0.0030) ** 2) * where
        height += -0.55 * g + 0.33 * lip
        dark += 0.62 * g
        worn += 0.45 * lip
        st = np.exp(-((d - 0.0052) / 0.00062) ** 2) * where * np.clip(np.sin(run * 2 * math.pi / 0.0040) * 2.2 + 0.9, 0, 1)
        thread += st
        height += 0.16 * st - 0.10 * np.exp(-((d - 0.0052) / 0.0011) ** 2) * where
        pucker = np.exp(-(d / 0.013) ** 2) * where * np.sin(run * 2 * math.pi / 0.017 + 2.1 * np.sin(run * 71))
        height += 0.10 * pucker
    # slanted welt pockets
    q = np.stack([ax, z], -1)
    d, run = line_distance(q, (0.128, 1.215), (0.157, 1.080))
    fr = leather & front
    inside = (d < 0.0095) * fr
    edge = np.exp(-((d - 0.0095) / 0.0010) ** 2) * fr
    slit = np.exp(-(d / 0.0011) ** 2) * fr * (run > 0.004) * (run < 0.134)
    st = np.exp(-((d - 0.0125) / 0.00062) ** 2) * fr * np.clip(np.sin((run + 0.6 * d) * 2 * math.pi / 0.0040) * 2.2 + 0.9, 0, 1)
    height += 0.42 * inside - 0.35 * edge - 0.9 * slit + 0.14 * st
    dark += 0.55 * edge + 0.95 * slit
    worn += 0.55 * inside * np.exp(-((d - 0.006) / 0.003) ** 2)
    thread += st

    # ---- leather itself
    hide, valley, crease, relief = LEATHER._grain(size, 531)
    rng = np.random.default_rng(77)
    blot = LEATHER._sample(rng.standard_normal((11, 11), dtype=np.float32), size, repeat=True)
    mid_n = LEATHER._sample(rng.standard_normal((67, 61), dtype=np.float32), size, repeat=True)
    # flex cracks run across the folds where the leather is bent sharply
    crack = np.exp(-14 * LEATHER._sample(rng.standard_normal((size // 9, size // 22), dtype=np.float32), size, repeat=True) ** 2)
    ridge = np.clip(cav / 0.30, 0, 1) * 0.60 + np.clip(bulge / 9.0, 0, 1) * 0.10
    groove = np.clip(-cav / 0.30, 0, 1) * 0.45 + np.clip(-bulge / 9.0, 0, 1) * 0.10
    elbow = np.exp(-(((ax - 0.36) / 0.055) ** 2 + ((y - 0.02) / 0.06) ** 2))
    shoulder = np.exp(-(((ax - 0.19) / 0.05) ** 2 + ((z - 1.52) / 0.035) ** 2))
    rub = np.clip((ridge + 0.60 * worn + 0.34 * elbow + 0.26 * shoulder) * (0.72 + 0.30 * mid_n + 0.16 * hide), 0, 1.3) * leather
    height += relief * 0.9 * (1 - 0.45 * np.clip(rub, 0, 1)) * leather - 0.07 * crack * np.clip(ridge + groove, 0, 1) * leather
    base = np.array([0.212, 0.166, 0.136], np.float32)
    tone = 1 + 0.055 * hide + 0.085 * blot + 0.045 * mid_n - 0.10 * valley - 0.05 * crease - 0.10 * crack * np.clip(ridge, 0, 1)
    color = base * tone[..., None]
    color += np.clip(rub, 0, 1.2)[..., None] * np.array([0.100, 0.081, 0.062], np.float32)
    color *= (1 - 0.34 * np.clip(groove, 0, 1))[..., None]
    color *= (1 - np.clip(dark, 0, 0.85))[..., None]
    color = color * (1 - thread.clip(0, 1)[..., None] * 0.65) + thread.clip(0, 1)[..., None] * 0.65 * np.array([0.34, 0.265, 0.20], np.float32)
    rough = 0.56 + 0.030 * hide + 0.045 * valley - 0.095 * np.clip(rub, 0, 1) + 0.13 * np.clip(groove, 0, 1) + 0.03 * mid_n + 0.12 * thread.clip(0, 1)

    # ---- ribs and zip
    ribs = 0.5 + 0.5 * np.cos(s * 2 * math.pi / 0.0046)
    yarn = np.sin(t * 2 * math.pi / 0.0021 + 1.6 * np.cos(s * 2 * math.pi / 0.0046))
    fuzz = LEATHER._sample(rng.standard_normal((size // 2, size // 2), dtype=np.float32), size, repeat=True)
    k_col = np.array([0.150, 0.112, 0.090], np.float32) * (0.66 + 0.42 * ribs + 0.06 * yarn + 0.05 * fuzz)[..., None]
    k_h = 0.62 * ribs + 0.09 * yarn * ribs
    tooth = np.clip(np.sin(s * 2 * math.pi / 0.0026) * 3, -1, 1) * 0.5 + 0.5
    teeth = zipm & (t > 0.0052)
    z_col = np.where(teeth[..., None], np.array([0.47, 0.43, 0.37], np.float32) * (0.45 + 0.60 * tooth)[..., None],
                     np.array([0.115, 0.088, 0.072], np.float32) * (1 + 0.12 * np.sin(s * 2 * math.pi / 0.0009))[..., None])
    color = np.where(rib[..., None], k_col, np.where(zipm[..., None], z_col, color))
    height = np.where(rib, k_h, np.where(zipm, np.where(teeth, 0.75 * tooth, 0.06 * np.sin(s * 2 * math.pi / 0.0012)), height))
    rough = np.where(rib, 0.90, np.where(zipm, np.where(teeth, 0.36, 0.86), rough))
    metal = np.where(teeth, 0.92, 0.0)

    # ---- normal: fold normals of the fine mesh in the tangent frame of the game mesh + relief in mm
    ml = lo.data
    ml.uv_layers.active = ml.uv_layers[0]
    ml.calc_loop_triangles()
    ml.calc_tangents(uvmap=ml.uv_layers[0].name)
    TL = np.empty(len(ml.loop_triangles) * 3, dtype=np.int64)
    ml.loop_triangles.foreach_get("loops", TL)
    TL = TL.reshape(-1, 3)
    n3 = len(ml.loops)
    ln, lt, lb = np.empty(n3 * 3), np.empty(n3 * 3), np.empty(n3)
    ml.loops.foreach_get("normal", ln)
    ml.loops.foreach_get("tangent", lt)
    ml.loops.foreach_get("bitangent_sign", lb)
    ln, lt = ln.reshape(-1, 3), lt.reshape(-1, 3)
    fr_img, m2 = R.raster(loops_uv(ml, 0)[TL], np.concatenate([ln[TL], lt[TL], lb[TL][..., None]], -1), size)
    fr_img, _ = R.grow(fr_img, m2, 16)
    n_l = fr_img[..., 0:3] / np.maximum(np.linalg.norm(fr_img[..., 0:3], axis=-1, keepdims=True), 1e-6)
    t_l = fr_img[..., 3:6]
    t_l = t_l - n_l * (t_l * n_l).sum(-1, keepdims=True)
    t_l /= np.maximum(np.linalg.norm(t_l, axis=-1, keepdims=True), 1e-6)
    b_l = np.cross(n_l, t_l) * np.sign(fr_img[..., 6:7] + 1e-6)
    n_h = n_hi / np.maximum(np.linalg.norm(n_hi, axis=-1, keepdims=True), 1e-6)
    nx, ny, nz = (n_h * t_l).sum(-1), (n_h * b_l).sum(-1), np.maximum((n_h * n_l).sum(-1), 0.25)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * ppm / 1000
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * ppm / 1000
    nx, ny = nx / nz - gx, ny / nz - gy
    k = 1 / np.sqrt(nx * nx + ny * ny + 1)
    normal = np.stack([nx * k, ny * k, k], -1) * 0.5 + 0.5
    ao = np.clip(1 - 0.30 * np.clip(groove, 0, 1) - 0.55 * np.clip(dark, 0, 1) - np.where(rib, 0.40 * (1 - ribs), 0), 0.2, 1)
    orm = np.stack([ao, np.clip(rough, 0.3, 1), metal], -1)
    m = mask | (border > 0)
    out = []
    for a in (color, normal, orm):
        a, _ = R.grow(np.clip(a, 0, 1).astype(np.float32), m, 14)
        out.append(a)
    out[1][~R.grow(np.zeros((size, size, 1), np.float32), m, 14)[1]] = (0.5, 0.5, 1.0)
    return out


# --------------------------------------------------------------------------- game mesh and export
def protected_reduce(ob, tris):
    """Collapse to a triangle target without touching seams, borders and bands (their texture would tear)."""
    me = ob.data
    uv = me.uv_layers[0].data
    first, keep = {}, set()
    for p in me.polygons:
        for li in p.loop_indices:
            v = me.loops[li].vertex_index
            k = (round(uv[li].uv.x, 5), round(uv[li].uv.y, 5))
            if first.setdefault(v, k) != k:
                keep.add(v)
    use = np.zeros(len(me.edges), dtype=np.int32)
    for p in me.polygons:
        for li in p.loop_indices:
            use[me.loops[li].edge_index] += 1
    for e in me.edges:
        if use[e.index] == 1:
            keep.update(e.vertices)
    vg = ob.vertex_groups.new(name="Collapse")
    vg.add([v.index for v in me.vertices if v.index not in keep], 1.0, "REPLACE")
    for _ in range(4):
        have = W.triangles(ob)
        if have <= tris * 1.02:
            break
        m = ob.modifiers.new("Reduce", "DECIMATE")
        m.ratio = tris / have
        m.use_collapse_triangulate = True
        m.vertex_group = "Collapse"
        m.vertex_group_factor = 1000.0
        W._apply(ob, m)
        print(f"[BOMBER] reduce {have} -> {W.triangles(ob)} ({len(keep)} seam vertices kept)")
    ob.vertex_groups.clear()


def turn_in_rims(lo, depth=0.0035, width=0.012):
    """Every open edge gets a turned-in rim, so the jacket has thickness where one can look at its edge.

    The rim mirrors the strip of texture next to its edge (UVs of the one face the edge belongs to).
    """
    bm = bmesh.new()
    bm.from_mesh(lo.data)
    uv = bm.loops.layers.uv[0]
    bm.normal_update()
    edges = [e for e in bm.edges if e.is_boundary]
    verts = {v for e in edges for v in e.verts}
    owner = {frozenset(e.verts): e.link_faces[0] for e in edges}
    new = {}
    for v in verts:
        inner = [e.other_vert(v) for e in v.link_edges if not e.is_boundary]
        into = sum(((w.co - v.co).normalized() for w in inner), Vector())
        into = into.normalized() if into.length > 1e-6 else Vector()
        new[v] = bm.verts.new(v.co - v.normal * depth + into * width)
    for key, face in owner.items():
        loop = next(l for l in face.loops if frozenset((l.vert, l.link_loop_next.vert)) == key)
        p, q = loop.vert, loop.link_loop_next.vert
        u, w = loop[uv].uv.copy(), loop.link_loop_next[uv].uv.copy()
        c = sum((l[uv].uv for l in face.loops), Vector((0, 0))) / len(face.loops)
        f = bm.faces.new((q, p, new[p], new[q]))
        f.smooth = True
        for l, k in zip(f.loops, (w, u, u.lerp(c, 0.5), w.lerp(c, 0.5))):
            l[uv].uv = k
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.to_mesh(lo.data)
    bm.free()
    lo.data.validate()
    lo.data.update()


ARM = ("UpperArm", "LowerArm", "Hand")


def bind(mh, ob):
    """Nearest base-mesh triangle per vertex: sleeves only to the arm, torso only to the trunk."""
    share = np.zeros(len(mh.verts_mh))
    for b, hb in MH.MH_TO_HUMANOID.items():
        if any(a in hb for a in ARM):
            for vi, w in mh.mh_weights.get(b, []):
                share[int(vi)] += w
    body = set(int(i) for i in mh.body_vert_indices)
    tris = []
    for vs, _ in mh.body_faces:
        vs = [int(v) for v in vs]
        if all(v in body for v in vs):
            for k in range(1, len(vs) - 1):
                tris.append((vs[0], vs[k], vs[k + 1]))
    tris = np.array(tris)
    a = share[tris].mean(1)
    P = mh.verts_bl
    head = P[tris][:, :, 2].mean(1) > 1.60
    trees = {}
    for name, sel in (("arm", (a > 0.35) & ~head), ("trunk", (a < 0.65) & ~head), ("both", ~head)):
        idx = np.nonzero(sel)[0]
        trees[name] = (BVHTree.FromPolygons([Vector(p) for p in P], [tuple(int(i) for i in tris[k]) for k in idx]), idx)
    out = []
    for v in ob.data.vertices:
        ax = abs(v.co.x)
        kind = "arm" if ax > 0.265 else ("trunk" if ax < 0.185 else "both")
        t, idx = trees[kind]
        loc, _, f, _ = t.find_nearest(v.co)
        i0, i1, i2 = (int(i) for i in tris[idx[f]])
        A, B, C = P[i0], P[i1], P[i2]
        n = np.cross(B - A, C - A)
        nn = float(n @ n)
        p = np.array(loc)
        w0 = float(np.cross(C - B, p - B) @ n) / nn
        w1 = float(np.cross(A - C, p - C) @ n) / nn
        out.append((i0, i1, i2, w0, w1, 1 - w0 - w1, np.array(v.co) - (w0 * A + w1 * B + (1 - w0 - w1) * C)))
    return out


def export(mh, ob, maps, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    me = ob.data
    uv = me.uv_layers[0].data
    # Blender -> MakeHuman axes is linear: recover it from the loader instead of repeating it here
    o = mh.mh_point_to_bl(np.zeros((1, 3)))[0]
    M = np.stack([mh.mh_point_to_bl(np.eye(3)[k:k + 1])[0] - o for k in range(3)], 1)
    inv = np.linalg.inv(M)
    pts = (np.array([v.co[:] for v in me.vertices]) - o) @ inv.T
    with open(os.path.join(out_dir, "UW_Bomber.obj"), "w", encoding="utf-8") as f:
        f.write("# UW_Bomber - generated by Tools/underworld_pipeline/characters/build_bomber.py\n")
        for p in pts:
            f.write(f"v {p[0]:.5f} {p[1]:.5f} {p[2]:.5f}\n")
        keys, lines = {}, []
        for p in me.polygons:
            c = []
            for li in p.loop_indices:
                k = (round(uv[li].uv.x, 5), round(uv[li].uv.y, 5))
                c.append(f"{me.loops[li].vertex_index + 1}/{keys.setdefault(k, len(keys)) + 1}")
            lines.append("f " + " ".join(c) + "\n")
        for k in keys:
            f.write(f"vt {k[0]:.5f} {k[1]:.5f}\n")
        f.writelines(lines)
    V = mh.verts_mh
    ref = {"x": (5399, 11998, 0), "y": (791, 881, 1), "z": (962, 5320, 2)}
    with open(os.path.join(out_dir, "UW_Bomber.mhclo"), "w", encoding="utf-8") as f:
        f.write("# UW_Bomber - own garment (T-LOOK-08), generated by build_bomber.py\n# author UNDERWORLD team; pattern base: "
                "fisherman sweater by MRT (toigo), CC0\n# license CC0\nname UW_Bomber\nobj_file UW_Bomber.obj\n")
        for k, (a, b, axis) in ref.items():
            f.write(f"{k}_scale {a} {b} {abs(V[a, axis] - V[b, axis]):.4f}\n")
        f.write("z_depth 60\nmaterial UW_Bomber.mhmat\nverts 0\n")
        for i0, i1, i2, w0, w1, w2, d in bind(mh, ob):
            q = inv @ d
            f.write(f"{i0} {i1} {i2} {w0:.5f} {w1:.5f} {w2:.5f} {q[0]:.5f} {q[1]:.5f} {q[2]:.5f}\n")
    with open(os.path.join(out_dir, "UW_Bomber.mhmat"), "w", encoding="utf-8") as f:
        f.write("name UW_Bomber\ndiffuseTexture UW_Bomber_D.jpg\nnormalmapTexture UW_Bomber_N.png\normTexture UW_Bomber_ORM.jpg\n")
    from PIL import Image
    for tag, a, ext in (("D", maps[0], "jpg"), ("N", maps[1], "png"), ("ORM", maps[2], "jpg")):
        im = Image.fromarray((np.clip(a[::-1], 0, 1) * 255 + 0.5).astype(np.uint8))
        im.save(os.path.join(out_dir, f"UW_Bomber_{tag}.{ext}"), **({"quality": 94, "subsampling": 0} if ext == "jpg" else {"optimize": True}))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--spec", default=os.path.join(ROOT, "Config", "Characters", "SK_Jason.json"))
    ap.add_argument("--out", default=os.path.join(ROOT, "Blender", "Source", "Characters", "Wardrobe", "UW_Bomber"))
    ap.add_argument("--tris", type=int, default=5600)
    ap.add_argument("--frames", type=int, default=70)
    ap.add_argument("--save-blend")
    a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    from underworld_pipeline.characters import clothing as CLOTH
    from underworld_pipeline.characters.build_character import fit_body
    bpy.ops.wm.read_factory_settings(use_empty=True)
    spec = json.load(open(a.spec, encoding="utf-8"))
    cache = os.path.join(ROOT, ".cache", "uwp_sources")
    root = bpy.data.objects.new("Root", None)
    bpy.context.scene.collection.objects.link(root)
    mh = fit_body(spec, cache, ROOT)
    body, _ = mh.build_body_mesh("Body")
    arm = mh.build_armature(root)
    watch = CLOTH.build_wristwatch(body, arm, "Watch")
    under = [c for c in spec["wardrobe"] if c["part"] in ("Jeans", "TShirt")]
    worn = [p[0] for p in W.dress(mh, body, under, "Fit", cache, ROOT).values()]
    for o in worn:
        trim_shirt(o)
    ob = build_pattern(mh, arm, body, watch, worn)
    layout_uv(ob)
    pattern, folded, lo = simulate(ob, [body] + [o for o in worn if "Jeans" not in o.name], a.frames)
    protected_reduce(lo, a.tris)
    maps = leather_maps(ob, pattern, folded, lo)
    turn_in_rims(lo)
    W.mark_hems(lo)
    print(f"[BOMBER] game mesh {W.triangles(lo)} tris, fine mesh {W.triangles(ob)} tris")
    export(mh, lo, maps, a.out)
    if a.save_blend:
        bpy.ops.wm.save_as_mainfile(filepath=a.save_blend)
    print(f"[BOMBER] saved {a.out}")


if __name__ == "__main__":
    main()
