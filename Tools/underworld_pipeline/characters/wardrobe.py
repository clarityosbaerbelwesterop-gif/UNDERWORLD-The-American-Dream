"""Real garments for every character (T-LOOK-08 / T-CHAR-02).

The spec lists what a person wears, from the skin outwards:

    "wardrobe": [
      {"part": "TShirt", "asset": "shirts01/clothes/toigo_basic_tucked_t-shirt", "color": [0.44, 0.44, 0.45]},
      {"part": "Boots",  "asset": "shoes03/clothes/mindfront_shoes_biker_boots_male", "tris": 4000, ...},
      {"part": "Jeans",  "asset": "pants02/clothes/mindfront_male_trousers_1", ...},
      {"part": "Jacket", "asset": "own:UW_Bomber", ...}
    ]

Assets are MakeHuman clothes (.mhclo, CC0 or CC-BY, see Docs/ASSET_LICENSES.md) from the packs in
.cache/uwp_sources/mh_packs, or our own pieces in the same format ("own:<name>" =
Blender/Source/Characters/Wardrobe/<name>/). A .mhclo binds every vertex to the MakeHuman base mesh,
so one garment fits every body we morph and inherits its skin weights exactly.

The list order is the layer order. Later pieces lie on top: what they hide is removed (skin first,
then the inner garments), what pokes through is tucked in. No garment is ever inflated to hide a fault.
"""
import glob
import heapq
import math
import os

import bpy  # first: with the bpy wheel, bmesh and mathutils only exist after it
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.interpolate import poly_3d_calc

from underworld_pipeline.characters import pbr_textures as PBR
from underworld_pipeline.characters import wardrobe_maps as MAPS
from underworld_pipeline.characters.wardrobe_maps import WardrobeError

OWN_ROOT = os.path.join("Blender", "Source", "Characters", "Wardrobe")
# header texts that rule an item out even when its pack is labelled CC0 / CC-BY
BAD_LICENCE = ("agpl", "noncommercial", "non-commercial", "by-nc", "by nc")
MAP_KEYS = {"diffusetexture": "diffuse", "normalmaptexture": "normal", "bumpmaptexture": "bump", "ormtexture": "orm"}


def asset_dir(cache_dir, repo_root, ref):
    if ref.startswith("own:"):
        return os.path.join(repo_root, OWN_ROOT, ref[4:])
    if ref.startswith("sys:"):
        return os.path.join(cache_dir, "makehuman_system_assets", ref[4:])
    return os.path.join(cache_dir, "mh_packs", ref)


def find_asset(cache_dir, repo_root, ref):
    """-> dict(mhclo, folder, diffuse, normal, bump, author, license). Fails closed."""
    d = asset_dir(cache_dir, repo_root, ref)
    clo = sorted(glob.glob(os.path.join(glob.escape(d), "*.mhclo")))
    if len(clo) != 1:
        raise WardrobeError(f"garment '{ref}': {len(clo)} .mhclo files in {d}; "
                            "run Tools/underworld_pipeline/fetch_sources.py --groups wardrobe")
    out = {"ref": ref, "mhclo": clo[0], "folder": d, "author": "", "license": ""}
    mat = ""
    with open(clo[0], encoding="utf-8", errors="ignore") as f:
        head = []
        for line in f:
            if line.startswith("verts "):
                break
            head.append(line)
    text = "".join(head)
    if any(b in text.lower() for b in BAD_LICENCE):
        raise WardrobeError(f"garment '{ref}' carries a licence we may not ship")
    for line in head:
        k = line.strip().lstrip("#").strip()
        low = k.lower()
        if low.startswith("author"):
            out["author"] = k.split(None, 1)[1].strip(" :") if " " in k else ""
        elif low.startswith("license"):
            out["license"] = k.split(None, 1)[1].strip(" :") if " " in k else ""
        elif low.startswith("material "):
            mat = k.split(None, 1)[1].strip()
    mats = [os.path.join(d, mat)] if mat and os.path.isfile(os.path.join(d, mat)) else sorted(glob.glob(os.path.join(glob.escape(d), "*.mhmat")))
    if mats:
        with open(mats[0], encoding="utf-8", errors="ignore") as f:
            for line in f:
                k = line.split(None, 1)
                if len(k) == 2 and k[0].lower() in MAP_KEYS:
                    p = os.path.join(d, os.path.basename(k[1].strip()))
                    if os.path.isfile(p):
                        out[MAP_KEYS[k[0].lower()]] = p
    # toigo's packs ship tangent normal maps in the bump slot ("...-NORM.png", "...-norm.png")
    if "normal" not in out and "norm" in os.path.basename(out.get("bump", "")).lower():
        out["normal"] = out["bump"]
    return out


def _apply(ob, mod):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=mod.name)


def triangles(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def clean_mesh(ob):
    """What a quadric collapse leaves behind: loose edges, three faces on one edge, two fans on one vertex.

    Only connections are cut; no face moves, UVs and weights stay. -> number of repaired places
    """
    import bmesh
    if ob.data.shape_keys:
        return 0
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n = 0
    fat = [e for e in bm.edges if len(e.link_faces) > 2]
    if fat:
        n += len(fat)
        bmesh.ops.split_edges(bm, edges=fat)
    wire = [e for e in bm.edges if not e.link_faces]
    if wire:
        n += len(wire)
        bmesh.ops.delete(bm, geom=wire, context="EDGES")
    for v in [v for v in bm.verts if v.link_faces and not v.is_manifold]:
        rims = [e for e in v.link_edges if len(e.link_faces) == 1]
        fans = _fans(v)
        if fans > 1:
            n += 1
            bmesh.utils.vert_separate(v, rims or list(v.link_edges))
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        n += len(loose)
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    if n:
        bm.to_mesh(ob.data)
        ob.data.update()
    bm.free()
    return n


def _fans(v):
    """How many separate fans of faces meet in this vertex."""
    left, fans = set(v.link_faces), 0
    while left:
        fans += 1
        todo = [left.pop()]
        while todo:
            f = todo.pop()
            for e in f.edges:
                if v in e.verts:
                    for g in e.link_faces:
                        if g in left:
                            left.discard(g)
                            todo.append(g)
    return fans


def reduce_to(ob, target_tris):
    """Quadric collapse to a triangle target (UVs and weights are interpolated); never adds triangles."""
    have = triangles(ob)
    if not target_tris or have <= target_tris:
        return have
    if ob.data.shape_keys:
        raise WardrobeError(f"{ob.name}: cannot reduce a mesh with shape keys")
    m = ob.modifiers.new("Reduce", "DECIMATE")
    m.ratio = target_tris / have
    m.use_collapse_triangulate = True
    _apply(ob, m)
    return triangles(ob)


class Drawn:
    """A mesh as it was before a reduction, to look up which place of the texture belongs to a point on it."""

    def __init__(self, ob):
        me = ob.data
        uv = me.uv_layers.active.data
        self.co = [v.co.copy() for v in me.vertices]
        self.faces = [tuple(p.vertices) for p in me.polygons]
        self.uvs = [[uv[l].uv.copy() for l in p.loop_indices] for p in me.polygons]
        self.normals = [p.normal.copy() for p in me.polygons]
        self.tree = BVHTree.FromPolygons(self.co, self.faces)
        up = list(range(len(self.faces)))

        def top(i):
            while up[i] != i:
                up[i] = up[up[i]]
                i = up[i]
            return i

        seen = {}
        for f, vs in enumerate(self.faces):
            for k, a in enumerate(vs):
                m = (k + 1) % len(vs)
                ends = sorted(((a, self.uvs[f][k]), (vs[m], self.uvs[f][m])), key=lambda e: e[0])
                key = tuple((v, round(q.x, 5), round(q.y, 5)) for v, q in ends)
                if key in seen:
                    up[top(f)] = top(seen[key])
                seen[key] = f
        self.island = [top(f) for f in range(len(self.faces))]
        self.sheets = {}
        of = {v: i for i, part in enumerate(loose_parts(me, 1)) for v in part}
        self.part = [of[vs[0]] for vs in self.faces]

    def sheet(self, island):
        if island not in self.sheets:
            ids = [f for f, i in enumerate(self.island) if i == island]
            self.sheets[island] = (ids, BVHTree.FromPolygons(self.co, [self.faces[f] for f in ids]))
        return self.sheets[island]

    def uv_at(self, f, p):
        w = poly_3d_calc([self.co[i] for i in self.faces[f]], p)
        return sum((q * k for q, k in zip(self.uvs[f], w)), Vector((0.0, 0.0)))

    def corner(self, sheet, p, centre):
        """Texture place of the point `p`. At a seam it has two, one per side: the one next to `centre` counts."""
        ids, tree = sheet
        d = tree.find_nearest(p)[3]
        return min((self.uv_at(ids[k], q) for q, _, k, _ in tree.find_nearest_range(p, d + 2e-4)),
                   key=lambda u: (u - centre).length)

    def metres_per_uv(self, f):
        a, b = self.faces[f][0], self.faces[f][1]
        return (self.co[a] - self.co[b]).length / max((self.uvs[f][0] - self.uvs[f][1]).length, 1e-7)


SPAN = 2.0          # a triangle of the texture may be this much larger than the one on the body


def mend_uvs(ob, was, strict=True):
    """Triangles that a reduction pulled across a seam show a wrong piece of the texture: white shards on a
    leather jacket, blouse on a lapel. They get the place back that lies under them on the old mesh. -> count

    `strict` looks at every corner (cloth); a face with its eyelids and lips is only touched where a whole
    triangle shows something else.
    """
    me = ob.data
    uv = me.uv_layers.active.data
    # a blouse lies a millimetre under the lapel: look only at the piece the triangle comes from
    of = {v: i for i, part in enumerate(loose_parts(me, 1)) for v in part}
    votes = {}
    for p in me.polygons:
        f = was.tree.find_nearest(p.center)[2]
        v = votes.setdefault(of[p.vertices[0]], {})
        v[was.part[f]] = v.get(was.part[f], 0.0) + p.area
    piece = {i: max(v, key=v.get) for i, v in votes.items()}
    n = 0
    for p in me.polygons:
        want = piece[of[p.vertices[0]]]
        near = [h for h in was.tree.find_nearest_range(p.center, 0.008)
                if was.part[h[2]] == want and was.normals[h[2]].dot(p.normal) > 0.3]
        if not near:
            continue
        loc, _, f, _ = min(near, key=lambda h: h[3])
        sheet = was.sheet(was.island[f])
        centre = was.uv_at(f, loc)
        longest = max((me.vertices[a].co - me.vertices[b].co).length for a, b in p.edge_keys)
        new = [was.corner(sheet, me.vertices[me.loops[l].vertex_index].co, centre) for l in p.loop_indices]
        if max((a - centre).length for a in new) * was.metres_per_uv(f) > 0.004 + SPAN * longest:
            continue                                     # no better place: it spans a seam of the piece itself
        diff = [a - uv[l].uv for a, l in zip(new, p.loop_indices)]
        if strict:
            fine = max(d.length for d in diff) * was.metres_per_uv(f) < 0.008 + 0.35 * longest
        else:
            fine = (sum(diff, Vector((0.0, 0.0))) / len(diff)).length * was.metres_per_uv(f) < 0.005 + 0.25 * longest
        if fine:
            continue
        for a, l in zip(new, p.loop_indices):
            uv[l].uv = a
        n += 1
    me.update()
    return n


def smooth_surface(ob, levels):
    if levels:
        m = ob.modifiers.new("Smooth", "SUBSURF")
        m.levels = m.render_levels = int(levels)
        m.boundary_smooth = "PRESERVE_CORNERS"
        _apply(ob, m)


def mark_hems(ob, deg=80.0):
    """Edges folded tighter than `deg` stay crisp: averaged normals smear light across hems and soles."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    c = math.cos(math.radians(deg))
    n = 0
    for e in bm.edges:
        fs = e.link_faces
        sharp = len(fs) == 2 and fs[0].normal.dot(fs[1].normal) < c
        e.smooth = not sharp
        n += sharp
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return n


def _bvh(ob):
    me = ob.data
    return BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons])


def opening_distance(ob):
    """Distance (m, along the cloth) of every vertex to the nearest edge of the garment.

    An edge is an open border or a hem that folds back on itself (closed shells with a lining).
    """
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    dist = [math.inf] * len(bm.verts)
    heap = []
    for e in bm.edges:
        fs = e.link_faces
        if len(fs) != 2 or fs[0].normal.dot(fs[1].normal) < -0.85:
            for v in e.verts:
                if dist[v.index] > 0.0:
                    dist[v.index] = 0.0
                    heap.append((0.0, v.index))
    bm.verts.ensure_lookup_table()
    heapq.heapify(heap)
    while heap:
        d, i = heapq.heappop(heap)
        if d > dist[i]:
            continue
        v = bm.verts[i]
        for e in v.link_edges:
            j = e.other_vert(v).index
            nd = d + e.calc_length()
            if nd < dist[j]:
                dist[j] = nd
                heapq.heappush(heap, (nd, j))
    bm.free()
    return dist


def _covering(trees, origin, direction, reach, start):
    """True if the look ends on cloth that is further from its own edge than one can peer in there.

    A tight cuff hides the skin right behind its edge, a wide hem does not: the allowance grows with the
    gap between skin and cloth, up to the garment's margin.
    """
    for tree, faces, dist, margin in trees:
        o, gone = origin, 0.0
        while gone < reach:
            loc, _, f, d = tree.ray_cast(o, direction, reach - gone)
            if loc is None:
                break
            gone += d
            if min(dist[i] for i in faces[f]) > min(margin, 0.010 + 2.5 * max(0.0, gone - start)):
                return True
            o = loc + direction * 1e-4
            gone += 1e-4
    return False


def hidden_vertices(inner, outers, reach=0.13, start=0.012, tilt_deg=32.0):
    """Vertices of `inner` that lie under closed cloth: outers = [(object, margin_m), ...].

    Straight out and tilted to four sides, every look must end on cloth that is at least margin_m away
    from a hem, cuff, collar or open front. So the skin next to every opening stays (the packs' own
    delete lists cut it away and left black holes), and nothing shows when the cloth slides in motion.
    """
    trees = []
    for ob, margin in outers:
        trees.append((_bvh(ob), [tuple(p.vertices) for p in ob.data.polygons], opening_distance(ob), margin))
    if not trees:
        return set()
    s, c = math.sin(math.radians(tilt_deg)), math.cos(math.radians(tilt_deg))
    looks = [Vector((0, 0, 1)), Vector((s, 0, c)), Vector((-s, 0, c)), Vector((0, s, c)), Vector((0, -s, c))]
    hidden = set()
    for v in inner.data.vertices:
        n = v.normal
        if n.length < 1e-6:
            continue
        q = n.to_track_quat("Z", "Y")
        o = v.co - n * start
        if all(_covering(trees, o, q @ d, reach, start) for d in looks):
            hidden.add(v.index)
    return hidden


def inside_shoes(body, shoe, below=0.012):
    """Skin of a foot in a closed shoe: everything lower than the shoe's opening."""
    dist = opening_distance(shoe)
    out = set()
    for side in (1, -1):
        rim = [v.co for v, d in zip(shoe.data.vertices, dist) if d == 0.0 and v.co.x * side > 0]
        rim = [c for c in rim if c.z > 0.06]
        if rim:
            top = min(c.z for c in rim) - below
            out |= {v.index for v in body.data.vertices if v.co.x * side > 0 and v.co.z < top}
    return out


def inside_trousers(body, legs, below=0.030, above=0.030):
    """Skin inside closed trousers, from under the waistband to above the leg openings.

    Looks from the skin outwards miss the crotch, where the legs bend away from the cloth: when he
    runs or crouches skin would shine through exactly there.
    """
    rim = [v.co.z for v, d in zip(legs.data.vertices, opening_distance(legs)) if d == 0.0]
    if not rim:
        return set()
    mid = (min(rim) + max(rim)) / 2
    top = min(z for z in rim if z > mid) - below
    foot = max(z for z in rim if z <= mid) + above
    leg = {g.index for g in body.vertex_groups
           if g.name == "Hips" or g.name.endswith(("UpperLeg", "LowerLeg"))}
    out = set()
    for v in body.data.vertices:
        if foot < v.co.z < top and sum(g.weight for g in v.groups if g.group in leg) > 0.5:
            out.add(v.index)
    return out


def cull_hidden(inner, outers, also=(), **kw):
    """Delete the faces of `inner` whose every corner is hidden; islands of a few faces go with them."""
    hid = hidden_vertices(inner, outers, **kw) | set(also)
    if not hid:
        return 0
    bm = bmesh.new()
    bm.from_mesh(inner.data)
    dead = {f for f in bm.faces if all(v.index in hid for v in f.verts)}
    # a scrap of up to 12 faces surrounded by removed ones is a miss of the looks, not a visible part
    seen = set()
    for f0 in bm.faces:
        if f0 in dead or f0 in seen:
            continue
        part, stack, touches_dead = [], [f0], False
        seen.add(f0)
        while stack:
            f = stack.pop()
            part.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in dead:
                        touches_dead = True
                    elif g not in seen:
                        seen.add(g)
                        stack.append(g)
        if touches_dead and len(part) <= 40:
            dead.update(part)
    n = len(dead)
    bmesh.ops.delete(bm, geom=list(dead), context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(inner.data)
    bm.free()
    inner.data.update()
    return n


def tuck_under(inner, outer, margin=0.0025, probe=0.03, border_hops=1, rounds=3):
    """Move vertices of `inner` that lie outside `outer` back underneath it (all shape keys follow)."""
    from underworld_pipeline.characters.clothing import _border_face_indices
    border = _border_face_indices(outer, hops=border_hops)
    tree = _bvh(outer)
    moved = set()
    me = inner.data
    for _ in range(rounds):
        n_round = 0
        for v in me.vertices:
            hit = tree.find_nearest(v.co, probe)
            if hit[0] is None or hit[2] in border:
                continue
            loc, nrm = hit[0], hit[1]
            out = (v.co - loc).dot(nrm)
            if out > -margin:
                step = nrm * (-margin - out)
                if out < 0 and step.length < 2e-4:
                    continue
                v.co += step
                if me.shape_keys:
                    for kb in me.shape_keys.key_blocks:
                        kb.data[v.index].co += step
                moved.add(v.index)
                n_round += 1
        if not n_round:
            break
    me.update()
    return len(moved)


class Face:
    """The side of a garment that faces the street: no linings, no turned-in hems, and where its rims run."""

    def __init__(self, garment, skin, only=None):
        me = garment.data
        self.faces = []
        for p in me.polygons:
            if only is not None and p.vertices[0] not in only:
                continue
            near = skin.find_nearest(p.center, 0.12)
            # a lining looks at the skin, a hem along it, the street side looks the same way as the skin below
            if near[0] is None or p.normal.dot(near[1]) > 0.3:
                self.faces.append(tuple(p.vertices))
        self.co = [v.co.copy() for v in me.vertices]
        self.tree = BVHTree.FromPolygons(self.co, self.faces)
        count = {}
        for f in self.faces:
            for k, a in enumerate(f):
                e = tuple(sorted((a, f[(k + 1) % len(f)])))
                count[e] = count.get(e, 0) + 1
        self.rim = {e for e, n in count.items() if n == 1}

    def above(self, p, reach):
        """How far p stands out of the cloth, as (height, outward normal); None out of reach or past a rim.

        Next to a rim the skin may only rise slowly: cloth lies on skin, skin does not start on top of cloth.
        """
        loc, nrm, f, _ = self.tree.find_nearest(p, reach)
        if loc is None:
            return None
        vs = self.faces[f]
        for k, a in enumerate(vs):
            b = vs[(k + 1) % len(vs)]
            if tuple(sorted((a, b))) in self.rim:
                ab = self.co[b] - self.co[a]
                t = max(0.0, min(1.0, (loc - self.co[a]).dot(ab) / max(ab.length_squared, 1e-12)))
                if (self.co[a] + ab * t - loc).length < 4e-4:
                    out = p - loc
                    h = out.dot(nrm)
                    past = (out - nrm * h).length
                    return None if past > 0.014 else (h - 0.45 * past + 0.0015, nrm)
        return (p - loc).dot(nrm), nrm


def seat_skin(body, garments, skin_ref, depth=0.004, reach=0.030, highest=0.018, rounds=16, ease=0.040, only=None):
    """Skin that stands on top of a collar, cuff or hem goes underneath it, whole triangles and not only corners.

    tuck_under leaves the rows next to a rim alone and looks at corners only; after the reduction for NPCs the
    skin's large triangles then cut through the collar in saw teeth (Civ_Kit, Civ_Hoodie_M). Returns how many
    corners moved and how many sample points still stand out.
    """
    me = body.data
    faces = [g if isinstance(g, Face) else Face(g, skin_ref) for g in garments]
    keys = me.shape_keys.key_blocks if me.shape_keys else []
    start = [v.co.copy() for v in me.vertices]
    # a chin hangs over the knot of a tie but does not lie on it: skin and cloth have to face the same way
    looks = [p.normal.copy() for p in me.polygons]
    moved, left = set(), 0
    for _ in range(rounds):
        push = {}
        left = 0
        for p in me.polygons:
            vs = list(p.vertices)
            if only is not None and vs[0] not in only:
                continue
            cs = [me.vertices[i].co for i in vs]
            n = len(vs)
            samples = [(cs[k], (k,)) for k in range(n)]
            samples += [((cs[k] + cs[(k + 1) % n]) / 2, (k, (k + 1) % n)) for k in range(n)]
            samples.append((sum(cs, Vector()) / n, tuple(range(n))))
            for co, who in samples:
                for cloth in faces:
                    hit = cloth.above(co, reach)
                    if hit is None or hit[0] <= -depth * 0.5 or hit[0] > highest or looks[p.index].dot(hit[1]) < 0.35:
                        continue
                    left += hit[0] > 0.0
                    step = hit[1] * -(hit[0] + depth)
                    for k in who:
                        old = push.get(vs[k])
                        if old is None or step.length > old.length:
                            push[vs[k]] = step
        if not push:
            break
        for i, step in push.items():
            step = step * min(1.0, 0.010 / max(step.length, 1e-9))
            whole = me.vertices[i].co + step - start[i]
            if whole.length > highest + depth:
                step = step + whole * ((highest + depth) / whole.length - 1.0)
            me.vertices[i].co += step
            for kb in keys:
                kb.data[i].co += step
            moved.add(i)
    if ease > 0.0:
        _ease_around(me, keys, start, moved, ease)
    me.update()
    return len(moved), left


def _ease_around(me, keys, start, moved, reach, rounds=60):
    """The skin next to a pushed place gives way too, less and less over `reach` metres.

    Without it the bare neck folds sharply over the edge of a tight shirt collar (Cop_LA, Civ_Office_M, Sam).
    """
    near = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        d = (start[a] - start[b]).length
        near[a].append((b, d))
        near[b].append((a, d))
    dist = {i: 0.0 for i in moved}
    heap = [(0.0, i) for i in moved]
    heapq.heapify(heap)
    while heap:
        d, i = heapq.heappop(heap)
        if d > dist[i]:
            continue
        for j, l in near[i]:
            if d + l < min(reach, dist.get(j, reach)):
                dist[j] = d + l
                heapq.heappush(heap, (d + l, j))
    shift = {i: me.vertices[i].co - start[i] for i in moved}
    ring = [i for i in dist if i not in shift]
    now = {i: Vector() for i in ring}
    for _ in range(rounds):
        new = {}
        for i in ring:
            total, weight = Vector(), 0.0
            for j, l in near[i]:
                w = 1.0 / max(l, 1e-4)
                weight += w
                s = shift.get(j) or now.get(j)
                if s is not None:
                    total += s * w
            new[i] = total / max(weight, 1e-9)
        now = new
    for i, s in now.items():
        me.vertices[i].co += s
        for kb in keys:
            kb.data[i].co += s


def triangulate(ob):
    """An uneven quad has two shapes; the game draws one of them, so everything after this has to see the same.

    Where a cut would run along an edge that is there already (or along the cut of another quad), it goes across."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    big = [f for f in bm.faces if len(f.verts) > 3]
    if big:
        trial = bm.copy()
        bmesh.ops.triangulate(trial, faces=[f for f in trial.faces if len(f.verts) > 3])
        shared = [(e.verts[0].index, e.verts[1].index) for e in trial.edges if len(e.link_faces) > 2]
        trial.free()
        bm.verts.ensure_lookup_table()
        for a, b in shared:
            for f in [f for f in bm.verts[a].link_faces if len(f.verts) == 4]:
                ring = list(f.verts)
                k = ring.index(bm.verts[a])
                if ring[(k + 2) % 4] is bm.verts[b] and bm.edges.get((ring[(k + 1) % 4], ring[(k + 3) % 4])) is None:
                    bmesh.utils.face_split(f, ring[(k + 1) % 4], ring[(k + 3) % 4])
        big = [f for f in bm.faces if len(f.verts) > 3]
        bmesh.ops.triangulate(bm, faces=big)
        bm.to_mesh(ob.data)
        ob.data.update()
    bm.free()
    return len(big)


def loose_parts(me, at_least=60):
    """Vertex sets of the pieces of a mesh that hang together (a blouse, its tie and the blazer are three)."""
    up = list(range(len(me.vertices)))

    def top(i):
        while up[i] != i:
            up[i] = up[up[i]]
            i = up[i]
        return i

    for e in me.edges:
        a, b = top(e.vertices[0]), top(e.vertices[1])
        if a != b:
            up[a] = b
    parts = {}
    for i in range(len(up)):
        parts.setdefault(top(i), set()).add(i)
    return [p for p in parts.values() if len(p) >= at_least]


def _parts_over(me, skin_ref, garment, reach):
    """[(part, [street sides of the parts worn over it])]: where two overlap, the one nearer to the skin is inside."""
    parts = loose_parts(me)
    if len(parts) < 2:
        return []
    sides = [Face(garment, skin_ref, part) for part in parts]
    far = {}
    for a, part in enumerate(parts):
        for b, side in enumerate(sides):
            if a != b and side.faces:
                d = [skin_ref.find_nearest(me.vertices[v].co)[3] for v in part
                     if side.tree.find_nearest(me.vertices[v].co, reach)[0] is not None]
                if len(d) >= 8:
                    far[a, b] = float(np.median(d))
    out = []
    for a, part in enumerate(parts):
        over = [sides[b] for b in range(len(parts)) if (a, b) in far and (b, a) in far and far[a, b] < far[b, a]]
        if over:
            out.append((part, over))
    return out


def seat_layers(garments, skin_ref, depth=0.003, reach=0.022, highest=0.016):
    """Cloth that flashes through the cloth over it goes back inside: a shirt in the folds of a jacket, a blouse
    on a lapel. `garments` run from the skin outwards. -> moved corners"""
    n = 0
    for i in range(len(garments) - 1, -1, -1):
        for part, over in _parts_over(garments[i].data, skin_ref, garments[i], 0.012):
            n += seat_skin(garments[i], over, skin_ref, 0.002, 0.012, 0.007, ease=0.0, only=part)[0]
        if i + 1 < len(garments):
            n += seat_skin(garments[i], garments[i + 1:], skin_ref, depth, reach, highest, ease=0.0)[0]
    return n


def unfold(ob, ref, at_most=0.15, rounds=4):
    """Triangles the reduction folded over (they look into the head: a dark, straight-edged spot on Sam's cheek).

    The longest edge is turned; if that does not help, the shortest one is closed. Returns (found, left).
    """
    bm = bmesh.new()
    bm.from_mesh(ob.data)

    def wrong():
        out = []
        for f in bm.faces:
            near = ref.find_nearest(f.calc_center_median(), 0.03)
            if near[0] is not None and f.calc_area() > 2e-6 and f.normal.dot(near[1]) < at_most:
                out.append(f)
        return out

    def far(e):
        """The corners opposite an edge; turning or closing it must not lay two surfaces on one edge."""
        return {v for g in e.link_faces for v in g.verts if v not in e.verts}

    found = None
    for k in range(rounds):
        bm.normal_update()
        bad = wrong()
        found = len(bad) if found is None else found
        if not bad:
            break
        for f in bad:
            if not f.is_valid or len(f.verts) != 3:
                continue
            e = max(f.edges, key=lambda e: e.calc_length())
            if k % 2 == 0 and len(e.link_faces) == 2 and all(len(g.verts) == 3 for g in e.link_faces):
                ends = far(e)
                if len(ends) == 2 and bm.edges.get(tuple(ends)) is None:
                    bmesh.ops.rotate_edges(bm, edges=[e], use_ccw=False)
            else:
                e = min(f.edges, key=lambda e: e.calc_length())
                a, b = e.verts
                shared = {x.other_vert(a) for x in a.link_edges} & {x.other_vert(b) for x in b.link_edges}
                around = [{frozenset(w for w in g.verts if w is not v) for g in v.link_faces if g not in e.link_faces} for v in (a, b)]
                twice = around[0] & around[1]      # both ends carry a face over the same edge: closed, they would lie on each other
                if len(e.link_faces) == 2 and shared == far(e) and not twice and not (a.is_boundary or b.is_boundary):
                    bmesh.ops.collapse(bm, edges=[e], uvs=True)
    bm.normal_update()
    left = len(wrong())
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return found or 0, left


def sole_height(mh, asset):
    """How far the sole of a shoe reaches below the bare foot (metres)."""
    ob, _ = mh.load_mhclo(asset["mhclo"], "UW_SoleProbe", inherit_shapes=False)
    low = min(v.co.z for v in ob.data.vertices)
    foot = float(mh.verts_bl[mh.body_vert_indices, 2].min())
    me = ob.data
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    return max(0.0, foot - low)


def uv_polygons(ob):
    uv = ob.data.uv_layers.active.data
    return [[tuple(uv[li].uv) for li in p.loop_indices] for p in ob.data.polygons]


def texel_density(ob, size):
    uv = ob.data.uv_layers.active.data
    me = ob.data
    me.calc_loop_triangles()
    a_uv = a_3d = 0.0
    for t in me.loop_triangles:
        p = [uv[i].uv for i in t.loops]
        a_uv += abs((p[1] - p[0]).cross(p[2] - p[0])) * 0.5
        a_3d += t.area
    return size * math.sqrt(a_uv / max(a_3d, 1e-9))


def texture_sheets(ob, size=512, most=6):
    """Faces that lie on the same piece of the texture (left and right half, outside and lining) go on different sheets.
    -> [(face indices, mask of the texels they cover)]"""
    me = ob.data
    uv = me.uv_layers.active.data
    sheets = []
    for p in me.polygons:
        ids = list(p.loop_indices)
        xs, ys = [uv[i].uv.x * size for i in ids], [uv[i].uv.y * size for i in ids]
        x0, y0 = max(int(min(xs)), 0), max(int(min(ys)), 0)
        x1, y1 = min(int(max(xs)) + 1, size), min(int(max(ys)) + 1, size)
        inside = None
        if x1 > x0 and y1 > y0:
            gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
            inside = np.zeros(gx.shape, bool)
            for k in range(1, len(ids) - 1):
                (ax, bx, cx), (ay, by, cy) = (xs[0], xs[k], xs[k + 1]), (ys[0], ys[k], ys[k + 1])
                d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
                if abs(d) > 1e-9:
                    u = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / d
                    v = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / d
                    inside |= (u > 1e-6) & (v > 1e-6) & (u + v < 1 - 1e-6)
        for faces, mask in sheets:
            if inside is None or not (mask[y0:y1, x0:x1] & inside).any() or (len(sheets) >= most and mask is sheets[-1][1]):
                break
        else:
            faces, mask = [], np.zeros((size, size), bool)
            sheets.append((faces, mask))
        faces.append(p.index)
        if inside is not None:
            mask[y0:y1, x0:x1] |= inside
    return sheets


AO_FLOOR = 0.22     # cloth that a jacket covers in the rest pose comes to light when he moves: dark, never a black hole


def bake_ao(ob, size=512, samples=48, distance=0.10):
    """Ambient occlusion of one garment with everything else the person wears still in the scene.

    One texel often stands for several places. The brightest of them wins: baked in one go the last triangle won,
    and the lining painted its black over the outside (T-CHAR-03, 25 garments)."""
    me = ob.data
    layer = me.uv_layers.active
    was = np.empty(len(me.loops) * 2, np.float32)
    layer.data.foreach_get("uv", was)
    sheets = texture_sheets(ob, size)
    best, rim = np.full((size, size), -1.0, np.float32), np.zeros((size, size), np.float32)
    for faces, mask in sheets:
        away = was.reshape(-1, 2) + 8.0                    # everybody else's texels are out of the picture
        for f in faces:
            r = me.polygons[f].loop_indices
            away[r.start:r.stop] -= 8.0
        layer.data.foreach_set("uv", away.ravel())
        a = _bake_ao(ob, size, samples, distance)
        best = np.where(mask, np.maximum(best, a), best)
        rim = np.maximum(rim, a)
    layer.data.foreach_set("uv", was)
    return AO_FLOOR + (1.0 - AO_FLOOR) * np.clip(np.where(best >= 0.0, best, rim), 0.0, 1.0)


def _bake_ao(ob, size, samples, distance):
    sc = bpy.context.scene
    prev = sc.render.engine
    sc.render.engine = "CYCLES"
    from underworld_pipeline.cycles_device import configure
    configure(sc)
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    if sc.world is None:
        sc.world = bpy.data.worlds.new("UW_World")
    sc.world.light_settings.distance = distance
    img = bpy.data.images.new("UW_AO", size, size, alpha=False, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    saved = [s.material for s in ob.material_slots]
    mat = bpy.data.materials.new("UW_AOMat")
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = img
    mat.node_tree.nodes.active = node
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    b = sc.render.bake
    b.use_selected_to_active = False
    b.margin = 6
    bpy.ops.object.bake(type="AO")
    a = np.empty(size * size * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    a = a.reshape(size, size, 4)[..., 0]
    ob.data.materials.clear()
    for m in saved:
        ob.data.materials.append(m)
    bpy.data.materials.remove(mat)
    bpy.data.images.remove(img)
    sc.render.engine = prev
    return a


def upscale(a, size):
    k = size // a.shape[0]
    if k <= 1:
        return a
    return MAPS.box_blur(np.repeat(np.repeat(a, k, 0), k, 1)[..., None], k // 2)[..., 0]


def garment_material(ob, prefix, part, asset, cfg, ao=None):
    size = int(cfg.get("texture_size", 1024))
    c = dict(cfg, _px_per_m=texel_density(ob, size))
    maps = MAPS.garment_maps(asset, uv_polygons(ob), c)
    ao_full = None if ao is None else upscale(ao, size) ** float(cfg.get("ao_strength", 1.0))
    own_orm = asset.get("orm")
    if own_orm:
        orm = MAPS.load_rgba(own_orm, size)[..., :3]
        if ao_full is not None:
            orm[..., 0] *= ao_full
    else:
        orm = MAPS.orm(maps["D"], maps["mask"], float(cfg.get("roughness", 0.85)), float(cfg.get("roughness_spread", 0.10)),
                       cfg.get("metal", []), ao_full)
    albedo = maps["D"]
    if ao_full is not None and cfg.get("ao_in_albedo", 0.0):
        k = float(cfg["ao_in_albedo"])
        albedo = MAPS.to_srgb(MAPS.to_linear(albedo) * (1.0 - k + k * ao_full[..., None]))
    n_size = int(cfg.get("normal_size", size))
    nrm = maps["N"] if n_size == size else maps["N"].reshape(n_size, size // n_size, n_size, size // n_size, 3).mean((1, 3))
    p = f"T_{prefix}_{part}"
    return PBR.make_pbr_material(
        f"M_{prefix}_{part}",
        albedo_img=PBR.pack_np_image(p + "_D", albedo, file_format="JPEG", jpeg_quality=93),
        normal_img=PBR.pack_np_image(p + "_N", nrm, non_color=True),
        orm_img=PBR.pack_np_image(p + "_ORM", orm, non_color=True, file_format="JPEG", jpeg_quality=90),
        normal_strength=1.0,
    )


ARM_BONES = ("Shoulder", "Arm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little")


def _arm_share(ob):
    arm = {g.index for g in ob.vertex_groups if any(b in g.name for b in ARM_BONES) and "Shoulder" not in g.name}
    return [sum(g.weight for g in v.groups if g.group in arm) for v in ob.data.vertices]


def lengthen(ob, extra_m, from_frac=0.45):
    """Let the body of a shirt hang extra_m lower: the lower from_frac of it is stretched, sleeves stay."""
    arms = _arm_share(ob)
    zs = [v.co.z for v, a in zip(ob.data.vertices, arms) if a < 0.2]
    lo, hi = min(zs), max(zs)
    z0 = lo + (hi - lo) * from_frac
    for v, a in zip(ob.data.vertices, arms):
        if v.co.z < z0 and a < 0.2:
            t = (z0 - v.co.z) / (z0 - lo)
            v.co.z -= extra_m * t * t * (3.0 - 2.0 * t) ** 0.5
    ob.data.update()


def cut_above(ob, z_max):
    """Remove the part of a boot shaft that stands inside a trouser leg."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, z_max), plane_no=(0, 0, 1), clear_outer=True)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def drape_over(ob, inners, clearance=0.005, probe=0.05, rounds=12):
    """Push cloth off everything it lies on and even the push out over its neighbours, so no dents appear."""
    trees = [_bvh(o) for o in inners]
    me = ob.data
    adj = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        adj[a].append(b)
        adj[b].append(a)
    total = 0
    for _ in range(rounds):
        push = [Vector() for _ in me.vertices]
        hit = 0
        for v in me.vertices:
            for t in trees:
                loc, nrm, _, d = t.find_nearest(v.co, probe)
                if loc is None:
                    continue
                need = clearance - (v.co - loc).dot(nrm)
                if need > 1e-4 and need > push[v.index].length:
                    push[v.index] = nrm * need
                    hit += 1
        if not hit:
            break
        total += hit
        for i, v in enumerate(me.vertices):
            near = sum((push[j] for j in adj[i]), Vector()) / max(1, len(adj[i]))
            v.co += push[i] if push[i].length > near.length * 0.6 else near * 0.6
        me.update()
    return total


def smooth_weights(ob, rounds, max_inf=4):
    """Even out skin weights along the cloth: neighbours bound to different parts of the body would tear."""
    me = ob.data
    n, g = len(me.vertices), len(ob.vertex_groups)
    w = np.zeros((n, g))
    for v in me.vertices:
        for e in v.groups:
            w[v.index, e.group] = e.weight
    ed = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", ed)
    i, j = np.concatenate([ed[0::2], ed[1::2]]), np.concatenate([ed[1::2], ed[0::2]])
    cnt = np.maximum(np.bincount(i, minlength=n), 1)[:, None]
    for _ in range(rounds):
        acc = np.zeros_like(w)
        np.add.at(acc, i, w[j])
        w += (acc / cnt - w) * 0.5
    top = np.argsort(-w, axis=1)[:, :max_inf]
    for vi in range(n):
        s = w[vi, top[vi]].sum()
        for k in range(g):
            if w[vi, k] > 0 and k not in top[vi]:
                ob.vertex_groups[k].remove([vi])
        for k in top[vi]:
            if w[vi, k] / s > 1e-3:
                ob.vertex_groups[int(k)].add([vi], float(w[vi, k] / s), "REPLACE")
            else:
                ob.vertex_groups[int(k)].remove([vi])


def dress(mh, body_ob, cfgs, name, cache_dir, repo_root):
    """Load and fit every piece. -> ordered dict part -> (object, asset, cfg)."""
    out = {}
    for c in cfgs:
        part = c["part"]
        if part in out:
            raise WardrobeError(f"{name}: two garments called {part}")
        asset = find_asset(cache_dir, repo_root, c["asset"])
        ob, _ = mh.load_mhclo(asset["mhclo"], f"{name}_{part}", inherit_shapes=False)
        if c.get("inflate_m"):
            for v in ob.data.vertices:
                v.co += v.normal * float(c["inflate_m"])
            ob.data.update()
        smooth_surface(ob, c.get("subdivide", 0))
        if c.get("cut_above_m"):
            sole = min(v.co.z for v in ob.data.vertices)
            cut_above(ob, sole + float(c["cut_above_m"]))
        if c.get("lengthen_m"):
            lengthen(ob, float(c["lengthen_m"]))
        if c.get("drape"):
            drape_over(ob, [body_ob] + [p[0] for p in out.values()], clearance=float(c["drape"]))
        if c.get("smooth_weights"):
            smooth_weights(ob, int(c["smooth_weights"]))
        if c.get("mirrored_uv", part in ("Boots", "Shoes", "Suit")):
            ob["uw_allow_uv_overlap"] = True      # left and right share one texture
        out[part] = (ob, asset, c)
        print(f"[WARDROBE] {part}: {c['asset']} ({asset['license'] or '?'}, {asset['author'] or '?'}) {triangles(ob)} tris")
    return out


def layer(body_ob, pieces):
    """Skin and inner garments: tuck what pokes out, drop what nobody can see, then hit the triangle targets."""
    vals = list(pieces.values())
    obs = [p[0] for p in vals]
    removed = {}
    for i, inner in enumerate([body_ob] + obs):
        outers = [(o, float(c.get("margin_m", 0.03))) for o, _, c in vals[i:]]
        if outers:
            # cloth may bulge through the piece above it (boot shaft in a trouser leg): start deeper inside
            feet = set()
            if inner is body_ob:
                for key, (o, _, c) in pieces.items():
                    if key in ("Boots", "Shoes") and not c.get("open_shoe"):
                        feet |= inside_shoes(body_ob, o)
                    if key in ("Jeans", "Pants", "Trousers", "Suit") and not c.get("torn"):
                        feet |= inside_trousers(body_ob, o)
            removed[inner.name] = cull_hidden(inner, outers, feet, start=0.012 if inner is body_ob else 0.032)
    print(f"[WARDROBE] hidden faces removed: {removed}")
    was = {ob.name: Drawn(ob) for ob in [body_ob] + obs}
    for ob, _, cfg in vals:
        before = triangles(ob)
        after = reduce_to(ob, int(cfg.get("tris", 0)))
        if after != before:
            print(f"[WARDROBE] {ob.name}: {before} -> {after} tris")
        fixed = clean_mesh(ob)
        if fixed:
            print(f"[WARDROBE] {ob.name}: {fixed} broken connections repaired")
    for ob in obs:
        mark_hems(ob)
    for i, (outer, _, cfg) in enumerate(vals):
        for inner in [body_ob] + obs[:i]:
            n = tuck_under(inner, outer, margin=float(cfg.get("clearance_m", 0.0025)), rounds=int(cfg.get("tuck_rounds", 3)))
            if n:
                print(f"[WARDROBE] tucked {n} vertices of {inner.name} under {outer.name}")
    return was
