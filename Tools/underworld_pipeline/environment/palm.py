"""SM_LA_PalmTree (T-LOOK-12): Mexican fan palm (Washingtonia robusta), the street palm of Los Angeles.

Replaces the crown of 16 solid paddles. Every leaf is one bent card with a cut-out fan drawn here
(own texture, no photo): a stalk, about forty pleated fingers that are joined in the middle and free
at the tips, green for the living crown, straw for the skirt of dead leaves that hangs under it.
Trunk: slim, flared at the foot, slightly bowed, with the rings of old leaf scars.
LODs are made by hand (same leaves, fewer bends): decimating cards eats the crown.
"""
import math
import random

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFilter

HEIGHT = 10.5            # m, foot to the heart of the crown
LODS = ((4, 5), (2, 2), (1, 2))          # (cells across, cells along) of a leaf
RINGS = (18, 9, 5)
SIDES = (12, 8, 6)
CUT = 0.42               # v of the point where stalk and fan meet


def _bow(t):
    """Trunk axis at t = 0..1: a gentle sweep, back under the crown."""
    return Vector((0.34 * math.sin(t * math.pi * 0.8), -0.16 * t ** 1.7, t * HEIGHT))


def leaf_atlas(px=512, seed=61):
    """RGBA float, 2 px wide x 2 px high: green leaf left, dead leaf right. Row 0 = bottom (stalk)."""
    ss = 3
    w, h = px * ss, int(px * 1.5) * ss
    out = []
    for dead in (False, True):
        rng = random.Random(seed + dead)
        mid, dark, light, rib = (((0.70, 0.60, 0.40), (0.47, 0.38, 0.24), (0.82, 0.73, 0.52), (0.62, 0.50, 0.32)) if dead else
                                 ((0.36, 0.47, 0.20), (0.20, 0.30, 0.12), (0.50, 0.60, 0.28), (0.66, 0.70, 0.38)))
        col = Image.new("RGB", (w, h), tuple(int(c * 255) for c in mid))      # leaf colour everywhere: no halo in the mips
        a = Image.new("L", (w, h), 0)
        dc, da = ImageDraw.Draw(col), ImageDraw.Draw(a)
        hub = (w / 2, h * (1.0 - CUT))
        n = 38
        reach = h * 0.545
        fingers = list(range(n))
        fingers.sort(key=lambda i: -abs(i - (n - 1) / 2))                      # the outer ones lie behind
        for i in fingers:
            t = (i + 0.5) / n * 2 - 1
            ang = t * math.radians(118) + rng.uniform(-0.012, 0.012)
            ln = reach * (1.0 - 0.36 * abs(t) ** 1.8) * rng.uniform(0.93, 1.0) * (rng.uniform(0.72, 1.0) if dead else 1.0)
            d = np.array((math.sin(ang), -math.cos(ang)))
            s = np.array((d[1], -d[0]))
            half = math.radians(118) / n * 1.12
            r0, r1 = ln * 0.60, ln
            wide = r0 * math.tan(half)
            tip = np.array(hub) + d * r1 + s * rng.uniform(-0.5, 0.5) * wide * (2.4 if dead else 1.1)
            p0 = np.array(hub)
            pl, pr = p0 + d * r0 + s * wide, p0 + d * r0 - s * wide
            ql, qr = p0 + d * (r0 + (r1 - r0) * 0.5) + s * wide * 0.62, p0 + d * (r0 + (r1 - r0) * 0.5) - s * wide * 0.62
            c = p0 + d * r0
            shade = rng.uniform(0.86, 1.12)
            tone = lambda k: tuple(int(min(1.0, v * shade) * 255) for v in k)
            pts = lambda *q: [tuple(map(float, x)) for x in q]
            da.polygon(pts(p0, pl, ql, tip, qr, pr), fill=255)
            dc.polygon(pts(p0, pl, ql, tip, c), fill=tone(light))
            dc.polygon(pts(p0, pr, qr, tip, c), fill=tone(dark))
            dc.line(pts(p0, c, tip), fill=tone(rib), width=max(1, int(wide * 0.16)))
        sw = w * 0.020
        stalk = [(hub[0] - sw * 1.5, h), (hub[0] - sw, hub[1] - h * 0.02), (hub[0] + sw, hub[1] - h * 0.02), (hub[0] + sw * 1.5, h)]
        dc.polygon(stalk, fill=tuple(int(c * 255) for c in rib))
        dc.polygon([stalk[0], stalk[1], (hub[0], hub[1]), (hub[0], h)], fill=tuple(int(c * 215) for c in rib))
        da.polygon(stalk, fill=255)
        size = (px, px * 2)                                                     # stretched to a power of two
        c = np.asarray(col.filter(ImageFilter.GaussianBlur(ss * 0.4)).resize(size, Image.LANCZOS), np.float32) / 255.0
        al = np.asarray(a.resize(size, Image.LANCZOS), np.float32) / 255.0
        yy, xx = np.mgrid[0:size[1], 0:size[0]].astype(np.float32)
        yy *= 0.75
        r = np.hypot(xx - size[0] / 2, yy - px * 1.5 * (1.0 - CUT)) / (px * 1.5 * 0.545)
        k = np.clip(r, 0, 1)[:, :, None]
        c = c * (1.0 + (0.16 - 0.30 * k)) + np.array((0.05, 0.04, -0.01), np.float32) * k ** 3      # paler heart, dry tips
        out.append(np.dstack([np.clip(c, 0, 1), al]))
    return np.concatenate(out, axis=1)[::-1]                                    # numpy images here start at the bottom


def bark(px=512, seed=62):
    """Grey-brown trunk, tiles in both directions: leaf-scar rings, fine vertical splits. (diff, orm, normal)"""
    rng = np.random.default_rng(seed)

    def noise(sx, sy):
        f = np.fft.fft2(rng.standard_normal((px, px)))
        fx, fy = np.fft.fftfreq(px)[None, :], np.fft.fftfreq(px)[:, None]
        n = np.real(np.fft.ifft2(f * np.exp(-2 * ((fx * sx) ** 2 + (fy * sy) ** 2) * 9.87)))
        return ((n - n.mean()) / (n.std() + 1e-6)).astype(np.float32)

    y = np.linspace(0, 1, px, endpoint=False, dtype=np.float32)[:, None]
    phase = y * 13 + 0.16 * noise(60, 14) + 0.05 * noise(9, 5)
    ring = (phase % 1.0)
    lip = np.exp(-((ring - 0.12) / 0.09) ** 2)
    split = np.clip(noise(1.6, 26) - 0.9, 0, 1.6)
    grain = noise(1.2, 9)
    h = 0.55 * lip + 0.18 * ring - 0.50 * split + 0.07 * grain
    lum = 0.44 + 0.10 * (ring - 0.5) + 0.07 * lip - 0.20 * split + 0.028 * grain + 0.045 * noise(40, 40)
    col = np.clip(lum[:, :, None] * np.array((1.06, 0.94, 0.80), np.float32), 0.05, 0.9)
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 2.4
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 2.4
    nz = 1.0 / np.sqrt(gx * gx + gy * gy + 1.0)
    nrm = np.dstack([-gx * nz, -gy * nz, nz]) * 0.5 + 0.5
    ao = np.clip(1.0 - 0.45 * split - 0.18 * np.exp(-((ring - 0.0) / 0.06) ** 2), 0.3, 1.0)
    return col, np.dstack([ao, np.full_like(ao, 0.88), np.zeros_like(ao)]), nrm.astype(np.float32)


def _leaves():
    """[(foot, direction, up, length, width, droop, dead)] - spiral crown over a hanging skirt."""
    rng = random.Random(63)
    heart = _bow(1.0)
    out = []
    n = 38
    for i in range(n):
        u = (i + 0.5) / n
        el = math.radians(84 - 102 * u ** 0.95 + rng.uniform(-6, 6))            # upright spears to hanging leaves
        az = i * 2.39996 + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el)))
        ln = 2.15 * rng.uniform(0.90, 1.06) * (0.80 if i < 5 else 1.0)
        out.append((heart + Vector((0, 0, 0.22 - 0.42 * u)) + Vector((d.x, d.y, 0)) * 0.10, d, ln, ln * rng.uniform(0.60, 0.68), 0.16 + 0.30 * u, False))
    for i in range(30):
        az = i * 2.39996 + rng.uniform(-0.25, 0.25)
        el = math.radians(rng.uniform(-86, -58) + 6 * (i / 30))
        d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el)))
        out.append((heart + Vector((0, 0, -0.30 - 0.75 * (i / 30))) + Vector((math.cos(az), math.sin(az), 0)) * 0.13, d,
                    rng.uniform(1.25, 1.75), rng.uniform(0.62, 0.85), 0.05, True))
    return out


def _crown(name, cells):
    nu, nv = cells
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    for foot, d, ln, wd, droop, dead in _leaves():
        flat = Vector((d.x, d.y, 0)).normalized() if abs(d.z) < 0.999 else Vector((1, 0, 0))
        side = Vector((-flat.y, flat.x, 0))
        up = side.cross(d) * -1.0 if side.cross(d).z < 0 else side.cross(d)
        grid = []
        for j in range(nv + 1):
            v = j / nv
            row = []
            for i in range(nu + 1):
                s = i / nu * 2 - 1
                fan = max(0.0, (v - 0.30) / 0.70)
                p = foot + d * (ln * v) + side * (s * wd * 0.5 * (1.0 - 0.10 * fan * abs(s)))
                p += up * (0.10 * wd * (1 - abs(s) * 2.0) * fan)                 # pleated: the middle stands up
                p += Vector((0, 0, -droop * ln * fan ** 2 * (0.55 + 0.45 * abs(s))))    # tips and sides hang
                row.append(bm.verts.new(p))
            grid.append(row)
        for j in range(nv):
            for i in range(nu):
                f = bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
                f.smooth = True
                for lp, (a, b) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                    lp[uv].uv = ((a / nu) * 0.5 + (0.5 if dead else 0.0), b / nv)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return me


def _trunk(name, rings, sides):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows, zs = [], []
    for k in range(rings + 1):
        t = (k / rings) ** 1.35                                                  # more rings where the foot flares
        c = _bow(t)
        r = 0.165 + 0.05 * (1 - t) + 0.17 * math.exp(-t * HEIGHT / 0.42)
        if k == rings:
            r = 0.13
        rows.append([bm.verts.new((c.x + math.cos(math.tau * i / sides) * r, c.y + math.sin(math.tau * i / sides) * r, c.z)) for i in range(sides)])
        zs.append(c.z)
    for k in range(rings):
        for i in range(sides):
            j = (i + 1) % sides
            f = bm.faces.new((rows[k][i], rows[k][j], rows[k + 1][j], rows[k + 1][i]))
            f.smooth = True
            for lp, (a, b) in zip(f.loops, ((i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1))):
                lp[uv].uv = (a / sides, zs[b] / 1.35)
    bmesh.ops.triangulate(bm, faces=[bm.faces.new(rows[-1])])                    # hidden in the crown
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return me


def build(root, PBR, distances=(40.0, 100.0, 450.0)):
    """Two meshes (trunk, crown) with hand-made LODs, and an own collision tube for the trunk only."""
    col, orm, nrm = bark()
    m_bark = PBR.make_pbr_material("M_LA_PalmBark", PBR.pack_np_image("T_LA_PalmBark_D", col, False, "JPEG", 90),
                                   PBR.pack_np_image("T_LA_PalmBark_N", nrm, True, "JPEG", 92),
                                   PBR.pack_np_image("T_LA_PalmBark_ORM", orm.astype(np.float32), True, "JPEG", 85), normal_strength=0.9)
    m_leaf = PBR.make_pbr_material("M_LA_PalmFrond", PBR.pack_np_image("T_LA_PalmFrond_D", leaf_atlas(), False, "PNG"),
                                   roughness=0.62, alpha_mode="CLIP")
    nt = m_leaf.node_tree                                                        # alpha through ROUND = glTF alphaMode MASK
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    src = bsdf.inputs["Alpha"].links[0].from_socket
    rnd = nt.nodes.new("ShaderNodeMath")
    rnd.operation = "ROUND"
    nt.links.new(src, rnd.inputs[0])
    nt.links.new(rnd.outputs[0], bsdf.inputs["Alpha"])
    m_leaf.use_backface_culling = False
    made = {}
    for part, mat in (("Trunk", m_bark), ("Crown", m_leaf)):
        base = None
        for lod in range(3):
            name = f"SM_LA_PalmTree_{part}" + (f"_LOD{lod}" if lod else "")
            me = _trunk(name, RINGS[lod], SIDES[lod]) if part == "Trunk" else _crown(name, LODS[lod])
            me.materials.append(mat)
            ob = bpy.data.objects.new(name, me)
            bpy.context.scene.collection.objects.link(ob)
            ob["uw_lod"] = lod
            ob["uw_visibility_range"] = [0.0 if lod == 0 else distances[lod - 1], distances[lod]]
            if base is None:
                base, ob.parent = ob, root
            else:
                ob.parent = base
                ob.matrix_parent_inverse = Matrix.Identity(4)
        base["uw_allow_uv_overlap"] = True                                       # every leaf shows the same picture
        made[part] = base
    return made
