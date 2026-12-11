"""Emit concise per-material UV diagnostics for a generated Blender source asset."""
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
    print("[TEST][FAIL] Gold Bar UV slot diagnostic: mesh or UV layer missing", flush=True)
    sys.exit(1)

mesh = obj.data
active = mesh.uv_layers.active
counts = Counter(poly.material_index for poly in mesh.polygons)
print(f"[TEST][FAIL] Gold Bar UV object: active={active.name}, faces={len(mesh.polygons)}, slots={len(mesh.materials)}", flush=True)
for i, mat in enumerate(mesh.materials):
    ratio, coverage = uv_overlap_ratio(obj, material_index=i)
    coords = [active.data[li].uv[:] for poly in mesh.polygons if poly.material_index == i for li in poly.loop_indices]
    if coords:
        u = [v[0] for v in coords]
        v = [v[1] for v in coords]
        bounds = (round(min(u), 4), round(min(v), 4), round(max(u), 4), round(max(v), 4))
    else:
        bounds = None
    keep = mat.get("uw_keep", 0) if mat else 0
    name = mat.name if mat else "<none>"
    print(f"[TEST][FAIL] Gold Bar UV slot {i} {name}: keep={keep} faces={counts.get(i, 0)} overlap={ratio:.4f} coverage={coverage:.4f} bounds={bounds}", flush=True)
PY