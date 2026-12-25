#!/usr/bin/env python3
"""T-PIPE-08: pictures of a person in idle pose wearing props, fitted the way the game does it (Cycles CPU).

  blender -b --factory-startup --python-exit-code 1 --python Tools/underworld_pipeline/props/gear_on_body.py -- \\
      --out <prefix> [--vest SM_Prop_Vest_Police] [--gear Hips=<file.blend|.glb>] [--gear Chest=...] \\
      [--views front,side_r,side_l,back,quarter] [--close] [--res 700x1200] [--samples 32]

The vest is pulled onto the body like Scripts/game/armor_fit.gd does; gear made for one body hangs on its bone unchanged.
A gear file carries its place as the custom property uw_from_hips_m on its root (way from the hips bone to its origin).
"""
import argparse
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
BASE = 0.075
CAM = {"front": (0, -1, 0.05), "back": (0, 1, 0.05), "side_r": (-1, 0, 0.05), "side_l": (1, 0, 0.05),
       "quarter": (-0.75, -1, 0.18), "quarter_l": (0.75, -1, 0.18), "rear_quarter": (-0.8, 1, 0.18), "top": (0, -0.35, 1)}


def read(grid, xs, ys, a, b):
    def slot(v, r):
        v = min(max(v, r[0]), r[-1])
        i = 0
        while i < len(r) - 2 and v > r[i + 1]:
            i += 1
        return i, (v - r[i]) / (r[i + 1] - r[i])
    (i, t), (j, u) = slot(a, xs), slot(b, ys)
    g = grid
    return (g[i][j] * (1 - u) + g[i][j + 1] * u) * (1 - t) + (g[i + 1][j] * (1 - u) + g[i + 1][j + 1] * u) * t


def shift(p, d, man):
    """armor_fit.gd shift() in Blender axes (front -Y)."""
    ref = d["ref"]
    ax, ay = p.x, p.y - d["axis"]
    deg = math.degrees(math.atan2(abs(ax), -ay))
    out = read(man["ring"], d["heights"], d["angles"], p.z, deg) - read(ref["ring"], d["heights"], d["angles"], p.z, deg)
    up = read(man["shoulder"], d["xs"], d["ys"], abs(p.x), p.y) - read(ref["shoulder"], d["xs"], d["ys"], abs(p.x), p.y)
    t = min(max((p.z - 0.42) / 0.07, 0), 1)
    top = t * t * (3 - 2 * t)
    v = Vector((ax, ay))
    v = v.normalized() if v.length > 1e-3 else v * 0
    return Vector((v.x * out * (1 - top), v.y * out * (1 - top), up * top))


def bring(path):
    before = set(bpy.data.objects)
    if str(path).endswith(".blend"):
        with bpy.data.libraries.load(str(path)) as (src, dst):
            dst.objects = src.objects
        for o in dst.objects:
            bpy.context.scene.collection.objects.link(o)
    else:
        bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    bpy.context.view_layer.update()
    for o in new:
        if o.name.startswith("UCX") or "_LOD1" in o.name or "_LOD2" in o.name or "_collision" in o.name:
            o.hide_render = True
    return new


def person(body, clip="A_Humanoid_Idle", frame=0):
    bpy.ops.wm.open_mainfile(filepath=str(ROOT / f"Blender/Source/Characters/{body}/{body}.blend"))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    rest = {b: arm.matrix_world @ arm.data.bones[b].matrix_local for b in ("Hips", "Chest")}
    joint = (arm.matrix_world @ arm.data.bones["LeftUpperArm"].head_local).z
    act = bpy.data.actions[clip]
    arm.animation_data_create().action = act
    if act.slots:
        arm.animation_data.action_slot = act.slots[0]
    for t in arm.animation_data.nla_tracks:
        t.mute = True
    bpy.context.scene.frame_set(frame)
    bpy.context.view_layer.update()
    return arm, rest, joint


def hang(arm, rest, bone, objs, want):
    """Rest-space placement `want` follows the bone in the current pose."""
    pose = arm.matrix_world @ arm.pose.bones[bone].matrix
    m = pose @ rest[bone].inverted() @ want
    for o in objs:
        if o.parent is None:
            o.matrix_world = m @ o.matrix_world
    bpy.context.view_layer.update()


def dress(arm, rest, joint, body, vest):
    d = json.loads((ROOT / "GodotProject/Data/Content/torso.json").read_text())
    hips = rest["Hips"].translation.z
    k = (joint - hips) / d["joint"]
    objs = bring(ROOT / f"Blender/Source/Props/{vest}/{vest}.blend")
    for o in objs:
        if o.type == "MESH":
            for v in o.data.vertices:
                p = o.matrix_world @ v.co + Vector((0, 0, BASE))
                v.co += shift(p, d, d["bodies"][body])
    hang(arm, rest, "Chest", objs, Matrix.Translation((0, 0, hips + BASE * k)) @ Matrix.Diagonal((1, 1, k, 1)))


def light(strength=1.0):
    sc = bpy.context.scene
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.66, 0.72, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.55 * strength
    for loc, e, size, col in (((-2.2, -2.8, 3.2), 190, 1.3, (1, 0.93, 0.84)), ((2.8, -1.6, 2.0), 70, 1.6, (0.8, 0.88, 1)),
                              ((1.2, 3.0, 2.8), 170, 1.2, (1, 0.95, 0.9)), ((-2.6, 1.6, 2.2), 70, 1.4, (0.85, 0.9, 1))):
        l = bpy.data.lights.new("L", "AREA")
        l.energy, l.size, l.color = e * strength, size, col
        o = bpy.data.objects.new("L", l)
        sc.collection.objects.link(o)
        o.location = loc
        o.rotation_euler = (Vector((0, 0, 1.05)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def shoot(out, view, look, dist, lens, res, samples):
    sc = bpy.context.scene
    c = bpy.data.cameras.new("C")
    c.lens, c.sensor_fit, c.sensor_height = lens, "VERTICAL", 24
    o = bpy.data.objects.new("C", c)
    sc.collection.objects.link(o)
    way = Vector(CAM[view]).normalized()
    o.location = Vector(look) + way * dist
    o.rotation_euler = (-way).to_track_quat("-Z", "Y").to_euler()
    c.clip_start = 0.01
    sc.camera = o
    sc.render.engine = "CYCLES"
    sc.cycles.device, sc.cycles.samples, sc.cycles.use_denoising = "CPU", samples, True
    sc.cycles.max_bounces = 4
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = res[0], res[1], 100
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "None"
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = f"{out}_{view}.png"
    bpy.ops.render.render(write_still=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--body", default="SK_NPC_Cop_LA")
    ap.add_argument("--vest", default="")
    ap.add_argument("--gear", action="append", default=[])
    ap.add_argument("--clip", default="A_Humanoid_Idle")
    ap.add_argument("--frame", type=int, default=0)
    ap.add_argument("--views", default="front,side_r,back,quarter")
    ap.add_argument("--close", action="store_true", help="hips only")
    ap.add_argument("--chest", action="store_true")
    ap.add_argument("--alone", action="store_true", help="the gear without the person")
    ap.add_argument("--res", default="")
    ap.add_argument("--samples", type=int, default=24)
    a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    arm, rest, joint = person(a.body, a.clip, a.frame)
    if a.vest:
        dress(arm, rest, joint, a.body, a.vest)
    for g in a.gear:
        bone, path = g.split("=", 1)
        objs = bring(Path(path).resolve())
        root = next((o for o in objs if "uw_from_hips_m" in o), None)
        way = Vector(root["uw_from_hips_m"]) if root else Vector()
        hang(arm, rest, bone, objs, Matrix.Translation(Vector((0, 0, rest["Hips"].translation.z)) + way))
    if a.alone:
        for o in bpy.data.objects:
            if o.type == "MESH" and (o.name.startswith(a.body) or "Vest" in o.name):
                o.hide_render = True
    light()
    hips = (arm.matrix_world @ arm.pose.bones["Hips"].matrix).translation
    chest = (arm.matrix_world @ arm.pose.bones["Chest"].matrix).translation
    look, dist, lens, res = (0, 0, 0.93), 5.2, 60, (560, 1000)
    if a.close:
        look, dist, lens, res = (hips.x, 0, hips.z - 0.03), 1.6, 70, (1024, 1024)
    if a.chest:
        look, dist, lens, res = (chest.x, 0, chest.z + 0.17), 1.6, 70, (1024, 1024)
    if a.res:
        res = tuple(int(v) for v in a.res.split("x"))
    for v in a.views.split(","):
        shoot(a.out, v, look, dist, lens, res, a.samples)


if __name__ == "__main__":
    main()
