import sys
sys.path.insert(0, 'Tools')
from underworld_pipeline.characters import animations as ANIM
from underworld_pipeline.characters import mh_loader as MH
from underworld_pipeline.characters import retarget as RETARGET
import bpy
from mathutils import Vector
import os

# Build a test character and generate animations
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.unit_settings.system = "METRIC"
sc.unit_settings.scale_length = 1.0
sc.render.fps, sc.render.fps_base = ANIM.FPS, 1.0

root = bpy.data.objects.new("TestChar", None)
sc.collection.objects.link(root)

cache_dir = ".cache/uwp_sources"
mh = MH.MakeHumanBase(cache_dir)
mh.apply_macro({"gender": 1.0, "age": 0.55, "muscle": 0.55, "weight": 0.50})
mh.finalize_scale(1.82, sole_extra_m=0.024)
body, _ = mh.build_body_mesh("TmpBody")
arm = mh.build_armature(root)
body.parent = arm
body.modifiers.new("Armature", "ARMATURE").object = arm
MH.convert_apose_to_tpose(arm, [body])
bpy.data.objects.remove(body, do_unlink=True)

rig = ANIM.HumanoidRigSolver(arm)

# Test with mocap walk if available
bvh_path = os.path.join(cache_dir, "mocap/makehuman_walk1.bvh")
mocap_walk = None
if os.path.isfile(bvh_path):
    mocap_walk = RETARGET.extract_walk_mocap_profile(bvh_path)

clips, gait_lookup = ANIM.build_all_actions(rig, 1.0, prefix="A_Test_", include_p2=True, mocap_walk=mocap_walk)

print("Generated clips:", file=sys.stdout, flush=True)
for nm, info in sorted(clips.items()):
    print(f"  {nm}: frames={info['frames']}, loop={info['loop']}, speed={info['speed']}, reach_clamp={info['reach_clamp_m']}m", file=sys.stdout, flush=True)

# Measure sliding for locomotion clips
print("\nFoot sliding measurements:", file=sys.stdout, flush=True)
for nm in clips:
    if "Walk" in nm or "Run" in nm or "Sprint" in nm or "Crouch" in nm:
        if nm.endswith("_Walk") or nm.endswith("_Run") or nm.endswith("_Sprint") or nm.endswith("_Crouch_Walk") or "Aim_Pistol_Walk" in nm:
            speed = gait_lookup.get(nm, {}).get("speed", 0)
            if speed > 0:
                sliding = ANIM.measure_sliding(rig, nm, speed)
                print(f"  {nm}: speed={speed} m/s, sliding={sliding*100:.2f} cm", file=sys.stdout, flush=True)

os._exit(0)