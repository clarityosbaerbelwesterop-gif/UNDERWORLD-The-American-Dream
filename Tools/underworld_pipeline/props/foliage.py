"""Leaves (T-LOOK-13): plants from pictures of twigs instead of leaf-coloured balls.

`leaf_atlas(kind)` draws four twigs (own work, no photo) with cut-out leaves; `leaves(P, ...)` sets cards of
them round an ellipsoid with normals that point outwards, so a crown is lit as one body, over a dark core that
hides the gaps. Levels of detail keep fewer, larger cards of the same crown (parts Leaves, Leaves_LOD1, _LOD2).
"""
import math
import random

import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFilter

from . import kit

# kind: leaf length and width as share of the twig picture, leaves per twig, colours (shade, body, light), tip shape
KINDS = {
    "bush": dict(ln=0.125, wd=0.060, n=120, shade=(0.13, 0.20, 0.09), body=(0.27, 0.38, 0.17), light=(0.45, 0.55, 0.26), lobes=0),
    "oak": dict(ln=0.095, wd=0.055, n=170, shade=(0.12, 0.17, 0.09), body=(0.24, 0.32, 0.16), light=(0.39, 0.46, 0.25), lobes=0),
    "scrub": dict(ln=0.070, wd=0.028, n=260, shade=(0.17, 0.19, 0.12), body=(0.33, 0.36, 0.23), light=(0.50, 0.50, 0.34), lobes=0),
    "plane": dict(ln=0.165, wd=0.165, n=85, shade=(0.16, 0.24, 0.10), body=(0.33, 0.45, 0.19), light=(0.52, 0.62, 0.30), lobes=5),
    "garden": dict(ln=0.150, wd=0.095, n=80, shade=(0.12, 0.23, 0.09), body=(0.25, 0.43, 0.15), light=(0.45, 0.62, 0.26), lobes=3),
}


def _leaf(ln, wd, lobes):
    """Half outline of a leaf along +Y: [(y, half width)]."""
    if lobes == 0:
        return [(0, 0), (0.18, 0.34), (0.42, 0.5), (0.7, 0.36), (1.0, 0)]
    if lobes == 3:
        return [(0, 0), (0.08, 0.30), (0.30, 0.50), (0.40, 0.30), (0.66, 0.34), (1.0, 0)]
    return [(0, 0), (0.02, 0.26), (0.22, 0.50), (0.27, 0.27), (0.58, 0.44), (0.62, 0.20), (1.0, 0)]


def leaf_atlas(kind, px=1024, seed=71):
    k = KINDS[kind]
    ss, cell = 2, px // 2
    s = cell * ss
    out = np.zeros((px, px, 4), np.float32)
    for q in range(4):
        rng = random.Random(seed * 10 + q)
        col = Image.new("RGB", (s, s), tuple(int(c * 255) for c in k["body"]))
        a = Image.new("L", (s, s), 0)
        dc, da = ImageDraw.Draw(col), ImageDraw.Draw(a)
        twigs = []
        for t in range(5):                                             # a fan of thin twigs from the lower edge
            ang = (t - 2) * 0.40 + rng.uniform(-0.12, 0.12)
            p, path = np.array((s * (0.5 + 0.02 * (t - 2)), s * 0.97)), []
            for j in range(7):
                path.append(p.copy())
                p = p + np.array((math.sin(ang), -math.cos(ang))) * s * (0.135 if t in (1, 2, 3) else 0.105)
                ang += rng.uniform(-0.18, 0.18)
            twigs.append(path)
            pts = [tuple(map(float, v)) for v in path]
            dc.line(pts, fill=(70, 56, 40), width=max(2, int(s * 0.006)))
            da.line(pts, fill=255, width=max(2, int(s * 0.006)))
        for i in range(k["n"]):
            depth = i / k["n"]                                         # later ones lie on top and are lighter
            path = twigs[rng.randrange(5)]
            j = rng.uniform(0.8, 5.98)
            b0, b1 = path[int(j)], path[min(6, int(j) + 1)]
            base = b0 + (b1 - b0) * (j % 1.0) + np.array((rng.gauss(0, 0.028), rng.gauss(0, 0.028))) * s
            along = math.atan2(b1[0] - b0[0], -(b1[1] - b0[1]))
            ang = along + rng.choice((-1, 1)) * rng.uniform(0.25, 1.35)
            ln, wd = k["ln"] * s * rng.uniform(0.75, 1.15), k["wd"] * s * rng.uniform(0.7, 1.05)
            d, n = np.array((math.sin(ang), -math.cos(ang))), np.array((math.cos(ang), math.sin(ang)))
            half = _leaf(ln, wd, k["lobes"])
            left = [tuple(map(float, base + d * y * ln + n * w * wd)) for y, w in half]
            right = [tuple(map(float, base + d * y * ln - n * w * wd)) for y, w in half]
            if any(not (0.015 * s < x < 0.985 * s and 0.015 * s < y < 0.985 * s) for x, y in left + right):
                continue
            mix = 0.30 + 0.70 * depth
            tone = np.array(k["shade"]) * (1 - mix) + np.array(k["body"]) * mix
            tone = tone * rng.uniform(0.84, 1.16) + np.array((0.05, 0.02, 0.0)) * max(0.0, rng.gauss(-0.4, 0.8))
            lit = tone * 0.55 + np.array(k["light"]) * 0.45 * (0.5 + 0.5 * depth)
            c8 = lambda v: tuple(int(min(1.0, max(0.0, float(x))) * 255) for x in v)
            dc.polygon(left, fill=c8(lit))
            dc.polygon(right, fill=c8(tone))
            dc.line([left[0], left[-1]], fill=c8(lit * 1.12), width=max(1, int(s * 0.002)))
            da.polygon(left, fill=255)
            da.polygon(right, fill=255)
        c = np.asarray(col.filter(ImageFilter.GaussianBlur(0.5)).resize((cell, cell), Image.LANCZOS), np.float32) / 255
        al = np.asarray(a.resize((cell, cell), Image.LANCZOS), np.float32) / 255
        out[(q // 2) * cell:(q // 2 + 1) * cell, (q % 2) * cell:(q % 2 + 1) * cell] = np.dstack([c, al])
    return out[::-1].copy()


for _kind in KINDS:
    def _gen(_s, kind=_kind):
        d = leaf_atlas(kind)
        n = d.shape[0]
        return d, np.full((n, n), 0.68, np.float32), None
    kit.GENERATED.setdefault("leaf_" + _kind, _gen)
    kit.MATERIALS.setdefault("leaf_" + _kind, ("gen:leaf_" + _kind, (1.0, 1.0, 1.0), 1.0, 0.0, 0.0, 0.0))
    kit.MATERIALS.setdefault("leafcore_" + _kind, (None, tuple(c * 0.62 for c in KINDS[_kind]["shade"]), 1.0, 0.0, 0.95, 0.0))



def _bark(s):
    """Furrowed grey-brown bark (oaks, stems, poles), tiles both ways. Own work."""
    rng = np.random.default_rng(83)

    def noise(sx, sy):
        fx, fy = np.fft.fftfreq(s)[None, :], np.fft.fftfreq(s)[:, None]
        n = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((s, s))) * np.exp(-2 * ((fx * sx) ** 2 + (fy * sy) ** 2) * 9.87)))
        return ((n - n.mean()) / (n.std() + 1e-6)).astype(np.float32)

    ridge = np.abs(noise(s / 60, s / 14))
    cut = np.clip(1.0 - ridge * 2.2, 0, 1)                       # narrow dark furrows between plates
    grain = noise(1.2, 6)
    h = np.clip(ridge, 0, 1.4) * 0.7 - 0.5 * cut + 0.06 * grain
    lum = np.clip(0.80 + 0.12 * np.clip(ridge, 0, 1.4) - 0.42 * cut + 0.05 * grain + 0.05 * noise(s / 12, s / 12), 0.2, 1.2)
    gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 2.2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 2.2
    nz = 1.0 / np.sqrt(gx * gx + gy * gy + 1.0)
    return np.repeat(lum[:, :, None], 3, axis=2).astype(np.float32), np.full((s, s), 0.9, np.float32), (np.dstack([-gx * nz, -gy * nz, nz]) * 0.5 + 0.5).astype(np.float32)


kit.GENERATED.setdefault("bark", _bark)
kit.MATERIALS["bark_oak"] = ("gen:bark", (0.40, 0.35, 0.29), 0.9, 0.0, 0.0, 0.9)          # the scan came out near black
kit.MATERIALS["bark_stem"] = ("gen:bark", (0.38, 0.30, 0.22), 0.5, 0.0, 0.0, 0.8)

LODS = ((1.0, 1.0), (0.5, 1.36), (0.24, 1.85))          # (share of the cards, size)


def leaves(P, kind, blobs, size, density=9.0, seed=1, core=0.62, limit=None, floor=None):
    """Cards round every blob (centre, (rx, ry, rz)). `size` = edge of a card, `density` = cards per m2 of shell.
    limit(v) returns how far a point is outside the room the plant may take: (dx, dy, dz) to push it back."""
    main = getattr(P, "_part_name", "__main__")
    for lod, (share, grow) in enumerate(LODS):
        rng = random.Random(seed)
        P.part("Leaves" + (f"_LOD{lod}" if lod else ""))
        bm = P.bm
        up_l = bm.verts.layers.float_vector.get("leaf_normal") or bm.verts.layers.float_vector.new("leaf_normal")
        P.leaf_parts = True
        slot = P.mat("leaf_" + kind)
        for centre, radii in blobs:
            c, r = Vector(centre), Vector(radii)
            area = 4 * math.pi * ((r.x * r.y) ** 1.6 / 3 + (r.x * r.z) ** 1.6 / 3 + (r.y * r.z) ** 1.6 / 3) ** (1 / 1.6)
            n = max(5, int(area * density))
            keep = max(4, int(round(n * share)))
            for i in range(n):
                z = 1.0 - 2.0 * (i + 0.5) / n
                phi = i * 2.39996 + rng.uniform(-0.3, 0.3)
                tilt, turn, k, q = rng.uniform(-0.55, 0.55), rng.uniform(0, math.tau), rng.uniform(0.72, 0.98), rng.randrange(4)
                if (i * keep) // n == ((i - 1) * keep) // n and i > 0:
                    continue                                           # this one only close by
                w = math.sqrt(max(0.0, 1 - z * z))
                out = Vector((math.cos(phi) * w, math.sin(phi) * w, z))
                p = c + Vector((out.x * r.x, out.y * r.y, out.z * r.z)) * k
                nrm = Vector((out.x / r.x, out.y / r.y, out.z / r.z)).normalized()
                a = nrm.orthogonal().normalized()
                a = Matrix.Rotation(turn, 3, nrm) @ a
                nn = (Matrix.Rotation(tilt, 3, a) @ nrm).normalized()
                b = nn.cross(a).normalized()
                h = size * grow * 0.5
                quad = [p - a * h - b * h, p + a * h - b * h, p + a * h + b * h, p - a * h + b * h]
                if limit is not None:
                    push = [limit(v) for v in quad]
                    d = Vector([max((v[j] for v in push), key=abs) for j in range(3)])
                    quad = [v + d for v in quad]
                if floor is not None:
                    low = min(v.z for v in quad)
                    if low < floor:
                        quad = [v + Vector((0, 0, floor - low)) for v in quad]
                vs = [bm.verts.new(v) for v in quad]
                for v in vs:
                    v[up_l] = ((v.co - c).normalized() * 0.75 + nn * 0.25).normalized()
                f = bm.faces.new(vs)
                f.material_index = slot
                f[P.uvmode] = 2 + q
                f[P.label_id] = -1
                f.smooth = True
            if core > 0:
                before = set(bm.verts)
                P.sphere(centre, 1.0, "leafcore_" + kind, segs=8 if lod == 0 else 6, rings=5 if lod == 0 else 4, scale=tuple(r * core))
                for v in bm.verts:
                    if v not in before:
                        v[up_l] = (v.co - c).normalized()
                        if limit is not None:
                            v.co += Vector(limit(v.co))
    P.part("__main__")
