"""Short hair, beard and skin of a hero head (T-LOOK-08).

What a camera sees on a head with a fade haircut are single hairs: a dense crop on top, shorter and
shorter hairs down the sides, a trimmed beard with skin between the hairs. So this module works with
hairs, not with a cap:

  - `paint_hairs` draws thousands of short strokes into the skin texture, each one placed on the 3D
    surface, pointing along the direction hair grows there (fade, sideburns, beard shadow, hairline)
  - `build_crop` plants bent cards on the scalp, each one a lock of an own strand texture
  - `build_beard_cards` adds a few hundred small tufts, so the beard has depth in profile
  - `strand_atlas` paints the lock textures

All masks are written in head coordinates (metres, front = -Y, up = +Z) relative to the landmarks of
the morphed face, following Docs/ArtDirection/Concepts/CA_Jason_Head_v01.jpg.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

SS = 2                      # strokes are drawn at twice the texture size, then averaged down
ATLAS = 1024
LOCKS, TUFTS = 8, 8         # columns in the upper (hair) and lower (beard) half of the atlas


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0) if b != a else (x > a).astype(float)
    return t * t * (3.0 - 2.0 * t)


# ------------------------------------------------------------------ where hair grows


class Head:
    """Triangles of the head with their texture coordinates, and the density masks on them."""

    def __init__(self, body_ob, lm, groom=None):
        """groom: scalp  "crop" (fade haircut) | "buzz" | "cover" (under a hair mesh) | "bald"
                  fade_m [start above/below the eyes, height of the gradient]
                  beard  "boxed" | "goatee" | "moustache" | "none";  beard_fill 0..1"""
        self.lm = lm
        g = groom or {}
        self.style = g.get("scalp", "crop")
        self.fade_lo, self.fade_h = g.get("fade_m", {"crop": [0.004, 0.040]}.get(self.style, [-0.034, 0.016]))
        self.back_m = float(g.get("hairline_back_m", 0.0))      # a higher, softer hairline (0 = haircut outline)
        self.beard_style = g.get("beard", "boxed")
        self.beard_fill = float(g.get("beard_fill", 1.0))
        me = body_ob.data
        me.calc_loop_triangles()
        n = len(me.vertices)
        co = np.empty(n * 3)
        me.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        no = np.empty(n * 3)
        me.vertex_normals.foreach_get("vector", no)
        no = no.reshape(-1, 3)
        uv = np.empty(len(me.loops) * 2)
        me.uv_layers[0].data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        t = len(me.loop_triangles)
        tv = np.empty(t * 3, dtype=np.int64)
        tl = np.empty(t * 3, dtype=np.int64)
        me.loop_triangles.foreach_get("vertices", tv)
        me.loop_triangles.foreach_get("loops", tl)
        tv, tl = tv.reshape(-1, 3), tl.reshape(-1, 3)
        self.all_uv = uv[tl].tolist()
        mid = co[tv].mean(axis=1)
        keep = mid[:, 2] > lm["neck_z"] - 0.03
        self.p, self.n, self.uv = co[tv[keep]], no[tv[keep]], uv[tl[keep]]
        cr = np.cross(self.p[:, 1] - self.p[:, 0], self.p[:, 2] - self.p[:, 0])
        self.area = np.linalg.norm(cr, axis=1) / 2
        # the skin surface for planting: outer head only (no eyelid pockets, no mouth cavity)
        faces = [tuple(int(i) for i in f) for f in tv[keep]]
        self.tree = BVHTree.FromPolygons([Vector(c) for c in co], faces)
        self.vn, self.co, self.faces = no, co, faces

    def normal_at(self, loc, face):
        """Smooth skin normal; the flat face normal would make every lock a facet of its own."""
        i = self.faces[face]
        d = [1.0 / (float(np.linalg.norm(self.co[k] - np.array(loc))) + 1e-5) for k in i]
        return Vector(sum(self.vn[k] * w for k, w in zip(i, d))).normalized()

    def sample(self, count, density, rng, tries=6):
        """`count` random surface points, distributed like density(P). -> P, N, triangle ids, barycentrics"""
        w = density(self.p.mean(axis=1)) + 0.02 * (density(self.p.max(axis=1)) > 0)
        w = np.maximum(w, density(self.p[:, 0])) * self.area
        if w.sum() <= 0:
            return None
        got = []
        need = count
        for _ in range(tries):
            tri = rng.choice(len(w), size=need * 2, p=w / w.sum())
            r = np.sqrt(rng.random(len(tri)))
            s = rng.random(len(tri))
            b = np.stack((1 - r, r * (1 - s), r * s), axis=1)
            P = np.einsum("ij,ijk->ik", b, self.p[tri])
            ok = rng.random(len(tri)) < np.clip(density(P), 0, 1)
            got.append((tri[ok], b[ok]))
            need = count - sum(len(g[0]) for g in got)
            if need <= 0:
                break
        tri = np.concatenate([g[0] for g in got])[:count]
        b = np.concatenate([g[1] for g in got])[:count]
        P = np.einsum("ij,ijk->ik", b, self.p[tri])
        N = np.einsum("ij,ijk->ik", b, self.n[tri])
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        return P, N, tri, b

    def to_uv(self, tri, b, D):
        """Texture position of the points and the texture vector of the 3D vectors D (metres)."""
        p0, e1, e2 = self.p[tri, 0], self.p[tri, 1] - self.p[tri, 0], self.p[tri, 2] - self.p[tri, 0]
        a11, a12, a22 = (e1 * e1).sum(1), (e1 * e2).sum(1), (e2 * e2).sum(1)
        b1, b2 = (D * e1).sum(1), (D * e2).sum(1)
        det = np.maximum(a11 * a22 - a12 * a12, 1e-16)
        k1, k2 = (a22 * b1 - a12 * b2) / det, (a11 * b2 - a12 * b1) / det
        u0 = self.uv[tri, 0]
        d = k1[:, None] * (self.uv[tri, 1] - u0) + k2[:, None] * (self.uv[tri, 2] - u0)
        return np.einsum("ij,ijk->ik", b, self.uv[tri]), d

    def used(self, size):
        """Texels any part of the body uses (the photo's margins carry lettering)."""
        from underworld_pipeline.characters import wardrobe_maps as MAPS
        return MAPS.uv_mask(self.all_uv, size)

    # ---- masks (P = n x 3 array) -> 0..1

    def _ear(self, P):
        lm = self.lm
        A = np.abs(P[:, 0])
        return ((A > 0.0715) & (P[:, 2] > lm["mouth_z"] + 0.004) & (P[:, 2] < lm["eye_z"] + 0.020)
                & (P[:, 1] > -0.058) & (P[:, 1] < 0.006)).astype(float)

    def hairline(self, P):
        """> 0 inside the haircut's outline (about metres from the edge), forehead and temples."""
        lm = self.lm
        A, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        edge = lm["brow_z"] + 0.0385 - 0.0045 * smooth(0.020, 0.050, A) + 0.0014 * np.sin(P[:, 0] * 420.0)
        front = z - edge
        k = np.clip((edge - z) / 0.050, 0.0, 1.2)                      # 0 at the corner, 1 at the sideburn
        side = y - (-0.1035 + 0.017 * smooth(0.25, 1.0, k))
        if self.back_m:
            # under a modelled hairstyle: behind the ears' front, above the forehead, with a wide soft edge
            return np.where(z > edge, np.maximum(front, side), side) - self.back_m - 0.55 * self.back_m * k
        return np.where(z > edge, np.maximum(front, side), side)

    def fade(self, P):
        """0 at bare skin, 1 where the haircut has its full length and density."""
        lm = self.lm
        back = smooth(-0.030, 0.075, P[:, 1])
        drop = 0.070 if self.style == "crop" else 0.050
        lo = lm["eye_z"] + self.fade_lo - drop * back
        hi = lo + self.fade_h + (drop - 0.044) * back * (self.style == "crop")
        return np.clip((P[:, 2] - lo) / (hi - lo), 0.0, 1.0)

    def scalp(self, P):
        if self.style == "bald":
            return np.zeros(len(P))
        h = self.hairline(P)
        f = self.fade(P)
        burn = (smooth(-0.090, -0.082, P[:, 1]) * smooth(-0.056, -0.062, P[:, 1])
                * smooth(self.lm["mouth_z"] + 0.012, self.lm["mouth_z"] + 0.03, P[:, 2]) * 0.42)
        d = np.maximum(f ** 1.05, burn * (1 - f) * (np.abs(P[:, 0]) > 0.045))
        return d * smooth(-0.0012, 0.0030, h) * (1 - self._ear(P))

    def beard(self, P):
        """Trimmed boxed beard with moustache: density 0..1."""
        if self.beard_style == "none":
            return np.zeros(len(P))
        lm = self.lm
        A, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        m = lm["mouth_z"]
        # cheek line: from the sideburn in a shallow curve to the corner of the moustache
        cheek = m + np.interp(A, [0.0, 0.026, 0.032, 0.045, 0.056, 0.066, 0.075],
                              [0.004, 0.004, 0.0085, 0.0195, 0.031, 0.044, 0.056])
        below = smooth(0.0035, -0.0075, z - cheek)
        back = smooth(-0.0545, -0.066, y)                              # ends in front of the ear lobe
        neck = lm["chin_z"] - 0.020 + 0.030 * smooth(-0.105, -0.055, y)
        above = smooth(-0.004, 0.012, z - neck)
        jaw = below * back * above * (0.74 + 0.26 * smooth(m + 0.010, m - 0.018, z))
        # moustache: under the nose, thinner in the philtrum, runs down beside the mouth
        top = m + np.interp(A, [0.0, 0.004, 0.012, 0.024, 0.032], [0.0195, 0.0205, 0.0215, 0.0165, 0.0095])
        tache = (smooth(0.0012, -0.003, z - top) * smooth(0.0365, 0.030, A) * smooth(m - 0.004, m + 0.001, z)
                 * (0.62 + 0.38 * smooth(0.002, 0.007, A)))
        side = smooth(0.0265, 0.0300, A) * smooth(0.0400, 0.0350, A) * smooth(m + 0.013, m + 0.006, z) \
            * smooth(m - 0.030, m - 0.020, z)
        if self.beard_style == "goatee":
            jaw = jaw * smooth(0.037, 0.030, A)
        elif self.beard_style == "moustache":
            jaw = side = jaw * 0.0
        d = np.maximum(jaw, np.maximum(tache, side * 0.9)) * (y < -0.050)
        # lips, and the two bare spots beside the soul patch
        lips = np.clip(1.10 - np.sqrt((A / 0.0265) ** 2 + ((m - z) / 0.0112) ** 2), 0.0, 1.0) * 7.0
        # the upper lip is a bow, not an ellipse: an ellipse left a bare, bright strip under the moustache
        bow = np.interp(A, [0.0, 0.005, 0.012, 0.020, 0.027], [0.0066, 0.0076, 0.0064, 0.0038, 0.0])
        lips = np.where(z > m, smooth(0.0009, -0.0009, z - m - bow), lips)
        d = d * (1 - np.clip(lips, 0, 1) * (y < -0.105))
        spot = np.exp(-(((A - 0.0170) / 0.0070) ** 2 + ((z - (m - 0.0185)) / 0.0042) ** 2))
        d = d * (1 - 0.75 * spot * (y < -0.105))
        return np.clip(d, 0.0, 1.0) * (1 - self._ear(P)) * self.beard_fill

    # ---- directions

    def hair_dir(self, P, N, rng=None, wild=0.0):
        """Growth direction on the scalp: away from the whorl on the crown, on top combed to the front."""
        whorl = np.array([0.010, 0.052, self.lm["crown_z"] - 0.012])
        d = P - whorl
        r = np.linalg.norm(d, axis=1, keepdims=True)
        d = d / np.maximum(r, 1e-6)
        side = np.cross(N, d)
        d = d + side * (0.75 * np.exp(-(r / 0.028) ** 2))              # the whorl turns
        top = smooth(0.55, 0.90, N[:, 2]) * smooth(0.050, 0.015, P[:, 1])
        d = d * (1 - 0.75 * top[:, None]) + np.array([0.10, -1.0, 0.0]) * (0.75 * top[:, None])
        down = smooth(0.55, 0.10, N[:, 2])
        d = d + np.array([0.0, -0.25, -0.75]) * (down * smooth(0.06, 0.02, P[:, 1]))[:, None]
        d = d + np.array([0.0, 0.0, -0.8]) * (down * smooth(0.02, 0.06, P[:, 1]))[:, None]
        return self._tangent(d, N, rng, wild)

    def beard_dir(self, P, N, rng=None, wild=0.0):
        m = self.lm["mouth_z"]
        s, A = np.sign(P[:, 0]), np.abs(P[:, 0])
        d = np.tile(np.array([0.0, -0.18, -1.0]), (len(P), 1))
        t = (smooth(m - 0.002, m + 0.004, P[:, 2]) * smooth(0.038, 0.032, A))[:, None]
        tache = np.stack((s * np.clip(0.25 + A / 0.022, 0, 1.4), 0 * A, -np.ones_like(A)), axis=1)
        d = d * (1 - t) + tache * t
        under = smooth(-0.2, -0.75, N[:, 2])[:, None]
        d = d * (1 - under) + np.stack((0.15 * s, np.full_like(A, 0.9), np.full_like(A, -0.2)), axis=1) * under
        return self._tangent(d, N, rng, wild)

    @staticmethod
    def _tangent(d, N, rng, wild):
        d = d - N * (d * N).sum(1, keepdims=True)
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
        if rng is not None and wild:
            a = rng.normal(0.0, wild, len(d))[:, None]
            d = d * np.cos(a) + np.cross(N, d) * np.sin(a)
        return d


# ------------------------------------------------------------------ painted hairs


def _draw(draw, uv, duv, size, length_px, width, value):
    """One hair: a slightly bent, tapering line. `uv` in texture space, v up = row index up."""
    x0, y0 = uv[0] * size, uv[1] * size
    x1, y1 = x0 + duv[0] * size, y0 + duv[1] * size
    bend = 0.12 * (value % 7 - 3) / 3.0
    mx, my = (x0 + x1) / 2 - (y1 - y0) * bend, (y0 + y1) / 2 + (x1 - x0) * bend
    draw.line((x0, y0, mx, my), fill=int(value), width=width)
    draw.line((mx, my, x1, y1), fill=int(value * 0.8), width=max(1, width - 1))


def paint_hairs(head, size, seed=7, beard=1.0, fade=1.0, beard_len_m=0.0038, hairs=(42000, 21000)):
    """Coverage (0..1) of the painted hairs and the soft shadow under them, bottom-up, size x size.

    Returned as dict(hair=..., root=..., crown=...): `hair` the strokes, `root` the darkening of skin
    with many hair roots in it, `crown` the area that hair cards cover completely.
    """
    from PIL import Image, ImageDraw
    rng = np.random.default_rng(seed)
    big = size * SS
    im = Image.new("L", (big, big), 0)
    dr = ImageDraw.Draw(im)
    tone = Image.new("L", (big, big), 128)                              # how light each single hair is
    td = ImageDraw.Draw(tone)
    tones = np.random.default_rng(seed + 991)
    dots = Image.new("L", (size, size), 0)
    dd = ImageDraw.Draw(dots)
    for kind, count in (("scalp", int(hairs[0] * fade)), ("beard", int(hairs[1] * beard))):
        dens = head.scalp if kind == "scalp" else head.beard
        got = head.sample(count, dens, rng) if count else None
        if got is None:
            continue
        P, N, tri, b = got
        k = dens(P)
        if kind == "scalp":
            D = head.hair_dir(P, N, rng, 0.30)
            L = (0.0010 + 0.0040 * head.fade(P)) * rng.uniform(0.7, 1.35, len(P))
            val = rng.uniform(120, 235, len(P)) * (0.55 + 0.45 * k)
        else:
            D = head.beard_dir(P, N, rng, 0.34)
            L = beard_len_m * (0.55 + 0.45 * k) * rng.uniform(0.6, 1.3, len(P))
            val = rng.uniform(130, 240, len(P)) * (0.60 + 0.40 * k)
        U, dU = head.to_uv(tri, b, D * L[:, None])
        # a hair that would leap across an island border is dropped
        ok = np.linalg.norm(dU, axis=1) < 0.02
        for u, du, v in zip(U[ok], dU[ok], val[ok]):
            _draw(dr, u, du, big, 0, 1, v)
            _draw(td, u, du, big, 0, 1, 235 if tones.random() < 0.45 else tones.uniform(15, 110))
            x, y = u * size
            dd.ellipse((x - 1.6, y - 1.6, x + 1.6, y + 1.6), fill=int(min(255, v)))
    hair = np.asarray(im, dtype=np.float32).reshape(size, SS, size, SS).mean(axis=(1, 3)) / 255.0
    from underworld_pipeline.characters import wardrobe_maps as MAPS
    root = MAPS.box_blur(np.asarray(dots, dtype=np.float32)[..., None] / 255.0, 3)[..., 0]
    root = MAPS.box_blur(root[..., None], 3)[..., 0]
    tone = np.asarray(tone, dtype=np.float32).reshape(size, SS, size, SS).mean(axis=(1, 3)) / 255.0
    return {"tone": tone, "hair": np.clip(hair * 1.9, 0, 1), "root": np.clip(root * 1.25, 0, 1)}


def surface_maps(head, size, fields):
    """Rasters per-point functions of the head surface into its texture. -> dict name -> (size, size)."""
    from underworld_pipeline.characters import uv_raster as UVR
    out = {}
    n = head.p.shape[0]
    attr = np.concatenate((head.p, head.n), axis=2)
    img, mask = UVR.raster(head.uv, attr, size)
    P = img[mask][:, :3]
    N = img[mask][:, 3:6]
    for k, f in fields.items():
        a = np.zeros((size, size), dtype=np.float32)
        a[mask] = f(P, N)
        out[k] = a
    out["_mask"] = mask
    return out


# ------------------------------------------------------------------ strand texture


def _lock(rng, w, h, strands, spread, clumps, dense, thick, curve):
    """One lock: (shade, alpha, height) at w x h, roots at row 0."""
    from PIL import Image, ImageDraw
    s = 3
    A = Image.new("L", (w * s, h * s), 0)
    S = Image.new("L", (w * s, h * s), 128)
    H = Image.new("L", (w * s, h * s), 0)
    da, ds, dh = ImageDraw.Draw(A), ImageDraw.Draw(S), ImageDraw.Draw(H)
    tips = np.sort(rng.uniform(0.5 - spread, 0.5 + spread, clumps))
    order = np.argsort(rng.random(strands))
    for i in order:
        x0 = rng.uniform(0.06, 0.94)
        t = tips[np.argmin(np.abs(tips - x0) + rng.uniform(0, 0.22, clumps))]
        x1 = t + rng.normal(0, 0.035)
        end = rng.uniform(0.62, 0.99) * (1.0 - 0.25 * abs(x1 - 0.5))
        bend = rng.normal(0, curve)
        start = rng.uniform(0.0, 0.16) if dense > 0 else 0.0
        lum = float(np.clip(rng.lognormal(math.log(104), 0.42), 40, 250))
        z = int(rng.uniform(70, 255))
        pts = []
        for k in range(9):
            q = k / 8.0
            x = x0 + (x1 - x0) * (q ** 0.8) + bend * math.sin(math.pi * q)
            pts.append((x * w * s, (start + q * (end - start)) * h * s))
        for k in range(8):
            q = k / 8.0
            wd = max(1, int(round(thick * s * (1.0 - 0.72 * q))))
            da.line((*pts[k], *pts[k + 1]), fill=255, width=wd)
            ds.line((*pts[k], *pts[k + 1]), fill=int(lum), width=wd)
            dh.line((*pts[k], *pts[k + 1]), fill=z, width=wd)
    def down(im):
        a = np.asarray(im, dtype=np.float32) / 255.0
        return a.reshape(h, s, w, s).mean(axis=(1, 3))
    a = down(A)
    cov = np.maximum(a, 1e-4)
    shade = np.where(a > 0.02, (down(S) - (128 / 255.0) * (1 - a)) / cov, 0.47)
    v = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    root = np.clip(1.0 - v / dense, 0.0, 1.0) if dense > 0 else 0.0 * v
    # closed at the roots, so no scalp shines between the rows of locks
    xs = np.abs(np.linspace(-1, 1, w, dtype=np.float32))[None, :]
    body = np.clip((1.0 - xs) / 0.6, 0, 1) * np.clip(root * 1.3, 0, 1)
    a = np.maximum(a, body * 0.35 * smooth(0.02, 0.14, v)) if dense > 0 else a
    return shade, a, down(H)


def strand_atlas(rgb, size=ATLAS, seed=31):
    """(rgba, normal) bottom-up: lower half = beard tufts (row 0..), upper half = hair locks."""
    from underworld_pipeline.characters import wardrobe_maps as MAPS
    rng = np.random.default_rng(seed)
    base = np.asarray(rgb, dtype=np.float32)
    lin = MAPS.to_linear(base[None, None, :])[0, 0]
    A = np.zeros((size, size), dtype=np.float32)
    S = np.full((size, size), 0.47, dtype=np.float32)
    H = np.zeros((size, size), dtype=np.float32)
    half = size // 2
    cw = size // LOCKS
    for c in range(LOCKS):
        sh, a, h = _lock(rng, cw, half, int(rng.integers(62, 84)), rng.uniform(0.34, 0.46), int(rng.integers(4, 8)),
                         0.26, 1.7, 0.05)
        S[half:, c * cw:(c + 1) * cw], A[half:, c * cw:(c + 1) * cw], H[half:, c * cw:(c + 1) * cw] = sh, a, h
    cw = size // TUFTS
    for c in range(TUFTS):
        sh, a, h = _lock(rng, cw, half, int(rng.integers(13, 19)), 0.46, 14, 0.0, 2.2, 0.07)
        S[:half, c * cw:(c + 1) * cw], A[:half, c * cw:(c + 1) * cw], H[:half, c * cw:(c + 1) * cw] = sh, a, h
    v = np.concatenate((np.linspace(0, 1, half), np.linspace(0, 1, half))).astype(np.float32)[:, None]
    tone = np.clip(S / 0.47, 0.30, 2.1) ** 1.7
    grad = np.concatenate((np.full((half, 1), 1.0), 0.50 + 0.70 * v[half:] ** 0.8), axis=0)
    col = lin[None, None, :] * (tone * grad)[..., None]
    warm = np.array([1.10, 1.0, 0.90], dtype=np.float32)
    col = col * (1 + (warm - 1) * np.clip(tone - 1, 0, 1)[..., None])
    rgba = np.dstack((MAPS.to_srgb(np.clip(col, 0, 1)), np.clip(A, 0, 1))).astype(np.float32)
    nrm = MAPS.normal_from_height(MAPS.box_blur(H[..., None], 1)[..., 0], 2.2)
    return rgba, nrm


# ------------------------------------------------------------------ cards


class _Cards:
    def __init__(self):
        self.v, self.f, self.uv, self.n = [], [], [], []

    def add(self, spine, sides, normals, u0, u1, v0, v1, taper):
        """One card along the points `spine`; `sides` half-width vectors, `normals` shading normals."""
        base = len(self.v)
        k = len(spine)
        for i in range(k):
            q = i / (k - 1)
            w = sides[i] * (1.0 - taper * q)
            self.v += [spine[i] - w, spine[i] + w]
            self.n += [normals[i], normals[i]]
        for i in range(k - 1):
            a = base + 2 * i
            self.f.append((a, a + 2, a + 3, a + 1))      # front side = away from the skin
            q0, q1 = i / (k - 1), (i + 1) / (k - 1)
            vv0, vv1 = v0 + (v1 - v0) * q0, v0 + (v1 - v0) * q1
            self.uv.append(((u0, vv0), (u0, vv1), (u1, vv1), (u1, vv0)))

    def mesh(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        lay = me.uv_layers.new(name="UVMap")
        i = 0
        for quad in self.uv:
            for uv in quad:
                lay.data[i].uv = uv
                i += 1
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.normals_split_custom_set_from_vertices([tuple(Vector(n).normalized()) for n in self.n])
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob["uw_allow_uv_overlap"] = True
        ob["uw_hair_cards"] = 1                 # LODs: generate.thin_cards
        ob.vertex_groups.new(name="Head").add(list(range(len(me.vertices))), 1.0, "REPLACE")
        return ob


def _spread(head, density, spacing, rng, pool):
    """Points at least spacing(P) apart (dart throwing), dense where `density` is high."""
    got = head.sample(pool, density, rng)
    if got is None:
        return []
    P, N, _, _ = got
    r = spacing(P)
    cell = float(r.max())
    grid, out = {}, []
    for i in range(len(P)):
        key = tuple((P[i] // cell).astype(int))
        ok = True
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    for j in grid.get((key[0] + dx, key[1] + dy, key[2] + dz), ()):
                        if np.linalg.norm(P[i] - P[j]) < min(r[i], r[j]):
                            ok = False
                            break
                    if not ok:
                        break
                if not ok:
                    break
            if not ok:
                break
        if ok:
            grid.setdefault(key, []).append(i)
            out.append(i)
    return [(P[i], N[i]) for i in out]


def _noise(P, scale, seed):
    """Smooth pseudo-noise -1..1 from a few sines; neighbours lean the same way, so locks form."""
    r = np.random.default_rng(seed)
    k = r.normal(0, 1, (6, 3)) / scale
    ph = r.uniform(0, 6.28, 6)
    return np.sin(P @ k.T + ph).sum(axis=-1) / 2.6


def build_crop(head, name, seed=42, top_len=0.027, spacing=0.0066, widen=1.0):
    """Textured crop: bent locks planted on the scalp, combed forward, shorter towards the fade."""
    rng = np.random.default_rng(seed)
    lm = head.lm

    def length(P):
        f = head.fade(P)
        up = smooth(lm["brow_z"] + 0.012, lm["brow_z"] + 0.055, P[:, 2])
        return (0.0060 + 0.0050 * smooth(0.75, 1.0, f)) * (1 - up) + top_len * up

    dens = lambda P: smooth(0.72, 0.95, head.fade(P)) * smooth(0.0004, 0.0024, head.hairline(P)) * (1 - head._ear(P))
    space = lambda P: spacing * (0.62 + 0.42 * length(P) / top_len)
    roots = _spread(head, dens, space, rng, 16000)
    cards = _Cards()
    tree = head.tree
    for P, N in roots:
        P1, N1 = P[None], N[None]
        L = float(length(P1)[0])
        up = L / top_len
        d = head.hair_dir(P1, N1)[0]
        yaw = 0.42 * float(_noise(P, 0.013, seed)) + rng.normal(0, 0.16)
        d = d * math.cos(yaw) + np.cross(N, d) * math.sin(yaw)
        edge = float(head.hairline(P1)[0])
        front = float(smooth(0.016, 0.002, edge)) * (1.0 if P[1] < -0.07 else 0.0)
        L *= rng.uniform(0.78, 1.18) * (1 - 0.35 * front)
        rise = (0.34 + 0.56 * up) * rng.uniform(0.75, 1.25) * (1 - 0.35 * front)          # radians at the root
        segs = 3 if up > 0.55 else 2
        width = widen * (0.0034 + 0.0026 * up) * rng.uniform(0.85, 1.2)
        roll = rng.normal(0, 0.10 + 0.20 * up)
        p = Vector(P) - Vector(N) * 0.0012
        n, t = Vector(N), Vector(d)
        spine, sides, normals = [], [], []
        for i in range(segs + 1):
            q = i / segs
            side = n.cross(t).normalized()
            across = side * math.cos(roll) + n * math.sin(roll)
            spine.append(p.copy())
            sides.append(across * width)
            normals.append((n * 0.86 + t * (0.30 * q) + across * 0.10).normalized())
            if i == segs:
                break
            e = rise * (1 - 1.45 * (q + 0.5 / segs))                                      # rises, then lies down
            p = p + (t * math.cos(e) + n * math.sin(e)) * (L / segs)
            loc, _, hit, _ = tree.find_nearest(p)
            if loc is not None:
                no = head.normal_at(loc, hit)
                h = (p - loc).dot(no)
                floor = 0.0012 + 0.0016 * up
                if h < floor:
                    p = p + no * (floor - h)
                if P[1] > -0.10 or loc.z > lm["brow_z"] + 0.030:
                    n = no
                t = (t - n * t.dot(n)).normalized()
        c = int(rng.integers(0, LOCKS))
        u0, u1 = (c + 0.03) / LOCKS, (c + 0.97) / LOCKS
        if rng.random() < 0.5:
            u0, u1 = u1, u0
        cards.add(spine, sides, normals, u0, u1, 0.502, 0.998, 0.18)
    ob = cards.mesh(name)
    print(f"[GROOM] crop: {len(roots)} locks, {2 * len(cards.f)} tris")
    return ob


def hair_mesh(mh, name, cfg, cache_dir, repo_root):
    """A modelled hairstyle from the MakeHuman packs. -> (object, asset)"""
    from underworld_pipeline.characters import wardrobe as W
    asset = W.find_asset(cache_dir, repo_root, cfg["asset"])
    ob, _ = mh.load_mhclo(asset["mhclo"], name, inherit_shapes=False)
    for p in ob.data.polygons:
        p.use_smooth = True
    if cfg.get("tris"):
        W.reduce_to(ob, int(cfg["tris"]))
    W.clean_mesh(ob)
    ob["uw_allow_uv_overlap"] = True
    print(f"[GROOM] {cfg['asset']} ({asset['license']}, {asset['author']}): {W.triangles(ob)} tris")
    return ob, asset


def hair_mesh_material(prefix, cfg, asset):
    """Its strand texture in the character's hair colour; the light/dark of the strands stays."""
    from underworld_pipeline.characters import pbr_textures as PBR
    from underworld_pipeline.characters import wardrobe_maps as MAPS
    size = int(cfg.get("texture_size", 1024))
    rgba = MAPS.load_rgba(asset["diffuse"], size)
    solid = rgba[..., 3] > 0.35
    rgb = MAPS.recolour(rgba[..., :3], solid, {"color": cfg["color_rgb"], "contrast": cfg.get("contrast", 1.2),
                                               "keep_hue": cfg.get("keep_hue", 0.0), "highlight": 2.2})
    rgb = MAPS.fill_outside(np.where(solid[..., None], rgb, 0.0), solid)
    lum = MAPS.to_linear(rgb) @ MAPS.LUMA
    rel = np.where(solid, lum / max(float(lum[solid].mean()), 1e-4), 1.0)
    nrm = MAPS.normal_from_height(rel - MAPS.box_blur(rel[..., None], 5)[..., 0] * 0.7, float(cfg.get("relief", 0.9)))
    clear = float((rgba[..., 3] < 0.9).mean()) > 0.02
    out = np.dstack((rgb, rgba[..., 3])).astype(np.float32) if clear else rgb
    return PBR.make_pbr_material(
        f"M_{prefix}_Hair", PBR.pack_np_image(f"T_{prefix}_Hair_D", out, file_format="PNG" if clear else "JPEG"),
        PBR.pack_np_image(f"T_{prefix}_Hair_N", nrm, non_color=True, file_format="JPEG", jpeg_quality=90),
        roughness=float(cfg.get("roughness", 0.5)), normal_strength=0.8,
        alpha_mode="HASHED" if clear else None, specular_ior=0.4)


def build_beard_cards(head, name, seed=101, spacing=0.0052, length_m=0.0052):
    """Small tufts all over the beard: depth and a soft outline in profile, the rest is painted."""
    rng = np.random.default_rng(seed)
    dens = lambda P: smooth(0.30, 0.75, head.beard(P))
    roots = _spread(head, dens, lambda P: np.full(len(P), spacing), rng, 7000)
    cards = _Cards()
    for P, N in roots:
        k = float(head.beard(P[None])[0])
        d = head.beard_dir(P[None], N[None], rng, 0.22)[0]
        L = length_m * (0.60 + 0.40 * k) * rng.uniform(0.8, 1.2)
        n, t = Vector(N), Vector(d)
        rise = rng.uniform(0.28, 0.52)
        roll = rng.normal(0, 0.35)
        side = n.cross(t).normalized()
        across = side * math.cos(roll) + n * math.sin(roll)
        p0 = Vector(P) - n * 0.0004
        p1 = p0 + (t * math.cos(rise) + n * math.sin(rise)) * L
        w = across * (0.0030 * rng.uniform(0.85, 1.2))
        nn = (n * 0.9 + t * 0.2).normalized()
        c = int(rng.integers(0, TUFTS))
        u0, u1 = (c + 0.03) / TUFTS, (c + 0.97) / TUFTS
        if rng.random() < 0.5:
            u0, u1 = u1, u0
        cards.add([p0, p1], [w, w], [nn, nn], u0, u1, 0.004, 0.496, 0.05)
    ob = cards.mesh(name)
    print(f"[GROOM] beard: {len(roots)} tufts, {2 * len(cards.f)} tris")
    return ob


def follow_shapes(ob, body_ob):
    """Copies the body's face shapes (jaw, visemes) to the cards: every tuft moves with its root as one piece."""
    keys = body_ob.data.shape_keys
    if not keys or len(keys.key_blocks) < 2:
        return 0
    from mathutils.kdtree import KDTree
    src = body_ob.data.vertices
    kd = KDTree(len(src))
    for i, v in enumerate(src):
        kd.insert(v.co, i)
    kd.balance()
    # vertices of one card share the root's nearest skin vertex
    parent = list(range(len(ob.data.vertices)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for e in ob.data.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[max(a, b)] = min(a, b)
    near = {}
    for v in ob.data.vertices:
        r = find(v.index)
        if r not in near:
            near[r] = kd.find(ob.data.vertices[r].co)[1]
    ob.shape_key_add(name="Basis", from_mix=False)
    base = keys.key_blocks[0]
    for kb in keys.key_blocks[1:]:
        sk = ob.shape_key_add(name=kb.name, from_mix=False)
        sk.value = 0.0
        for v in ob.data.vertices:
            i = near[find(v.index)]
            sk.data[v.index].co = v.co + (kb.data[i].co - base.data[i].co)
    return len(keys.key_blocks) - 1


TALK_SHAPES = ["browDownLeft", "browDownRight", "browInnerUp", "eyeBlinkLeft", "eyeBlinkRight", "jawOpen",
               "mouthFrownLeft", "mouthFrownRight", "mouthSmileLeft", "mouthSmileRight",
               "viseme_E", "viseme_FF", "viseme_O", "viseme_PP", "viseme_aa"]


def front_teeth(ob, half_width=0.027):
    """A talking mouth shows the outside of the front teeth and nothing else: drop the rest instead of
    decimating whole teeth into spikes."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    away = [f for f in bm.faces if f.normal.y > -0.12 or abs(f.calc_center_median().x) > half_width]
    bmesh.ops.delete(bm, geom=away, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    print(f"[GROOM] front teeth: {len(ob.data.polygons)} faces")


LIPS = "UW_keep_lips"


def keep_lips(ob, lm, radius=0.034):
    """Vertex group for the decimate modifier: 1 = may go, 0 = the mouth stays as it is."""
    vg = ob.vertex_groups.new(name=LIPS)
    for v in ob.data.vertices:
        near = v.co.y < -0.05 and math.hypot(v.co.x, (v.co.z - lm["mouth_z"]) * 1.25) < radius
        vg.add([v.index], 0.0 if near else 1.0, "REPLACE")
    return vg.name


def lift_off_face(body_ob):
    """The decimate modifier refuses meshes with shape keys: keep them on a hidden copy, clear them on the body."""
    ref = body_ob.copy()
    ref.data = body_ob.data.copy()
    ref.name = "FACE_REF"
    body_ob.shape_key_clear()
    return ref


def put_back_face(body_ob, ref):
    """Reads every shape off the full-resolution head at the point each remaining vertex sits on. A vertex takes its
    movement only from skin that faces the same way, so the lower lip never follows the upper one. -> shape names"""
    from mathutils.bvhtree import BVHTree
    from mathutils.interpolate import poly_3d_calc
    keys = ref.data.shape_keys.key_blocks
    base = [k.co.copy() for k in keys[0].data]
    polys = [tuple(p.vertices) for p in ref.data.polygons]
    tree = BVHTree.FromPolygons(base, polys)
    where = []
    for v in body_ob.data.vertices:
        best = None
        for co, n, i, d in tree.find_nearest_range(v.co, 0.012):
            score = d + 0.010 * max(0.0, 0.7 - n.dot(v.normal))
            if best is None or score < best[0]:
                best = (score, co, i)
        if best is None:
            where.append(None)
            continue
        idx = polys[best[2]]
        where.append((idx, poly_3d_calc([base[i] for i in idx], best[1])))
    body_ob.shape_key_add(name="Basis", from_mix=False)
    done = []
    for kb in keys[1:]:
        delta = [k.co - b for k, b in zip(kb.data, base)]
        sk = body_ob.shape_key_add(name=kb.name, from_mix=False)
        sk.value = 0.0
        for v, w in zip(body_ob.data.vertices, where):
            if w is not None:
                d = Vector((0.0, 0.0, 0.0))
                for i, f in zip(*w):
                    d += delta[i] * f
                if d.length > 5e-5:
                    sk.data[v.index].co = v.co + d
        done.append(kb.name)
    mesh = ref.data
    bpy.data.objects.remove(ref)
    bpy.data.meshes.remove(mesh)
    return done


# ------------------------------------------------------------------ skin


def skin_maps(head, cache_dir, cfg, size=2048):
    """Photo skin (CC0), graded to the character, with painted hairs. -> dict(D, N, ORM), sRGB / 0..1, bottom-up."""
    import os
    from underworld_pipeline.characters import wardrobe_maps as MAPS
    from underworld_pipeline.characters import uv_raster as UVR
    ph = cfg["photo"]
    rgb = MAPS.load_rgba(os.path.join(cache_dir, ph["diffuse"]), size)[..., :3]
    lin = MAPS.to_linear(rgb)
    lm = head.lm
    fields = {
        "face": lambda P, N: ((P[:, 1] < -0.09) & (np.abs(P[:, 0]) < 0.06) & (P[:, 2] > lm["mouth_z"] + 0.02)
                              & (P[:, 2] < lm["brow_z"] + 0.03)).astype(np.float32),
        "scalp": lambda P, N: head.scalp(P), "beard": lambda P, N: head.beard(P),
        "cover": lambda P, N: smooth(0.50, 0.92, head.fade(P)) * smooth(0.001, 0.006, head.hairline(P)),
        "x": lambda P, N: P[:, 0], "y": lambda P, N: P[:, 1], "z": lambda P, N: P[:, 2],
    }
    F = surface_maps(head, size, fields)
    face = F["face"] > 0.5
    # single strong pores and spots, without the photo's big lights and shadows
    low = np.dstack([MAPS.box_blur(lin[..., c:c + 1], 24)[..., 0] for c in range(3)])
    tone = lin[face]
    if ph.get("grade_from") == "skin":
        # the front of the head also holds the inside of the mouth and the eye sockets (red): bright half only
        lum = tone @ MAPS.LUMA
        red = tone[:, 0] / np.maximum(tone[:, 1], 1e-3)
        tone = tone[(lum > np.percentile(lum, 45)) & (red < np.percentile(red, 60))]
    ref = np.maximum(np.median(tone, axis=0), 1e-3)
    detail = np.clip(lin / np.maximum(low, 1e-4), 0.3, 2.5) ** float(ph.get("detail", 1.5))
    even = float(ph.get("even", 0.35))
    flat = low * (1 - even) + ref[None, None, :] * even
    out = flat * detail
    want = MAPS.to_linear(np.array(ph["target_rgb"], dtype=np.float32)[None, None, :])[0, 0]
    out = out * (want / ref)[None, None, :]
    # blood under thin skin: nose, cheeks, ears, around the eyes a little darker
    X, Y, Z = F["x"], F["y"], F["z"]
    on = F["_mask"] & (Y < -0.03)
    A = np.abs(X)
    nose = np.exp(-(((Z - lm["nose_tip"][2]) / 0.014) ** 2 + (X / 0.017) ** 2)) * on
    cheek = np.exp(-(((A - 0.043) / 0.021) ** 2 + ((Z - (lm["eye_z"] - 0.032)) / 0.019) ** 2)) * on
    red = np.clip(nose * 0.8 + cheek * 0.55, 0, 1)[..., None] * float(ph.get("flush", 0.5))
    out = out * (1 + red * np.array([0.10, -0.10, -0.14], dtype=np.float32))
    # painted hairs
    h = paint_hairs(head, size, int(cfg.get("seed", 77)), float(cfg.get("beard_density", 1.0)),
                    float(cfg.get("fade_density", 1.0)))
    hair = MAPS.to_linear(np.array(cfg["hair_color_rgb"], dtype=np.float32)[None, None, :])[0, 0]
    dens = np.clip(np.maximum(F["scalp"], F["beard"]), 0, 1)
    shadow = np.clip(0.50 * dens * h["root"] + 1.05 * F["scalp"] ** 0.8 + 0.22 * F["beard"], 0, 0.85)[..., None]
    tint = np.array([0.40, 0.42, 0.46], dtype=np.float32)
    out = out * (1 - shadow) + out * tint * shadow
    cover = np.clip(F["cover"], 0, 1)[..., None] * {"buzz": 0.62, "cover": 0.86, "bald": 0.0}.get(head.style, 0.93)
    k = np.clip(h["hair"], 0, 1)[..., None] * 0.88
    # grey beards are white and dark hairs side by side; one even grey looks like paint on the chin
    grey = float(np.clip((max(cfg["hair_color_rgb"]) - 0.30) / 0.10, 0, 1)) * F["beard"][..., None]
    mix = np.clip(0.5 + (h["tone"][..., None] - 0.5) * 1.8, 0, 1)
    out = out * (1 - k) + hair * (1 - grey + grey * (0.10 + 2.3 * mix)) * k
    out = out * (1 - cover) + hair * 0.75 * cover
    # scars of the character sheet: a bright, thin line through the brow
    scar = np.zeros((size, size), dtype=np.float32)
    sc = cfg.get("eyebrow_scar")
    if sc:
        a = math.radians(float(sc.get("angle_deg", 64.0)))
        for s in (1, -1):
            dx, dz = X * s - float(sc["x_m"]), Z - (lm["brow_z"] + float(sc["z_offset_m"]))
            along, across = dx * math.cos(a) + dz * math.sin(a), -dx * math.sin(a) + dz * math.cos(a)
            m = np.exp(-(across / float(sc["width_m"])) ** 2) * np.clip(1 - (np.abs(along) / (float(sc["length_m"]) / 2)) ** 4, 0, 1)
            scar = np.maximum(scar, m * (X * s > 0) * (Y < lm["head_center"][1] - 0.03) * F["_mask"])
        c = want * np.array([1.35, 1.25, 1.22], dtype=np.float32)
        out = out * (1 - 0.7 * scar[..., None]) + c * 0.7 * scar[..., None]
    on_head = F["_mask"]
    grown, _ = UVR.grow(np.where(on_head[..., None], out, 0), on_head, 10)
    rest = np.abs(grown).sum(axis=2) > 0
    out = np.where((rest & ~head.used(size))[..., None] | on_head[..., None], grown, out)
    out = np.where((head.used(size) | rest)[..., None], out, want)
    D = MAPS.to_srgb(np.clip(out, 0, 1))
    # relief: photo normal map plus own pores and hairs
    nrm = MAPS.load_rgba(os.path.join(cache_dir, ph["normal"]), size)[..., :3]
    nrm = MAPS.scale_normal(nrm, float(ph.get("normal_scale", 1.1)))
    rng = np.random.default_rng(int(cfg.get("seed", 77)) + 5)
    pores = MAPS.box_blur(rng.standard_normal((size, size, 1)).astype(np.float32), 1)[..., 0]
    pores = np.minimum(pores, 0.0) * (1 - 0.8 * dens)
    nrm = MAPS.add_normals(nrm, MAPS.normal_from_height(pores, float(ph.get("pores", 0.30))))
    nrm = MAPS.add_normals(nrm, MAPS.normal_from_height(h["hair"], 0.9))
    if sc:
        nrm = MAPS.add_normals(nrm, MAPS.normal_from_height(scar, 1.2))
    spec = MAPS.load_rgba(os.path.join(cache_dir, ph["spec"]), size)[..., 0] if ph.get("spec") else np.full((size, size), 0.45)
    sref = float(np.median(spec[face]))
    rough = float(ph.get("roughness", 0.56)) - 0.45 * np.clip(spec - sref, -0.4, 0.4)
    oily = np.clip(nose + np.exp(-(((Z - (lm["brow_z"] + 0.02)) / 0.016) ** 2 + (X / 0.030) ** 2)) * on, 0, 1)
    rough = rough - 0.09 * oily + 0.22 * np.maximum(shadow[..., 0], k[..., 0])
    lips = np.clip(1.2 - np.sqrt((A / 0.026) ** 2 + ((Z - lm["mouth_z"]) / 0.0105) ** 2), 0, 1) * (Y < -0.11) * F["_mask"]
    rough = rough - 0.10 * np.clip(lips * 3, 0, 1)
    ao = 1.0 - 0.45 * cover[..., 0]
    ORM = np.dstack((ao, np.clip(rough, 0.24, 0.92), np.zeros_like(rough))).astype(np.float32)
    return {"D": D.astype(np.float32), "N": nrm.astype(np.float32), "ORM": ORM}


# ------------------------------------------------------------------ eyes

EYE_SPAN = math.radians(72.0)          # the map covers the eyeball this far from the pupil


def frame_eyes(eyes_ob):
    """Both eyeballs share one map: the pupil in the middle, the angle from it is the radius."""
    me = eyes_ob.data
    uv = me.uv_layers[0].data
    eyes_ob["uw_allow_uv_overlap"] = True
    for s in (1, -1):
        vs = [v for v in me.vertices if v.co.x * s > 0]
        lo = Vector([min(v.co[k] for v in vs) for k in range(3)])
        hi = Vector([max(v.co[k] for v in vs) for k in range(3)])
        r = (hi.x - lo.x) / 2
        c = Vector(((lo.x + hi.x) / 2, lo.y + r, (lo.z + hi.z) / 2))
        at = {}
        for v in vs:
            d = (v.co - c).normalized()
            q = min(math.acos(max(-1.0, min(1.0, -d.y))) / EYE_SPAN, 1.0) * 0.49
            f = math.hypot(d.x, d.z)
            at[v.index] = (0.5 + q * d.x * s / f, 0.5 + q * d.z / f) if f > 1e-6 else (0.5, 0.5)
        for lp in me.loops:
            if lp.vertex_index in at:
                uv[lp.index].uv = at[lp.vertex_index]


def eye_map(iris_rgb=(0.36, 0.21, 0.115), size=512, seed=5):
    """Own painted eye: fibrous iris with a dark rim, soft pupil, warm sclera with fine veins (sRGB)."""
    from PIL import Image, ImageDraw
    from underworld_pipeline.characters import wardrobe_maps as MAPS
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    x, y = (x + 0.5) / size - 0.5, (y + 0.5) / size - 0.5
    r = np.hypot(x, y) / 0.49 * math.degrees(EYE_SPAN)                    # degrees from the pupil
    a = np.arctan2(y, x)
    iris, pupil = 25.5, 8.8
    fib = np.zeros_like(r)
    for k in range(7):
        n = int(rng.integers(24, 110))
        fib += np.sin(a * n + rng.uniform(0, 6.28) + 0.5 * np.sin(r * 0.5 + k)) * rng.uniform(0.4, 1.0)
    fib /= 3.0
    q = np.clip((r - pupil) / (iris - pupil), 0, 1)
    base = MAPS.to_linear(np.array(iris_rgb, dtype=np.float32)[None, None, :])[0, 0]
    light = 0.75 + 0.75 * np.exp(-((q - 0.30) / 0.22) ** 2) + 0.28 * fib * (1 - q * 0.4)
    light *= 1 - 0.82 * smooth(0.78, 1.0, q)
    ic = base[None, None] * light[..., None]
    ic = ic * (1 + np.array([0.22, 0.05, -0.12], dtype=np.float32) * np.exp(-(q / 0.25) ** 2)[..., None])
    ic *= smooth(pupil - 0.8, pupil + 1.0, r)[..., None]
    sc = np.tile(np.array([0.60, 0.555, 0.52], dtype=np.float32), (size, size, 1))
    edge = smooth(34, 66, r)[..., None]
    sc = sc * (1 - edge * np.array([0.22, 0.42, 0.44], dtype=np.float32))
    im = Image.new("L", (size, size), 0)
    dr = ImageDraw.Draw(im)
    for _ in range(46):
        ang, rad = rng.uniform(0, 6.28), 0.49 * rng.uniform(0.75, 1.0)
        p = [(rad * math.cos(ang), rad * math.sin(ang))]
        for _s in range(int(rng.integers(5, 11))):
            ang += rng.normal(0, 0.05)
            rad -= rng.uniform(0.008, 0.022)
            p.append((rad * math.cos(ang), rad * math.sin(ang)))
        dr.line([((u + .5) * size, (v + .5) * size) for u, v in p], fill=int(rng.uniform(40, 130)), width=1)
    vein = MAPS.box_blur(np.asarray(im, dtype=np.float32)[..., None] / 255.0, 1)
    sc = sc * (1 - vein * np.array([0.15, 0.75, 0.75], dtype=np.float32))
    k = smooth(iris + 1.0, iris - 1.0, r)[..., None]
    return MAPS.to_srgb(np.clip(sc * (1 - k) + ic * k, 0, 1))


# ------------------------------------------------------------------ materials


def skin_material(head, cache_dir, prefix, cfg):
    from underworld_pipeline.characters import pbr_textures as PBR
    m = skin_maps(head, cache_dir, cfg, int(cfg.get("texture_size", 2048)))
    return PBR.make_pbr_material(
        f"M_{prefix}_Skin",
        PBR.pack_np_image(f"T_{prefix}_Skin_D", m["D"], file_format="JPEG", jpeg_quality=94),
        PBR.pack_np_image(f"T_{prefix}_Skin_N", m["N"], non_color=True, file_format="JPEG", jpeg_quality=94),
        PBR.pack_np_image(f"T_{prefix}_Skin_ORM", m["ORM"], non_color=True, file_format="JPEG", jpeg_quality=90),
        sss_weight=float(cfg.get("sss_weight", 0.12)), sss_scale=float(cfg.get("sss_scale", 0.008)))


def hair_material(prefix, cfg, part="Hair"):
    from underworld_pipeline.characters import pbr_textures as PBR
    rgba, nrm = strand_atlas(cfg["color_rgb"], int(cfg.get("atlas_size", ATLAS)))
    return PBR.make_pbr_material(
        f"M_{prefix}_{part}", PBR.pack_np_image(f"T_{prefix}_{part}_D", rgba, file_format="PNG"),
        PBR.pack_np_image(f"T_{prefix}_{part}_N", nrm, non_color=True),
        roughness=float(cfg.get("roughness", 0.55)), normal_strength=0.8, alpha_mode="HASHED", specular_ior=0.4)


def eye_material(prefix, iris_rgb):
    from underworld_pipeline.characters import pbr_textures as PBR
    return PBR.make_pbr_material(
        f"M_{prefix}_Eyes", PBR.pack_np_image(f"T_{prefix}_Eyes_D", eye_map(tuple(iris_rgb)), file_format="JPEG", jpeg_quality=94),
        roughness=0.12, coat_weight=0.5, coat_roughness=0.03)
