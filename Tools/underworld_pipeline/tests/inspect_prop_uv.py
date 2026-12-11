"""Regression checks and per-material diagnostics for the generated, hero-baked Gold Bar."""
import os
import sys
from collections import Counter

REPO = os.environ.get("UWP_REPO")
BLEND = os.environ.get("UWP_UV_DIAG_BLEND")
if not REPO or not BLEND:
    raise RuntimeError("UWP_REPO and UWP_UV_DIAG_BLEND must be set")
sys.path.insert(0, os.path.join(REPO, "Tools"))

import bpy
from underworld_pipeline.scene import uv_overlap_ratio

bpy.ops.wm.open_mainfile(filepath=BLEND)
obj = bpy.data.objects.get("SM_Prop_GoldBar_Mesh")
if obj is None or not obj.data.uv_layers:
    print("[TEST][FAIL] Gold Bar UV diagnostic: mesh or UV layer missing", flush=True)
    sys.exit(1)

mesh = obj.data
active = mesh.uv_layers.active
if active is None:
    print("[TEST][FAIL] Gold Bar UV diagnostic: no active UV layer", flush=True)
    sys.exit(1)

label_slot = next((i for i, mat in enumerate(mesh.materials) if mat and int(mat.get("uw_keep", 0))), None)
base_slot = next((i for i, mat in enumerate(mesh.materials) if mat and not int(mat.get("uw_keep", 0))), None)
if label_slot is None or base_slot is None:
    print(f"[TEST][FAIL] Gold Bar UV diagnostic: material slots missing (base={base_slot}, kept_label={label_slot})", flush=True)
    sys.exit(1)
label_mat = mesh.materials[label_slot]
base_mat = mesh.materials[base_slot]
label_polys = [poly for poly in mesh.polygons if poly.material_index == label_slot]
label_image = next((node.image for node in label_mat.node_tree.nodes
                    if node.type == "TEX_IMAGE" and node.image), None) if label_mat.node_tree else None
base_images = [(node.image.name, tuple(node.image.size[:2]))
               for node in base_mat.node_tree.nodes
               if node.type == "TEX_IMAGE" and node.image] if base_mat.node_tree else []

if os.environ.get("UWP_UV_DIAG_SABOTAGE") == "1":
    # Deliberately put the label's UVs back into the baked texture's material slot. The normal
    # test must catch this because the kept label rectangle then overlaps the baked islands.
    for poly in label_polys:
        poly.material_index = base_slot
    mesh.update()
    print("[TEST][INFO] sabotage: merged kept label faces into baked material slot", flush=True)

counts = Counter(poly.material_index for poly in mesh.polygons)
limit = 0.35
overall, overall_coverage = uv_overlap_ratio(obj)
print(f"[TEST][INFO] Gold Bar UV object: active={active.name}, active_material_index={obj.active_material_index}, hero_baked={obj.get('uw_hero_baked', 0)}, faces={len(mesh.polygons)}, slots={len(mesh.materials)}, total_overlap={overall:.4f}, coverage={overall_coverage:.4f}", flush=True)
fails = 0

def check(condition, message):
    global fails
    print(("[TEST][PASS] " if condition else "[TEST][FAIL] ") + message, flush=True)
    if not condition:
        fails += 1

check(int(obj.get("uw_hero_baked", 0)) == 1, "source is the hero-baked Gold Bar asset")
check(overall <= limit, f"Gold Bar overall UV overlap {overall:.4f} <= {limit:.2f}")

for i, mat in enumerate(mesh.materials):
    ratio, coverage = uv_overlap_ratio(obj, material_index=i)
    coords = [active.data[li].uv[:] for poly in mesh.polygons if poly.material_index == i for li in poly.loop_indices]
    if coords:
        u = [v[0] for v in coords]
        v = [v[1] for v in coords]
        bounds = (round(min(u), 4), round(min(v), 4), round(max(u), 4), round(max(v), 4))
    else:
        bounds = None
    name = mat.name if mat else "<none>"
    prefix = "[TEST][PASS]" if ratio <= limit else "[TEST][FAIL]"
    print(f"{prefix} Gold Bar UV slot {i} {name}: keep={mat.get('uw_keep', 0) if mat else 0} faces={counts.get(i, 0)} overlap={ratio:.4f} coverage={coverage:.4f} bounds={bounds}", flush=True)
    check(ratio <= limit, f"Gold Bar UV slot {i} {name} overlap {ratio:.4f} <= {limit:.2f}")

# The bake target is square even when a retained label atlas is not. Ensure the generated baked
# material still samples only square maps; this catches accidental use of the label's aspect in the
# bake-UV path.
expected_res = int(os.environ.get("UWP_UV_DIAG_EXPECT_SIZE", "0"))
base_square = bool(base_images) and all(w > 0 and h > 0 and w == h for _, (w, h) in base_images)
base_size_ok = base_square and (expected_res == 0 or all(w == expected_res for _, (w, h) in base_images))
size_desc = "square" if not expected_res else f"square {expected_res}x{expected_res}"
check(base_size_ok, f"Gold Bar baked material maps are {size_desc}: {base_images}")
label_size = tuple(label_image.size[:2]) if label_image else None
check(label_size == (512, 64), f"Gold Bar retained label atlas is 512x64: {label_size}")

# A physical 0.12 x 0.03 m stamp backing is a 4:1 rectangle. Its two baked top triangles must
# retain that aspect in the square atlas (UV packing may rotate the island by 90 degrees).
plate_top = []
for poly in mesh.polygons:
    if poly.material_index != base_slot:
        continue
    verts = [mesh.vertices[i].co for i in poly.vertices]
    if verts and all(abs(v.z - 0.0456) < 1e-6 for v in verts):
        if all(abs(v.x) <= 0.060001 and abs(v.y) <= 0.015001 for v in verts):
            plate_top.append(poly)
plate_loops = [li for poly in plate_top for li in poly.loop_indices]
if plate_loops:
    plate_uv = [active.data[li].uv[:] for li in plate_loops]
    du = max(p[0] for p in plate_uv) - min(p[0] for p in plate_uv)
    dv = max(p[1] for p in plate_uv) - min(p[1] for p in plate_uv)
    uv_aspect = du / dv if dv > 0 else 0.0
    aspect = max(uv_aspect, 1.0 / uv_aspect) if uv_aspect > 0 else 0.0
else:
    aspect = 0.0
check(len(plate_top) == 2 and 3.6 <= aspect <= 4.4,
      f"Gold Bar stamp top stays 4:1 in the square bake UVs (triangles={len(plate_top)}, aspect={aspect:.3f})")

# The kept text quad maps a 4:1 physical stamp to a 4:1 region in its 512x64 image. Verify the
# image-pixel aspect (UV span scaled by texture dimensions), not just its normalized UV bounds.
label_loops = [li for poly in label_polys for li in poly.loop_indices]
label_verts = [mesh.vertices[i].co for poly in label_polys for i in poly.vertices]
if label_loops and label_image and label_size and label_size[1] > 0:
    uv = [active.data[li].uv[:] for li in label_loops]
    du = max(p[0] for p in uv) - min(p[0] for p in uv)
    dv = max(p[1] for p in uv) - min(p[1] for p in uv)
    dx = max(v.x for v in label_verts) - min(v.x for v in label_verts)
    dy = max(v.y for v in label_verts) - min(v.y for v in label_verts)
    texel_aspect = (du * label_size[0]) / (dv * label_size[1]) if dv > 0 else 0.0
    physical_aspect = dx / dy if dy > 0 else 0.0
    aspect_error = abs(texel_aspect / physical_aspect - 1.0) if physical_aspect > 0 else 1.0
else:
    texel_aspect = physical_aspect = aspect_error = 0.0
check(len(label_polys) == 2 and aspect_error <= 0.05,
      f"Gold Bar label texel aspect matches physical quad (faces={len(label_polys)}, uv_pixels={texel_aspect:.3f}:1, geometry={physical_aspect:.3f}:1, error={aspect_error:.1%})")

sys.exit(1 if fails else 0)
