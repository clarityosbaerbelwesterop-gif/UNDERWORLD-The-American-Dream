"""T-CHAR-02: how cloth, skin and texture meet after the reduction (wardrobe.seat_skin & co), on small shapes.

  blender -b --factory-startup --python-exit-code 1 --python test_cloth_fit.py
UW_FIT_SABOTAGE=seat|chin|ease|quads|cut|uv|seam|fold|bake takes one repair away; the test must then fail.
"""
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
from underworld_pipeline.characters import wardrobe as W  # noqa: E402

SABOTAGE = os.getenv("UW_FIT_SABOTAGE", "")
fails = 0


def check(name, ok, detail=""):
    global fails
    fails += not ok
    print(f"[FIT][{'PASS' if ok else 'FAIL'}] {name}{' - ' + detail if detail else ''}")


def mesh(name, co, faces, uvs=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(c) for c in co], [], faces)
    layer = me.uv_layers.new(name="UVMap")
    if uvs:
        for p, u in zip(me.polygons, uvs):
            for l, q in zip(p.loop_indices, u):
                layer.data[l].uv = q
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def tube(name, radius, z0, z1, rows, sides=32):
    co = [(radius(z0 + (z1 - z0) * r / rows) * math.cos(2 * math.pi * s / sides),
           radius(z0 + (z1 - z0) * r / rows) * math.sin(2 * math.pi * s / sides), z0 + (z1 - z0) * r / rows)
          for r in range(rows + 1) for s in range(sides)]
    faces = [(r * sides + s, r * sides + (s + 1) % sides, (r + 1) * sides + (s + 1) % sides, (r + 1) * sides + s)
             for r in range(rows) for s in range(sides)]
    return mesh(name, co, faces)


def reach(v):
    return math.hypot(v.co.x, v.co.y)


# --- a neck in a collar that is 3 mm too tight
neck = tube("Neck", lambda z: 0.060, -0.10, 0.20, 60)
collar = tube("Collar", lambda z: 0.057, 0.04, 0.09, 6)
key = neck.shape_key_add(name="Basis")
smile = neck.shape_key_add(name="smile")
for d in smile.data:
    d.co.z += 0.001
skin = W._bvh(neck)
if SABOTAGE != "seat":
    W.seat_skin(neck, [collar], skin, ease=0.0 if SABOTAGE == "ease" else 0.040)
inside = [v for v in neck.data.vertices if 0.042 < v.co.z < 0.088]
check("skin under a tight collar lies inside it", max(reach(v) for v in inside) < 0.057,
      f"{max(reach(v) for v in inside) * 1000:.1f} mm in a collar of 57 mm")
rings = {}
for v in neck.data.vertices:
    rings.setdefault(round(v.index // 32), []).append(reach(v))
r = [sum(x) / len(x) for _, x in sorted(rings.items())]
step = max(abs(a - b) for a, b in zip(r[38:], r[39:]))
check("the bare neck above it narrows gently, without a fold", 0.0 < step < 0.0024, f"{step * 1000:.2f} mm from row to row")
check("skin far from the collar stays", abs(r[-1] - 0.060) < 1e-6 and abs(r[0] - 0.060) < 1e-6)
b, s = neck.data.shape_keys.key_blocks
check("the face shapes come along", max(((s.data[i].co - b.data[i].co) - Vector((0, 0, 0.001))).length
                                       for i in range(len(b.data))) < 1e-6)

# --- a chin hangs 12 mm over the knot of a tie
chin = mesh("Chin", [(x * 0.01, y * 0.01, 0.012) for y in range(6) for x in range(6)],
            [(y * 6 + x, (y + 1) * 6 + x, (y + 1) * 6 + x + 1, y * 6 + x + 1) for y in range(5) for x in range(5)])
knot = mesh("Knot", [(x * 0.02 - 0.02, y * 0.02 - 0.02, 0.0) for y in range(6) for x in range(6)],
            [(y * 6 + x, y * 6 + x + 1, (y + 1) * 6 + x + 1, (y + 1) * 6 + x) for y in range(5) for x in range(5)])
flat = mesh("Below", [(-1, -1, -0.01), (1, -1, -0.01), (1, 1, -0.01), (-1, 1, -0.01)], [(0, 1, 2, 3)])
if SABOTAGE == "chin":
    chin.data.flip_normals()
W.seat_skin(chin, [knot], W._bvh(flat))
low = min(v.co.z for v in chin.data.vertices)
check("a chin above a tie is not skin on top of cloth", low > 0.0119, f"{low * 1000:.1f} mm over the knot")

# --- uneven quads, a shirt between the folds of a jacket
shirt = mesh("Shirt", [(0, 0, 0), (0.04, 0, 0.006), (0.04, 0.04, 0), (0, 0.04, 0.006)], [(0, 1, 2, 3)])
if SABOTAGE != "quads":
    W.triangulate(shirt)
check("what is checked is what the game draws: triangles only", all(len(p.vertices) == 3 for p in shirt.data.polygons))
# two quads over the same two corners: cut the same way, four triangles would hang on one edge
tent = mesh("Tent", [(0, 0, 0), (0.05, 0.01, 0.01), (0.02, 0.02, 0), (0.01, 0.05, 0.01), (0.01, 0.011, 0.05), (0.012, 0.01, -0.05)],
            [(0, 1, 2, 3), (0, 5, 2, 4)])
if SABOTAGE == "cut":
    m = tent.modifiers.new("T", "TRIANGULATE")
    m.quad_method = "FIXED"
    W._apply(tent, m)
else:
    W.triangulate(tent)
bm = bmesh.new()
bm.from_mesh(tent.data)
most = max(len(e.link_faces) for e in bm.edges)
check("no two quads are cut along the same edge", most <= 2 and len(bm.faces) == 4, f"{most} faces on one edge")
bm.free()
jacket = mesh("Jacket", [(x * 0.01 - 0.02, y * 0.01 - 0.02, 0.002) for y in range(9) for x in range(9)],
              [(y * 9 + x, y * 9 + x + 1, (y + 1) * 9 + x + 1, (y + 1) * 9 + x) for y in range(8) for x in range(8)])
W.seat_layers([shirt, jacket], W._bvh(flat))
top = max(v.co.z for v in shirt.data.vertices)
check("a shirt does not flash through the jacket", top < 0.002, f"highest corner {top * 1000:.1f} mm, jacket 2.0 mm")

# --- texture: two pieces side by side, the seam in the middle, one triangle pulled across
n = 12
co = [(x * 0.01, y * 0.01, 0.0) for y in range(n + 1) for x in range(n + 1)]
faces, uvs = [], []
for y in range(n):
    for x in range(n):
        a = y * (n + 1) + x
        f = (a, a + 1, a + n + 2, a + n + 1)
        shift = 0.0 if x < n // 2 else 0.4
        faces.append(f)
        uvs.append([(co[i][0] * 2 + shift, co[i][1] * 2) for i in f])
cloth = mesh("Cloth", co, faces, uvs)
was = W.Drawn(cloth)
W.triangulate(cloth)
layer = cloth.data.uv_layers.active.data
torn = cloth.data.polygons[40]
right = [layer[l].uv.copy() for l in torn.loop_indices]
layer[torn.loop_indices[0]].uv = (0.9, 0.9)
fixed = 0 if SABOTAGE == "uv" else W.mend_uvs(cloth, was)
off = max((layer[l].uv - q).length for l, q in zip(torn.loop_indices, right))
check("a triangle torn across the texture gets its place back, no other one is touched", off < 1e-3 and fixed == 1,
      f"{fixed} repaired, off by {off:.4f}")

# --- a head: one piece, sewn to itself at the back
sides, rows = 24, 10
co = [(0.1 * math.cos(2 * math.pi * s / sides), 0.1 * math.sin(2 * math.pi * s / sides), 0.02 * r)
      for r in range(rows + 1) for s in range(sides)]
faces = [(r * sides + s, r * sides + (s + 1) % sides, (r + 1) * sides + (s + 1) % sides, (r + 1) * sides + s)
         for r in range(rows) for s in range(sides)]
uvs = [[(s / sides, r / rows), ((s + 1) / sides, r / rows), ((s + 1) / sides, (r + 1) / rows), (s / sides, (r + 1) / rows)]
       for r in range(rows) for s in range(sides)]
back = mesh("Back", co, faces, uvs)
was = W.Drawn(back)
W.triangulate(back)
if SABOTAGE == "seam":
    W.SPAN = 1e9
    W.Drawn.corner = lambda self, sheet, p, centre: self.uv_at(sheet[0][sheet[1].find_nearest(p)[2]], p)
n = [W.mend_uvs(back, was, strict=s) for s in (True, False)]
wide = max(max(q.x for q in t) - min(q.x for q in t) for t in
           ([back.data.uv_layers.active.data[l].uv for l in p.loop_indices] for p in back.data.polygons))
check("nothing is pulled across the seam of a piece that meets itself", n == [0, 0] and wide < 0.05,
      f"{n} changed, widest triangle {wide:.2f} of the texture")

# --- a triangle folded over by the reduction
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=4, radius=0.1)
ref_me = bpy.data.meshes.new("Head")
bm.to_mesh(ref_me)
head = bpy.data.objects.new("Head", ref_me)
bpy.context.scene.collection.objects.link(head)
bm.free()
ref = W._bvh(head)
v = head.data.vertices[200]
f = next(p for p in head.data.polygons if 200 in p.vertices)
others = [head.data.vertices[i].co for i in f.vertices if i != 200]
v.co = v.co + ((others[0] + others[1]) / 2 - v.co) * 1.6           # over the opposite edge
head.data.update()
bad = sum(p.normal.dot(ref.find_nearest(p.center)[1]) < 0.15 for p in head.data.polygons)
found, left = (bad, bad) if SABOTAGE == "fold" else W.unfold(head, ref)
check("a folded triangle is found and turned back", bad > 0 and found == bad and left == 0, f"{bad} folded, {found} found, {left} left")

# --- outside and lining on the same piece of the texture: the lining must not paint its shadow on the outside (T-CHAR-03)
flat = lambda z, x=0.0: [(x, 0, z), (x + 0.2, 0, z), (x + 0.2, 0.2, z), (x, 0.2, z)]
whole = [(0.1, 0.1), (0.9, 0.1), (0.9, 0.9), (0.1, 0.9)]
coat = mesh("Coat", flat(5.0) + flat(5.0, 2.0), [(0, 1, 2, 3), (4, 5, 6, 7)], [whole, whole])
mesh("Lid", flat(5.008, 2.0), [(0, 3, 2, 1)])                        # 8 mm over the lining, which is baked last
if SABOTAGE == "bake":
    W.texture_sheets = lambda ob, size: [(list(range(len(ob.data.polygons))), np.ones((size, size), bool))]
sheets = [len(s[0]) for s in W.texture_sheets(coat, 64)]
ao = W.bake_ao(coat, size=64, samples=16)
uv_back = [tuple(round(c, 3) for c in d.uv) for d in coat.data.uv_layers.active.data][:4]
check("two layers on one piece of texture: the open one keeps its light", float(ao[20:44, 20:44].min()) > 0.8,
      f"sheets {sheets}, middle {float(ao[20:44, 20:44].mean()):.2f}")
check("covered cloth is dark, never a black hole, and the texture is where it was", float(ao.min()) >= W.AO_FLOOR - 1e-4 and uv_back == whole)

print(f"[FIT] {'FAIL' if fails else 'PASS'} ({fails} failed)")
sys.exit(1 if fails else 0)
