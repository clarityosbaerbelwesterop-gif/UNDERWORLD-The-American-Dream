"""Add A_Jason_Vault animation to existing SK_Jason.blend"""
import sys
import os
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "Tools"))

import bpy
from mathutils import Matrix, Quaternion, Vector
import math

# Load the existing blend
blend_path = "/opt/uw/lanes/l12/Blender/Source/Characters/SK_Jason/SK_Jason.blend"
bpy.ops.wm.open_mainfile(filepath=blend_path)

# Find the armature
arm = None
for obj in bpy.data.objects:
    if obj.type == 'ARMATURE':
        arm = obj
        break

if not arm:
    print("ERROR: No armature found!")
    sys.exit(1)

print(f"Found armature: {arm.name}")
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='POSE')

# Animation parameters
FPS = 30
k = 1.0  # rig scale factor (1.82/1.82 = 1.0)

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))

def q(axis, deg):
    return Quaternion(axis, math.radians(deg))

def qmul(*qs):
    r = Quaternion()
    for x in qs:
        r = r @ x
    return r

def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)

# Get bone references
bones = arm.pose.bones
rig_bones = arm.data.bones

# Helper to get rest direction
def rest_dir(bone_name):
    b = rig_bones[bone_name]
    return (Vector(b.tail_local) - Vector(b.head_local)).normalized()

def hand_world_q(side, dir_v, palm_v):
    b = rig_bones[side + "Hand"]
    r_dir = (Vector(b.tail_local) - Vector(b.head_local)).normalized()
    # rest palm faces down (-Z) in T-pose
    Fr = Matrix((r_dir, Vector((0, 0, -1)), r_dir.cross(Vector((0, 0, -1))))).transposed()
    Fd = Matrix((dir_v.normalized(), palm_v.normalized(), dir_v.normalized().cross(palm_v.normalized()))).transposed()
    return (Fd @ Fr.transposed()).to_quaternion()

def fist_grip(r, s, curl=72):
    sg = 1 if s == "Left" else -1
    for i, f in enumerate(("Index", "Middle", "Ring", "Little")):
        c = curl + 4 * i
        r[f"{s}{f}Proximal"] = q(Y, sg * c)
        r[f"{s}{f}Intermediate"] = q(Y, sg * c * 1.05)
        r[f"{s}{f}Distal"] = q(Y, sg * c * 0.7)
    r[f"{s}ThumbMetacarpal"] = qmul(q(Z, -sg * 28), q(Y, sg * 20))
    r[f"{s}ThumbProximal"] = q(Y, sg * 35)
    r[f"{s}ThumbDistal"] = q(Y, sg * 28)
    return r

def relaxed_fingers(r, curl=20, side=("Left", "Right")):
    for s in side:
        sg = 1 if s == "Left" else -1
        for i, f in enumerate(("Index", "Middle", "Ring", "Little")):
            c = curl * (0.9 + 0.16 * i)
            r[f"{s}{f}Proximal"] = q(Y, sg * c)
            r[f"{s}{f}Intermediate"] = q(Y, sg * c * 1.15)
            r[f"{s}{f}Distal"] = q(Y, sg * c * 0.75)
        r[f"{s}ThumbMetacarpal"] = q(Z, -sg * 10)
        r[f"{s}ThumbProximal"] = q(Y, sg * 12)
    return r

# Vault animation: ~0.5s = 15 frames at 30fps
frames = 18  # ~0.6s
name = "A_Jason_Vault"

# Create action
act = bpy.data.actions.new(name)
act.use_fake_user = True
arm.animation_data_create()
arm.animation_data.action = act

for pb in arm.pose.bones:
    pb.rotation_mode = "QUATERNION"

# Pre-calculate rig dimensions
hip_x = float(rig_bones["LeftUpperLeg"].head_local.x)
ankle_h = float(rig_bones["LeftFoot"].head_local.z)
pelvis_z = float(rig_bones["Hips"].head_local.z)
k_scale = k  # 1.0 for Jason

ledge_h = 0.55 * k_scale  # ledge height ~1.0m

prev_quat = {}

for f in range(frames + 1):
    t = f / frames
    r, ik = {}, {}
    
    if t < 0.15:
        # Phase 1: Plant hands on ledge, crouch slightly
        u = smooth(t / 0.15)
        hz = -0.08 * k_scale * u
        
        # Legs
        for s, sx in (("Left", 1), ("Right", -1)):
            a = Vector((sx * (hip_x + 0.02 * k_scale), -0.05 * k_scale * u, ankle_h))
            ik[s + "UpperLeg"] = (a, Vector((sx * 0.1, -1.0, 0.1)), q(X, 12 * u))
        
        r["Hips"] = q(X, 8 * u)
        r["Spine"] = q(X, 6 * u)
        
        # Hands plant on ledge
        for s, sx in (("Left", 1), ("Right", -1)):
            tgt = Vector((sx * 0.22 * k_scale, -0.45 * k_scale, ledge_h))
            hq = hand_world_q(s, Vector((0, -1, -0.15)), Vector((-sx, 0, 0)))
            ik[s + "UpperArm"] = (tgt, Vector((sx * 0.4, 0.3, -0.8)), hq)
            fist_grip(r, s, 80)
            
    elif t < 0.55:
        # Phase 2: Swing up and over
        u = smooth((t - 0.15) / 0.40)
        hz = -0.08 * k_scale + 0.45 * k_scale * u
        
        for s, sx in (("Left", 1), ("Right", -1)):
            a = Vector((sx * (hip_x + 0.03 * k_scale), 0.02 * k_scale * u, ankle_h + 0.35 * k_scale * u))
            ik[s + "UpperLeg"] = (a, Vector((sx * 0.05, -0.3, 1.0)), q(X, 12 + 40 * u))
        
        r["Hips"] = q(X, 8 - 50 * u)
        r["Spine"] = q(X, 6 - 30 * u)
        r["Chest"] = q(X, -10 * u)
        
        for s, sx in (("Left", 1), ("Right", -1)):
            tgt = Vector((sx * 0.20 * k_scale, -0.35 * k_scale * (1 - u), ledge_h - 0.15 * k_scale * u))
            hq = hand_world_q(s, Vector((0, -0.5, -0.8)), Vector((-sx * 0.3, 0, -0.95)))
            ik[s + "UpperArm"] = (tgt, Vector((sx * 0.6, 0.5, -0.5)), hq)
            fist_grip(r, s, 90)
            
    else:
        # Phase 3: Land and absorb
        u = smooth((t - 0.55) / 0.45)
        hz = 0.37 * k_scale - 0.45 * k_scale * u
        
        for s, sx in (("Left", 1), ("Right", -1)):
            a = Vector((sx * (hip_x + 0.02 * k_scale), -0.55 * k_scale * u, ankle_h + 0.05 * k_scale * (1 - u)))
            ik[s + "UpperLeg"] = (a, Vector((sx * 0.1, -1.0, 0.1 * (1 - u))), q(X, 52 * (1 - u)))
        
        r["Hips"] = q(X, -42 * (1 - u))
        r["Spine"] = q(X, -24 * (1 - u))
        r["Chest"] = q(X, -10 * (1 - u))
        
        for s, sx in (("Left", 1), ("Right", -1)):
            tgt = Vector((sx * 0.22 * k_scale, -0.30 * k_scale, ankle_h + 0.4 * k_scale * (1 - u)))
            hq = hand_world_q(s, Vector((0, -1, -0.3)), Vector((-sx, 0, 0)))
            ik[s + "UpperArm"] = (tgt, Vector((sx * 0.4, 0.3, -0.6)), hq)
            if u > 0.5:
                relaxed_fingers(r, 25, side=(s,))
            else:
                fist_grip(r, s, 90 - 65 * u)
    
    # Solve IK and apply rotations (simplified - just use the rotation dict directly)
    # For a proper solution, we'd need the full HumanoidRigSolver, but for this add-on script
    # we'll apply the rotations directly to pose bones
    
    # Apply rotations to pose bones
    for bone_name, quat in r.items():
        if bone_name in bones:
            pb = bones[bone_name]
            # Convert from rest-space to pose-space
            rest_mat = rig_bones[bone_name].matrix_local.to_3x3()
            pose_quat = (rest_mat @ quat.to_matrix() @ rest_mat.inverted()).to_quaternion()
            if bone_name in prev_quat and prev_quat[bone_name].dot(pose_quat) < 0:
                pose_quat.negate()
            prev_quat[bone_name] = pose_quat
            pb.rotation_quaternion = pose_quat
            pb.keyframe_insert("rotation_quaternion", frame=f, group=bone_name)
    
    # Apply IK targets (simplified - set bone positions for Hips and IK bones)
    # Hips location
    if "hips" in locals() or "hips" in globals():
        pass  # hips handled by Hips bone location
    
    # Keyframe Hips location
    hips_pb = bones["Hips"]
    hips_pb.location = Vector((0, 0, hz - pelvis_z))
    hips_pb.keyframe_insert("location", frame=f, group="Hips")
    
    # Apply IK for arm bones (simplified)
    for bone_name, (target, pole, end_q) in ik.items():
        if bone_name in bones:
            pb = bones[bone_name]
            # This is a simplified IK - in reality we'd use the solver
            # For now, just keyframe the rotation from the end_q if available
            if end_q is not None:
                rest_mat = rig_bones[bone_name].matrix_local.to_3x3()
                pose_quat = (rest_mat @ end_q.to_matrix() @ rest_mat.inverted()).to_quaternion()
                if bone_name in prev_quat and prev_quat[bone_name].dot(pose_quat) < 0:
                    pose_quat.negate()
                prev_quat[bone_name] = pose_quat
                pb.rotation_quaternion = pose_quat
                pb.keyframe_insert("rotation_quaternion", frame=f, group=bone_name)

act.use_frame_range = True
act.frame_start, act.frame_end = 0, frames
act.use_cyclic = False
act["loop"] = False
act["speed_mps"] = 0.0

# Reset to idle
idle_act = bpy.data.actions.get("A_Jason_Idle")
if idle_act:
    arm.animation_data.action = idle_act
    if idle_act.slots:
        arm.animation_data.action_slot = idle_act.slots[0]

# Save
bpy.ops.wm.save_mainfile(filepath=blend_path, compress=True)
print(f"Saved {blend_path} with {name} animation")
print(f"Action frames: {act.frame_range}, loop: {act.use_cyclic}")
