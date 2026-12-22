"""Rasterise per-corner mesh data into UV space (numpy only, T-LOOK-08).

Rows are bottom-up like Blender images: row 0 is V = 0. A garment's fine mesh and its game mesh share
one UV layout, so fold normals, cavities and seam distances can be drawn straight into the texture
without a ray-cast bake (no cage, no grazing hits, same result on every machine).
"""
import numpy as np


def raster(tri_uv, tri_attr, size):
    """tri_uv [T,3,2] in 0..1, tri_attr [T,3,C] -> (image [size,size,C] float32, mask bool)."""
    tri_uv = np.asarray(tri_uv, np.float64) * size - 0.5
    tri_attr = np.asarray(tri_attr, np.float32)
    out = np.zeros((size, size, tri_attr.shape[2]), np.float32)
    mask = np.zeros((size, size), bool)
    lo = np.clip(np.floor(tri_uv.min(1)).astype(int), 0, size - 1)
    hi = np.clip(np.ceil(tri_uv.max(1)).astype(int), 0, size - 1)
    a, b, c = tri_uv[:, 0], tri_uv[:, 1], tri_uv[:, 2]
    det = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (c[:, 0] - a[:, 0]) * (b[:, 1] - a[:, 1])
    eps = -1e-3
    for t in np.nonzero(np.abs(det) > 1e-9)[0]:
        x = np.arange(lo[t, 0], hi[t, 0] + 1)
        y = np.arange(lo[t, 1], hi[t, 1] + 1)[:, None]
        w1 = ((x - a[t, 0]) * (c[t, 1] - a[t, 1]) - (c[t, 0] - a[t, 0]) * (y - a[t, 1])) / det[t]
        w2 = ((b[t, 0] - a[t, 0]) * (y - a[t, 1]) - (x - a[t, 0]) * (b[t, 1] - a[t, 1])) / det[t]
        w0 = 1.0 - w1 - w2
        inside = (w0 >= eps) & (w1 >= eps) & (w2 >= eps)
        if not inside.any():
            continue
        val = w0[..., None] * tri_attr[t, 0] + w1[..., None] * tri_attr[t, 1] + w2[..., None] * tri_attr[t, 2]
        out[lo[t, 1]:hi[t, 1] + 1, lo[t, 0]:hi[t, 0] + 1][inside] = val[inside]
        mask[lo[t, 1]:hi[t, 1] + 1, lo[t, 0]:hi[t, 0] + 1][inside] = True
    return out, mask


def grow(img, mask, pixels):
    """Extend the islands outwards so mip levels never mix in the empty background."""
    img, mask = img.copy(), mask.copy()
    for _ in range(pixels):
        acc = np.zeros_like(img)
        n = np.zeros(mask.shape, np.float32)
        for ax, d in ((0, 1), (0, -1), (1, 1), (1, -1)):
            m = np.roll(mask, d, ax)
            acc += np.roll(img, d, ax) * m[..., None]
            n += m
        new = (~mask) & (n > 0)
        img[new] = acc[new] / n[new][:, None]
        mask |= new
    return img, mask


def border_distance(mask, limit):
    """Pixels from every covered texel to the nearest island border (chamfer, capped at `limit`)."""
    d = np.where(mask, np.float32(limit), np.float32(0))
    for i in range(int(limit)):
        best = d
        for ax, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
            best = np.minimum(best, np.roll(d, s, ax) + 1.0)
        if i % 2:
            for s0, s1 in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
                best = np.minimum(best, np.roll(np.roll(d, s0, 0), s1, 1) + 1.4142)
        d = np.where(mask, best, 0)
    return d
