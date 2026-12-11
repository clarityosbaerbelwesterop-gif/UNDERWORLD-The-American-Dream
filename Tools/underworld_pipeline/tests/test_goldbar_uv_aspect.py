"""Reproduce the Gold Bar square-atlas UV regression and exercise its sabotage control in Blender."""
import os
import sys
import traceback

REPO = os.environ.get("UWP_REPO")
CACHE = os.environ.get("UWP_CACHE")
SCRATCH = os.environ.get("UWP_TEST_DIR", "/tmp/uwp_test")
if not REPO or not CACHE:
    raise RuntimeError("UWP_REPO and UWP_CACHE must be set")
sys.path.insert(0, os.path.join(REPO, "Tools"))

import bpy
from underworld_pipeline.props import kit
from underworld_pipeline.props.recipes import gold_bar
from underworld_pipeline.scene import uv_overlap_ratio
from underworld_pipeline.weapons import baker


def check(condition, message):
    print(("[TEST][PASS] " if condition else "[TEST][FAIL] ") + message, flush=True)
    return bool(condition)


def main():
    # Build the actual recipe with its 512x64 generated atlas (from a 256x64 stamp) so the active
    # image aspect matches the reported failure. The save stays in the pipeline test scratch directory.
    repo_root = os.path.join(SCRATCH, "goldbar_uv_repo")
    prop = kit.Prop("SM_Prop_GoldBar", "Props", CACHE)
    gold_bar(prop)
    prop.finish(repo_root)
    obj = bpy.data.objects.get("SM_Prop_GoldBar_Mesh")
    if obj is None or not obj.data.uv_layers:
        raise RuntimeError("Gold Bar recipe did not produce its mesh / UVMap")

    label_slot = next((i for i, mat in enumerate(obj.data.materials) if mat and "Labels" in mat.name), None)
    if label_slot is None:
        raise RuntimeError("Gold Bar recipe did not produce the label-atlas material")
    label_mat = obj.data.materials[label_slot]
    label_image_node = next((node for node in label_mat.node_tree.nodes
                             if node.type == "TEX_IMAGE" and node.image), None)
    if label_image_node is None or tuple(label_image_node.image.size) != (512, 64):
        size = tuple(label_image_node.image.size) if label_image_node else None
        raise RuntimeError(f"Gold Bar fixture lacks the expected 512x64 label-atlas image (got {size})")
    print(f"[TEST] active label image is {tuple(label_image_node.image.size)}", flush=True)
    label_mat.node_tree.nodes.active = label_image_node
    obj.active_material_index = label_slot
    obj.data.uv_layers.active = obj.data.uv_layers.get("UVMap")

    def measure(correct_aspect):
        baker.unwrap([obj], 31.0, margin=0.004, correct_aspect=correct_aspect)
        return uv_overlap_ratio(obj, grid=256)[0]

    fails = 0
    old_overlap = measure(True)
    print(f"[TEST] Gold Bar overlap with legacy correct_aspect=True: {old_overlap:.4f}", flush=True)
    old_fails = check(old_overlap > 0.35,
                      f"negative control: legacy aspect correction reproduces over-limit overlap (observed {old_overlap:.4f}, limit 0.35)")
    fails += not old_fails

    # In sabotage mode this selects the legacy behavior as the candidate production path. The ordinary
    # PASS assertion below must then fail, and the shell harness requires the non-zero exit.
    sabotage = os.environ.get("UWP_UV_ASPECT_SABOTAGE") == "1"
    active_aspect = True if sabotage else False
    active_overlap = measure(active_aspect)
    print(f"[TEST] Gold Bar overlap with candidate correct_aspect={active_aspect}: {active_overlap:.4f}", flush=True)
    active_passes = check(active_overlap <= 0.35,
                          f"candidate Gold Bar UVs are within the 35% release-gate limit (observed {active_overlap:.4f})")
    fails += not active_passes
    return 1 if fails else 0


try:
    sys.exit(main())
except SystemExit:
    raise
except Exception as exc:
    print(f"[TEST][FAIL] Gold Bar UV fixture raised {type(exc).__name__}: {exc}", flush=True)
    traceback.print_exc()
    sys.exit(1)
