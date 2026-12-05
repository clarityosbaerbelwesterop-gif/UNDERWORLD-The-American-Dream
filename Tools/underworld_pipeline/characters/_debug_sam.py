import bpy, sys, os
sys.path.insert(0, "/tmp/lanes/l4/Tools")
from underworld_pipeline import scene as S
from underworld_pipeline.characters import clothing as CLOTH

sc = bpy.context.scene
dg = bpy.context.evaluated_depsgraph_get()
with S.rest_pose(sc):
    dg = bpy.context.evaluated_depsgraph_get()
    res = S.check_layered_clipping(sc, dg)
for c in res:
    if c["clipped_vertices"]:
        print("POKE", c["inner"], "->", c["outer"], c["clipped_vertices"], "/", c["tested_vertices"])

meshes = {o.name: o for o in S.visible_meshes(sc)}
body = next(o for n, o in meshes.items() if n.endswith("_Body"))
jacket = next(o for n, o in meshes.items() if n.endswith("_Jacket"))
tshirt = next(o for n, o in meshes.items() if n.endswith("_TShirt"))

# which body verts poke through jacket?
from mathutils.bvhtree import BVHTree
border = CLOTH._border_face_indices(jacket)
bvh = BVHTree.FromObject(jacket, dg)
mw_i = body.matrix_world
mw_o_inv = jacket.matrix_world.inverted()
n = 0
for v in body.data.vertices:
    p = mw_o_inv @ (mw_i @ v.co)
    loc, nrm, fidx, dist = bvh.find_nearest(p)
    if loc is None or dist > 0.014 or fidx in border:
        continue
    poke = (p - loc).dot(nrm)
    if poke > 0.0025:
        n += 1
        if n <= 8:
            print("  vert", v.index, "co", tuple(round(x,4) for x in p), "poke", round(poke,4), "dist", round(dist,4), "fidx", fidx, "border", fidx in border)
print("total poking body->jacket:", n)

print("fix round...")
CLOTH._fix_release_gate_pokes(body, jacket)
CLOTH._fix_release_gate_pokes(tshirt, jacket)
with S.rest_pose(sc):
    dg2 = bpy.context.evaluated_depsgraph_get()
    res2 = S.check_layered_clipping(sc, dg2)
for c in res2:
    print("AFTER", c["inner"], "->", c["outer"], c["clipped_vertices"], "/", c["tested_vertices"])
