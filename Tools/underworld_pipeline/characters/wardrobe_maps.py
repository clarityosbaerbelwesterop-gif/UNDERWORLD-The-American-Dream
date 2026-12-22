"""Texture half of the wardrobe (T-LOOK-08 / T-CHAR-02): numpy + Pillow only, no bpy.

A garment from the MakeHuman packs brings a photo-grade diffuse map and usually a normal map. This
module turns them into the maps the game ships: recoloured albedo, OpenGL normal, ORM. Everything
is bottom-up (row 0 = v 0), the layout pbr_textures.pack_np_image expects; colours are sRGB-encoded.

A map is only ever judged on the texels the mesh uses (uv_mask): the packs fill the rest with a
bright key colour, which would poison every average and bleed into the seams of the mip levels.
"""
import numpy as np

LUMA = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)


class WardrobeError(RuntimeError):
    """A garment cannot be built as specified. Never replaced by a grey stand-in."""


def to_linear(c):
    c = np.asarray(c, dtype=np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((np.maximum(c, 0.0) + 0.055) / 1.055) ** 2.4).astype(np.float32)


def to_srgb(c):
    c = np.clip(np.asarray(c, dtype=np.float32), 0.0, None)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055).astype(np.float32)


def load_rgba(path, size):
    from PIL import Image
    with Image.open(path) as im:
        im = im.convert("RGBA")
        if im.size != (size, size):
            im = im.resize((size, size), Image.Resampling.LANCZOS)
        return (np.asarray(im, dtype=np.float32) / 255.0)[::-1].copy()


def uv_mask(polys, size):
    """Texels covered by the UV polygons ([[(u, v), ...], ...]) as a bottom-up bool array."""
    from PIL import Image, ImageDraw
    im = Image.new("1", (size, size), 0)
    dr = ImageDraw.Draw(im)
    for p in polys:
        dr.polygon([(u * size, (1.0 - v) * size) for u, v in p], fill=1, outline=1)
    m = np.asarray(im, dtype=bool)[::-1].copy()
    if not m.any():
        raise WardrobeError("the garment has no UV area")
    return m


def box_blur(a, r):
    """Separable box blur with clamped borders (integral image), any channel count."""
    if r < 1:
        return a
    a = a.astype(np.float32)
    for ax in (0, 1):
        pad = [(0, 0)] * a.ndim
        pad[ax] = (r + 1, r)
        c = np.cumsum(np.pad(a, pad, mode="edge"), axis=ax, dtype=np.float64)
        n = a.shape[ax]
        hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=ax)
        lo = np.take(c, np.arange(0, n), axis=ax)
        a = ((hi - lo) / (2 * r + 1)).astype(np.float32)
    return a


def fill_outside(a, mask, rounds=6):
    """Extend the used texels into the unused ones (seam padding for the mip chain)."""
    out = a.copy()
    known = mask.astype(np.float32)
    r = 1
    for _ in range(rounds):
        k = box_blur(known[..., None], r)
        v = box_blur(out * known[..., None], r)
        grow = (known < 0.5) & (k[..., 0] > 1e-4)
        out[grow] = (v / np.maximum(k, 1e-6))[grow]
        known[grow] = 1.0
        r *= 2
    rest = known < 0.5
    if rest.any():
        out[rest] = a[mask].mean(axis=0)
    return out


def boxes_mask(boxes, size):
    """[[u0, v0, u1, v1], ...] in image coordinates (v measured from the TOP, as a picture viewer shows)."""
    m = np.zeros((size, size), dtype=bool)
    for u0, v0, u1, v1 in boxes:
        m[int((1 - v1) * size):int(np.ceil((1 - v0) * size)), int(u0 * size):int(np.ceil(u1 * size))] = True
    return m


def paint_out(rgb, normal, boxes, mask, seed=7):
    """Remove prints (labels, lettering): smooth fill from the cloth around the box plus its own grain."""
    if not boxes:
        return rgb, normal
    size = rgb.shape[0]
    hole = boxes_mask(boxes, size)
    keep = mask & ~hole
    base = fill_outside(np.where(keep[..., None], rgb, 0.0), keep, rounds=9)
    grain = rgb - box_blur(rgb, 2)
    src = keep & boxes_mask([[max(0, b[0] - .05), max(0, b[1] - .05), min(1, b[2] + .05), min(1, b[3] + .05)]
                             for b in boxes], size)
    rng = np.random.default_rng(seed)
    pool = grain[src] if src.any() else grain[keep]
    noise = pool[rng.integers(0, len(pool), size=int(hole.sum()))]
    out = rgb.copy()
    out[hole] = np.clip(base[hole] + 0.7 * noise, 0, 1)
    if normal is not None:
        normal = normal.copy()
        normal[hole] = [0.5, 0.5, 1.0]
    return out, normal


def recolour(rgb, mask, cfg):
    """Give the cloth a new colour and keep its folds, seams and wear.

    color      sRGB mean of the result (the anchor; without it the colour stays)
    keep_hue   0..1 how much of the original hue variation survives (1 = only brightness is matched)
    contrast   exponent on the light/dark detail (1 = as photographed)
    highlight  soft ceiling of the detail (keeps worn spots from glowing)
    """
    lin = to_linear(rgb)
    lum = lin @ LUMA
    mean = float(lum[mask].mean())
    if mean < 1e-4:
        raise WardrobeError("black source texture")
    if "color" not in cfg:
        return rgb
    target = to_linear(np.array(cfg["color"], dtype=np.float32))
    t_lum = float(target @ LUMA)
    detail = (np.maximum(lum, 1e-5) / mean) ** float(cfg.get("contrast", 1.0))
    top = float(cfg.get("highlight", 2.6))
    detail = np.where(detail > 1.0, 1.0 + (top - 1.0) * (1.0 - np.exp(-(detail - 1.0) / (top - 1.0))), detail)
    detail /= max(float(detail[mask].mean()), 1e-4)
    flat = detail[..., None] * target
    hue = lin / np.maximum(lum, 1e-4)[..., None]                 # chromaticity of every texel
    own = detail[..., None] * t_lum * np.clip(hue, 0.0, 3.0)
    k = float(cfg.get("keep_hue", 0.0))
    return np.clip(to_srgb((1.0 - k) * flat + k * own), 0.0, 1.0)


def normal_from_height(h, strength):
    """OpenGL tangent normal (+Y = +V) of a height map in texel units."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    n = np.dstack((-dx, -dy, np.ones_like(h)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return (n * 0.5 + 0.5).astype(np.float32)


def scale_normal(n, k):
    v = n[..., :3] * 2.0 - 1.0
    v[..., :2] *= k
    v[..., 2] = np.maximum(v[..., 2], 0.05)
    v /= np.linalg.norm(v, axis=2, keepdims=True)
    return (v * 0.5 + 0.5).astype(np.float32)


def add_normals(a, b):
    """Detail b on top of a (UDN blend, both 0..1)."""
    va, vb = a * 2.0 - 1.0, b * 2.0 - 1.0
    v = np.dstack((va[..., 0] + vb[..., 0], va[..., 1] + vb[..., 1], va[..., 2]))
    v /= np.linalg.norm(v, axis=2, keepdims=True)
    return (v * 0.5 + 0.5).astype(np.float32)


def knit(size, period_px, seed=3):
    """Fine jersey/weave height field: two crossed thread directions with uneven tension."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    w = 2 * np.pi / max(period_px, 2.0)
    sway = box_blur(rng.standard_normal((size, size)).astype(np.float32), 9) * 5.0
    return (0.5 * np.sin(x * w + sway) * np.sin(y * w * 0.72 + sway)
            + 0.25 * box_blur(rng.standard_normal((size, size)).astype(np.float32), 1)).astype(np.float32)


def orm(rgb, mask, roughness, spread=0.10, metal_boxes=(), ao=None):
    """Occlusion / roughness / metallic. Worn, brighter cloth is a little smoother, dark folds are rougher."""
    lum = to_linear(rgb) @ LUMA
    rel = np.clip(lum / max(float(lum[mask].mean()), 1e-4), 0.0, 2.0) - 1.0
    r = np.clip(roughness - spread * rel, 0.12, 1.0)
    m = np.zeros_like(r)
    if len(metal_boxes):
        hit = boxes_mask(metal_boxes, rgb.shape[0]) & mask
        r = np.where(hit, 0.38, r)
        m = np.where(hit, 0.9, m)
    a = np.ones_like(r) if ao is None else np.clip(ao, 0.0, 1.0)
    return np.dstack((a, r, m)).astype(np.float32)


def garment_maps(source, polys, cfg):
    """source = {"diffuse": path, "normal": path|None, "bump": path|None} -> dict(D, N, R(lambda ao -> ORM), mask)."""
    size = int(cfg.get("texture_size", 1024))
    if not source.get("diffuse"):
        raise WardrobeError("garment without a diffuse map")
    rgba = load_rgba(source["diffuse"], size)
    mask = uv_mask(polys, size)
    rgb = rgba[..., :3]
    normal = load_rgba(source["normal"], size)[..., :3] if source.get("normal") else None
    rgb, normal = paint_out(rgb, normal, cfg.get("paint_out", []), mask)
    for zone in cfg.get("zones", []):
        zm = mask & boxes_mask([zone["box"]], size)
        if not zm.any():
            raise WardrobeError(f"colour zone {zone['box']} hits no part of the garment")
        rgb = np.where(zm[..., None], recolour(rgb, zm, zone), rgb)
    zoned = boxes_mask([z["box"] for z in cfg.get("zones", [])], size)
    rest = mask & ~zoned
    if rest.any():
        rgb = np.where(rest[..., None], recolour(rgb, rest, cfg), rgb)
    if normal is None:
        lum = to_linear(rgb) @ LUMA
        rel = lum / max(float(lum[mask].mean()), 1e-4)
        rel = np.where(mask, rel, 1.0)
        normal = normal_from_height(rel - box_blur(rel[..., None], 6)[..., 0] * 0.6, float(cfg.get("relief", 1.6)))
    normal = scale_normal(normal, float(cfg.get("normal_scale", 1.0)))
    if cfg.get("weave_mm"):
        # px per metre is unknown here; the caller passes the texel density measured on the mesh
        px = max(2.2, float(cfg["weave_mm"]) * 0.001 * float(cfg.get("_px_per_m", 700.0)))
        normal = add_normals(normal, normal_from_height(knit(size, px), float(cfg.get("weave_strength", 0.35))))
    rgb = fill_outside(np.where(mask[..., None], rgb, 0.0), mask)
    normal = np.where(mask[..., None], normal, np.array([0.5, 0.5, 1.0], dtype=np.float32))
    return {"D": rgb, "N": normal, "mask": mask, "alpha": rgba[..., 3]}
