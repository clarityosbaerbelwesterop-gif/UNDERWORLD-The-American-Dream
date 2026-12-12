"""Blender regression test for UV overlap being scoped to the material that samples the UVs.

Two geometrically coincident triangles in different materials do not conflict: each samples a
separate texture. The same triangles in one material do conflict and must remain detectable.
"""
import os
import sys

REPO = os.environ.get("UWP_REPO")
if not REPO:
    raise RuntimeError("UWP_REPO must point at the repository root")
sys.path.insert(0, os.path.join(REPO, "Tools"))

import bpy
from underworld_pipeline.scene import uv_overlap_ratio


def overlapping_pair(name, material_indices):
    # Separate vertices preserve two independent faces while deliberately giving them identical UVs.
    coords = ((0, 0, 0), (1, 0, 0), (0, 1, 0)) * 2
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata(coords, [], ((0, 1, 2), (3, 4, 5)))
    mesh.materials.append(bpy.data.materials.new(name + "MaterialA"))
    mesh.materials.append(bpy.data.materials.new(name + "MaterialB"))
    for polygon, material_index in zip(mesh.polygons, material_indices):
        polygon.material_index = material_index
    uv = mesh.uv_layers.new(name="UVMap")
    tri_uvs = ((0.1, 0.1), (0.9, 0.1), (0.1, 0.9))
    for polygon in mesh.polygons:
        for loop_index, vertex_index in zip(polygon.loop_indices, polygon.vertices):
            uv.data[loop_index].uv = tri_uvs[vertex_index % 3]
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def check(condition, message):
    print(("[TEST][PASS] " if condition else "[TEST][FAIL] ") + message, flush=True)
    return bool(condition)


fails = 0
same = overlapping_pair("UW_UVOverlapSameMaterial", (0, 0))
mixed = overlapping_pair("UW_UVOverlapDifferentMaterials", (0, 1))

same_ratio, same_coverage = uv_overlap_ratio(same, grid=64)
same_slot_ratio, _ = uv_overlap_ratio(same, grid=64, material_index=0)
check_same = check(same_ratio > 0.95 and same_slot_ratio > 0.95 and same_coverage > 0.01,
                   f"same-material coincident triangles remain an overlap ({same_ratio:.3f}; slot {same_slot_ratio:.3f})")
fails += not check_same

# This negative-control mode collapses both faces onto one material slot, reproducing the bug.
# The normal assertion below must then fail, and run_tests.sh verifies that non-zero exit.
if os.environ.get("UWP_UV_OVERLAP_SABOTAGE") == "1":
    mixed.data.polygons[1].material_index = 0

mixed_ratio, mixed_coverage = uv_overlap_ratio(mixed, grid=64)
slot0_ratio, slot0_coverage = uv_overlap_ratio(mixed, grid=64, material_index=0)
slot1_ratio, slot1_coverage = uv_overlap_ratio(mixed, grid=64, material_index=1)
check_mixed = check(mixed_ratio == 0.0 and mixed_coverage > 0.01 and
                    slot0_ratio == 0.0 and slot1_ratio == 0.0 and slot0_coverage > 0.01 and slot1_coverage > 0.01,
                    f"different-material coincident triangles do not conflict ({mixed_ratio:.3f}; slots {slot0_ratio:.3f}/{slot1_ratio:.3f})")
fails += not check_mixed

sys.exit(1 if fails else 0)
