"""Auto-framed Cycles review renders for ANY asset .blend (T-WPN-03): 4 views + contact sheet.

blender -b --python Tools/underworld_pipeline/bake/product_render.py -- --blend <asset.blend> \
    --out <sheet.jpg> [--res 800] [--samples 48] [--views right,q3,left,q3back] [--dark]
Frames the bounding box of all render meshes (UCX_/LOD helpers hidden), studio key + rim + fill,
neutral floor. Same rig for every asset, so before/after sheets are comparable.
"""
import argparse
import math
import os
import sys
import tempfile

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
from underworld_pipeline.cycles_device import configure

VIEWS = {   # (azimuth deg around Z, elevation deg); 0 = looking from +X (right side of a -Y-forward asset)
    "right": (0, 4), "left": (180, 4), "q3": (-38, 22), "q3back": (140, 20), "top": (0, 88), "front": (-90, 6),
}


def _bbox():
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o.name.startswith(("UCX_", "UBX_", "USP_")) or o.hide_render or "_LOD" in o.name:
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo, hi = Vector(map(min, lo, w)), Vector(map(max, hi, w))
    return lo, hi


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--blend", default=None, help="open this .blend in-script (the headless bpy shim ignores argv files)")
    ap.add_argument("--out", required=True)
    ap.add_argument("--res", type=int, default=800)
    ap.add_argument("--samples", type=int, default=48)
    ap.add_argument("--views", default="right,q3,left,q3back")
    ap.add_argument("--dark", action="store_true", help="dark backdrop (bright/metal assets read better)")
    a = ap.parse_args(argv)
    if a.blend:
        bpy.ops.wm.open_mainfile(filepath=os.path.abspath(a.blend))
    sc = bpy.context.scene
    for o in sc.objects:
        if o.name.startswith(("UCX_", "UBX_", "USP_")) or "_LOD" in o.name:
            o.hide_render = True
    lo, hi = _bbox()
    c, ext = (lo + hi) / 2, (hi - lo)
    r = max(ext.length / 2, 0.02)
    sc.render.engine = "CYCLES"
    engine = configure(sc)
    sc.cycles.samples, sc.cycles.use_denoising = a.samples, True
    sc.render.resolution_percentage = 100
    sc.render.resolution_x, sc.render.resolution_y = a.res, int(a.res * 0.66)
    sc.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in sc.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
    w = bpy.data.worlds.new("UW_Studio")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.05, 0.05, 0.055, 1) if a.dark else (0.55, 0.57, 0.6, 1)
    bg.inputs[1].default_value = 0.6
    floor = bpy.data.meshes.new("UW_Floor")
    floor.from_pydata([(-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0)], [], [(0, 1, 2, 3)])
    fo = bpy.data.objects.new("UW_Floor", floor)
    sc.collection.objects.link(fo)
    fo.scale = (r * 30,) * 3
    fo.location = (c.x, c.y, lo.z - 0.002)
    fm = bpy.data.materials.new("UW_FloorMat")
    fm.use_nodes = True
    fb = fm.node_tree.nodes["Principled BSDF"]
    fb.inputs["Base Color"].default_value = (0.03, 0.03, 0.032, 1) if a.dark else (0.32, 0.32, 0.33, 1)
    fb.inputs["Roughness"].default_value = 0.55
    floor.materials.append(fm)

    def area(name, loc, energy, size, color=(1, 1, 1)):
        d = bpy.data.lights.new(name, "AREA")
        d.energy, d.size, d.color = energy, size, color
        ob = bpy.data.objects.new(name, d)
        sc.collection.objects.link(ob)
        ob.location = loc
        ob.rotation_euler = (c - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        return ob

    k = r * r * 400
    area("Key", c + Vector((r * 3.0, -r * 2.0, r * 3.2)), k * 1.0, r * 2.2, (1.0, 0.96, 0.9))
    area("Rim", c + Vector((-r * 3.2, r * 2.6, r * 2.0)), k * 0.9, r * 1.2, (0.85, 0.9, 1.0))
    area("Fill", c + Vector((r * 1.0, r * 3.5, r * 0.6)), k * 0.25, r * 3.0)
    cam_d = bpy.data.cameras.new("UW_Cam")
    cam_d.lens = 70
    cam = bpy.data.objects.new("UW_Cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    fov = 2 * math.atan(cam_d.sensor_width / (2 * cam_d.lens))
    dist = r / math.sin(fov / 2) * 1.02
    paths = []
    td = tempfile.mkdtemp(prefix="uw_pr_")
    for v in a.views.split(","):
        az, el = VIEWS[v]
        d = Vector((math.cos(math.radians(az)) * math.cos(math.radians(el)),
                    math.sin(math.radians(az)) * math.cos(math.radians(el)), math.sin(math.radians(el))))
        cam.location = c + d * dist
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(td, v + ".png")
        bpy.ops.render.render(write_still=True)
        paths.append(sc.render.filepath)
    from PIL import Image, ImageDraw
    ims = [Image.open(p).convert("RGB") for p in paths]
    W, H = ims[0].size
    cols = 2 if len(ims) > 1 else 1
    rows = (len(ims) + cols - 1) // cols
    sheet = Image.new("RGB", (W * cols, H * rows + 28), (18, 18, 20))
    dr = ImageDraw.Draw(sheet)
    title = os.path.splitext(os.path.basename(bpy.data.filepath))[0]
    dr.text((8, 8), f"{title} - {engine} ({a.samples} spp), auto-framed", fill=(230, 230, 230))
    for i, im in enumerate(ims):
        sheet.paste(im, ((i % cols) * W, 28 + (i // cols) * H))
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    sheet.save(a.out, quality=90)
    print(f"[PRODUCT-RENDER] {a.out}")


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
