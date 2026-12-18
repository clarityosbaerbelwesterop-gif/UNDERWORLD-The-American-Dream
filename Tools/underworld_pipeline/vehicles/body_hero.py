"""Hero car body (T-VEH-04): denser surfaces, wheel wells, flush doors, real light units.

The profile cars (profiles.py) were lofted from 9 stations x 8 points with slab doors stuck on
the flanks: lumpy panels, wheels sitting in front of a flat side, doors reading as white planks.
This module keeps the profile DATA (stations, greenhouse, doors, wheels) and the vehicle contract,
and only replaces how the shell is built:
  * stations Catmull-Rom interpolated (x4) and a 16-point section (rocker, flank, shoulder,
    belt line, roof edge) -> smooth surfacing after one subdivision
  * wheel wells: section points inside the arch circle are pulled in behind the tyre
  * doors: a skin sampled from the body surface itself (+4 mm), 28 mm thick, so the panel sits
    flush and only the shut lines read
  * light units / grille / plates / mirrors / exhaust / rubbing strips as separate trim geometry
"""
import math

from . import build_vehicle as BV


def _cr(p0, p1, p2, p3, t):
    t2, t3 = t * t, t * t * t
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)


def dense_stations(st, sub=4):
    """(y, wb, wt, zb, zt) stations -> Catmull-Rom interpolated list (ends clamped)."""
    out = []
    n = len(st)
    for i in range(n - 1):
        p0, p1, p2, p3 = st[max(i - 1, 0)], st[i], st[i + 1], st[min(i + 2, n - 1)]
        for k in range(sub):
            t = k / sub
            out.append(tuple(_cr(p0[j], p1[j], p2[j], p3[j], t) for j in range(5)))
    out.append(tuple(st[-1]))
    return out


def section(y, wb, wt, zb, zt):
    """16 points around the section, left bottom -> left side -> roof -> right side -> bottom."""
    zm = 0.5 * (zb + zt)
    left = [(-wb * 0.80, zb), (-wb * 0.965, zb + 0.045), (-wb, zb + 0.12), (-wb * 1.0, zm - 0.04),
            (-wt, zm + 0.07), (-wt * 0.985, zt - 0.05), (-wt * 0.945, zt - 0.006), (-wt * 0.55, zt + 0.012)]
    right = [(-x, z) for (x, z) in reversed(left)]
    return [(x, y, z) for (x, z) in left + right]


TOP_SPANS = (6, 7, 8)      # roof-edge -> centre -> roof-edge faces (removed over the open cabin)


def wheel_wells(rings, wheels, inner_x, clearance=0.06):
    """rings: [[(x, y, z) x16]]; wheels: [(y, z, r)]. Pull section points inside each arch behind the tyre."""
    out = []
    for ring in rings:
        new = []
        for (x, y, z) in ring:
            for (wy, wz, r) in wheels:
                R = r + clearance
                dy, dz = y - wy, z - wz
                if dy * dy + dz * dz < (R * 1.08) ** 2 and z < wz + R:
                    # smooth lip: full pull inside R, blend over the last 8 %
                    d = math.sqrt(dy * dy + dz * dz)
                    f = 1.0 if d < R else max(0.0, 1.0 - (d - R) / (R * 0.08))
                    tx = math.copysign(min(abs(x), inner_x), x)
                    x = x + (tx - x) * f
            new.append((x, y, z))
        out.append(new)
    return out


def body_faces(bm, rings, skip_top):
    """Quad faces between consecutive rings + end caps. skip_top(k) -> drop the roof spans."""
    vr = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for k in range(len(vr) - 1):
        r0, r1 = vr[k], vr[k + 1]
        drop = skip_top(rings[k][0][1], rings[k + 1][0][1])
        for i in range(n):
            if drop and i in TOP_SPANS:
                continue
            j = (i + 1) % n
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
    bm.faces.new(vr[0][::-1])
    bm.faces.new(vr[-1])
    # the roof-centre points over the open cabin lost all their faces: no loose vertices (validator)
    import bmesh as _bm
    _bm.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    return vr


def side_x(rings, y, z, sx):
    """|x| of the body flank at (y, z) on side sx (linear in y between rings, in z along the side)."""
    ys = [r[0][1] for r in rings]
    k = max(0, min(len(rings) - 2, next((i for i in range(len(ys) - 1) if ys[i] <= y <= ys[i + 1]), 0)))
    t = 0.0 if ys[k + 1] == ys[k] else (y - ys[k]) / (ys[k + 1] - ys[k])

    def at(ring):
        pts = [p for p in ring if (p[0] < 0) == (sx < 0)]
        pts = sorted(pts, key=lambda p: p[2])
        if z <= pts[0][2]:
            return abs(pts[0][0])
        for a, b in zip(pts, pts[1:]):
            if a[2] <= z <= b[2]:
                u = (z - a[2]) / max(b[2] - a[2], 1e-6)
                return abs(a[0] + (b[0] - a[0]) * u)
        return abs(pts[-1][0])
    return at(rings[k]) * (1 - t) + at(rings[k + 1]) * t


def door_skin(bm, rings, sx, y0, y1, z0, z1, ny=10, nz=7, offset=0.004, thick=0.028, gap=0.004):
    """Closed door panel that follows the body flank (outer skin + inner skin + edges)."""
    ya, yb = min(y0, y1) + gap, max(y0, y1) - gap
    za, zb = z0 + gap, z1 - gap
    outer, inner = [], []
    for i in range(ny + 1):
        y = ya + (yb - ya) * i / ny
        ro, ri = [], []
        for j in range(nz + 1):
            z = za + (zb - za) * j / nz
            x = side_x(rings, y, z, sx) + offset
            ro.append(bm.verts.new((sx * x, y, z)))
            ri.append(bm.verts.new((sx * (x - thick), y, z)))
        outer.append(ro)
        inner.append(ri)
    faces = []
    for i in range(ny):
        for j in range(nz):
            q = (outer[i][j], outer[i + 1][j], outer[i + 1][j + 1], outer[i][j + 1])
            faces.append(bm.faces.new(q if sx > 0 else q[::-1]))
            q2 = (inner[i][j], inner[i][j + 1], inner[i + 1][j + 1], inner[i + 1][j])
            faces.append(bm.faces.new(q2 if sx > 0 else q2[::-1]))
    # edges (4 strips)
    def strip(a, b):
        for k in range(len(a) - 1):
            q = (a[k], a[k + 1], b[k + 1], b[k])
            faces.append(bm.faces.new(q))
    strip([outer[i][0] for i in range(ny + 1)], [inner[i][0] for i in range(ny + 1)])
    strip([inner[i][nz] for i in range(ny + 1)], [outer[i][nz] for i in range(ny + 1)])
    strip([inner[0][j] for j in range(nz + 1)], [outer[0][j] for j in range(nz + 1)])
    strip([outer[ny][j] for j in range(nz + 1)], [inner[ny][j] for j in range(nz + 1)])
    return faces


def _cyl_y(bm, center, r, depth, segs=16, idx=0, cap=True):
    """Cylinder along Y (light lenses, exhaust)."""
    cx, cy, cz = center
    a = [bm.verts.new((cx + math.cos(t) * r, cy - depth / 2, cz + math.sin(t) * r)) for t in [math.tau * k / segs for k in range(segs)]]
    b = [bm.verts.new((cx + math.cos(t) * r, cy + depth / 2, cz + math.sin(t) * r)) for t in [math.tau * k / segs for k in range(segs)]]
    out = []
    for k in range(segs):
        j = (k + 1) % segs
        out.append(bm.faces.new((a[k], a[j], b[j], b[k])))
    if cap:
        out.append(bm.faces.new(a[::-1]))
        out.append(bm.faces.new(b))
    for f in out:
        f.material_index = idx
    return out


def _box(bm, c, s, idx, rot=(0, 0, 0), bevel=0.006):
    before = set(bm.faces)
    bevel = max(0.0008, min(bevel, 0.35 * min(s)))      # a bevel wider than the part = zero-area faces
    BV._add_box(bm, c, s, rot=rot, bevel=bevel, segs=1)
    for f in bm.faces:
        if f not in before:
            f.material_index = idx


def trim_details(bm, P, rings, idx):
    """Light units, grille, plates, mirrors, exhaust, rubbing strips. idx: material indices dict."""
    st = P["stations"]
    y0, y1 = st[0][0], st[-1][0]
    zf_top, zr_top = st[0][4], st[-1][4]
    wf = st[0][2]
    # headlights: chrome bezel + emissive lens, twin round units per side
    for sx in (-1.0, 1.0):
        for k, off in enumerate((0.62, 0.44)):
            cx = sx * min(off, wf * 0.78) if k == 0 else sx * min(off, wf * 0.58)
            zc = zf_top - 0.11
            _cyl_y(bm, (cx, y0 - 0.010, zc), 0.082, 0.05, segs=18, idx=idx["chrome"])
            _cyl_y(bm, (cx, y0 - 0.036, zc), 0.066, 0.012, segs=18, idx=idx["head"])
        # turn signal under the headlights
        _box(bm, (sx * wf * 0.70, y0 - 0.02, zf_top - 0.235), (0.16, 0.03, 0.045), idx["amber"])
        # tail light cluster: chrome frame + red lens + reverse light
        wr = st[-1][2]
        _box(bm, (sx * wr * 0.66, y1 + 0.012, zr_top - 0.12), (0.30, 0.03, 0.13), idx["chrome"])
        _box(bm, (sx * wr * 0.66, y1 + 0.026, zr_top - 0.12), (0.27, 0.012, 0.105), idx["tail"])
        _box(bm, (sx * wr * 0.40, y1 + 0.026, zr_top - 0.12), (0.07, 0.012, 0.06), idx["head"])
        # door mirror (housing + glass)
        gh = P["gh"]
        mx = sx * (gh[0][1] + 0.10)
        _box(bm, (mx, gh[0][0] + 0.22, gh[0][2] + 0.10), (0.16, 0.08, 0.10), idx["trim"], bevel=0.02)
        _box(bm, (mx + sx * 0.0, gh[0][0] + 0.265, gh[0][2] + 0.10), (0.13, 0.006, 0.08), idx["mirror"], bevel=0.0)
        # rubbing strip along the doors
        zs = st[3][3] + (st[3][4] - st[3][3]) * 0.42
        ya, yb = P["doors"][0][2] - 0.05, P["doors"][-1][3] + P["doors"][-1][4] / 2
        for i in range(6):
            y = ya + (yb - ya) * (i + 0.5) / 6
            x = side_x(rings, y, zs, sx) + 0.012
            _box(bm, (sx * x, y, zs), (0.016, (yb - ya) / 6 + 0.002, 0.03), idx["trim"], bevel=0.004)
    # grille: chrome surround + horizontal slats
    gz = zf_top - 0.15
    _box(bm, (0.0, y0 - 0.012, gz), (0.72, 0.03, 0.20), idx["chrome"])
    for k in range(5):
        _box(bm, (0.0, y0 - 0.03, gz - 0.07 + k * 0.035), (0.66, 0.012, 0.014), idx["trim"], bevel=0.002)
    # license plates (front + rear) with a label material
    _box(bm, (0.0, y0 - 0.06, st[0][3] + 0.17), (0.52, 0.012, 0.115), idx["plate"], bevel=0.003)
    _box(bm, (0.0, y1 + 0.035, st[-1][3] + 0.26), (0.52, 0.012, 0.115), idx["plate"], bevel=0.003)
    # exhaust tip
    _cyl_y(bm, (0.48, y1 + 0.02, st[-1][3] + 0.04), 0.035, 0.16, segs=12, idx=idx["chrome"])


def top_z(rings, y, x):
    """Height of the body's top surface at (y, x) (the roof-edge-to-roof-edge points of the section)."""
    ys = [r[0][1] for r in rings]
    k = max(0, min(len(rings) - 2, next((i for i in range(len(ys) - 1) if ys[i] <= y <= ys[i + 1]), 0)))
    t = 0.0 if ys[k + 1] == ys[k] else (y - ys[k]) / (ys[k + 1] - ys[k])

    def at(ring):
        pts = sorted(ring[5:11], key=lambda p: p[0])          # roof edge (L) .. roof edge (R)
        if x <= pts[0][0]:
            return pts[0][2]
        for a, b in zip(pts, pts[1:]):
            if a[0] <= x <= b[0]:
                u = (x - a[0]) / max(b[0] - a[0], 1e-6)
                return a[2] + (b[2] - a[2]) * u
        return pts[-1][2]
    return at(rings[k]) * (1 - t) + at(rings[k + 1]) * t


def lid_skin(bm, rings, x0, x1, y0, y1, nx=8, ny=8, offset=0.004, thick=0.022, gap=0.004):
    """Hood / trunk lid that follows the body top (flush, only the shut lines read)."""
    xa, xb = x0 + gap, x1 - gap
    ya, yb = min(y0, y1) + gap, max(y0, y1) - gap
    top, bot = [], []
    for i in range(nx + 1):
        x = xa + (xb - xa) * i / nx
        rt, rb = [], []
        for j in range(ny + 1):
            y = ya + (yb - ya) * j / ny
            z = top_z(rings, y, x) + offset
            rt.append(bm.verts.new((x, y, z)))
            rb.append(bm.verts.new((x, y, z - thick)))
        top.append(rt)
        bot.append(rb)
    for i in range(nx):
        for j in range(ny):
            bm.faces.new((top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1]))
            bm.faces.new((bot[i][j], bot[i][j + 1], bot[i + 1][j + 1], bot[i + 1][j]))

    def strip(a, b):
        for k in range(len(a) - 1):
            bm.faces.new((a[k], a[k + 1], b[k + 1], b[k]))
    strip([top[i][0] for i in range(nx + 1)], [bot[i][0] for i in range(nx + 1)])
    strip([bot[i][ny] for i in range(nx + 1)], [top[i][ny] for i in range(nx + 1)])
    strip([bot[0][j] for j in range(ny + 1)], [top[0][j] for j in range(ny + 1)])
    strip([top[nx][j] for j in range(ny + 1)], [bot[nx][j] for j in range(ny + 1)])


# --- T-VEH-06: greenhouse that sits on the body + pillars that lie on the glass -------------------
# GPU acceptance bug #14: the side glass stood vertical at the ROOF half-width (20 cm inboard of the
# belt, an open shelf over the doors) and the pillars were round posts (r 3.4-5.4 cm) - the B post
# ran diagonally outside the glass, the cars read as roll cages. Now the side glass runs from the
# body's belt edge up to the roof rail (tumblehome) and every pillar is a thin shell on the glass.
GLASS_IN = 0.02           # side glass base: 2 cm inboard of the body's top edge
GLASS_DIP = 0.025         # ... and 2.5 cm below it (no gap between body and glass)
SHELL_OFF = 0.006         # pillar outer skin 6 mm proud of the glass
SHELL_THICK = 0.03        # pillar depth (the inner skin sits 24 mm inside the glass)
PILLAR_A = (0.05, 0.055)  # A: windshield side, side-glass side (m)
PILLAR_B = 0.09           # B: width (black, between the front and rear door glass)
PILLAR_C = (0.05, 0.20)   # C: rear-glass side, sail panel over the side glass (m)
SEAL_H = (0.03, 0.035)    # belt seal: below / above the glass base (m)
FRAME_H = 0.028           # window frame under the roof rail (m)


def gh_ring(y, hw, z):
    """The 4 greenhouse section points (left edge, left crown, right crown, right edge)."""
    bump = 0.025 if z > 1.2 else 0.0
    return [(-hw, y, z), (-hw * 0.55, y, z + bump), (hw * 0.55, y, z + bump), (hw, y, z)]


def belt_edge(rings, y):
    """(|x|, z) of the body flank's top edge at y: section point 9 (roof-edge side of the open cabin)."""
    ys = [r[0][1] for r in rings]
    k = max(0, min(len(rings) - 2, next((i for i in range(len(ys) - 1) if ys[i] <= y <= ys[i + 1]), 0)))
    t = 0.0 if ys[k + 1] == ys[k] else min(1.0, max(0.0, (y - ys[k]) / (ys[k + 1] - ys[k])))
    a, b = rings[k][9], rings[k + 1][9]
    return abs(a[0]) * (1 - t) + abs(b[0]) * t, a[2] * (1 - t) + b[2] * t


def glass_base(rings, y, sx):
    """Bottom of the side glass at y on side sx: on the belt, tucked just inside the body's top edge."""
    x, z = belt_edge(rings, y)
    return (sx * (x - GLASS_IN), y, z - GLASS_DIP)


def gh_edge(gh, y, sx):
    """Top of the side glass at y: the greenhouse outline (A line, roof rail, C line)."""
    for a, b in zip(gh, gh[1:]):
        if a[0] <= y <= b[0]:
            u = (y - a[0]) / max(b[0] - a[0], 1e-6)
            return (sx * (a[1] + (b[1] - a[1]) * u), y, a[2] + (b[2] - a[2]) * u)
    g = gh[0] if y < gh[0][0] else gh[-1]
    return (sx * g[1], y, g[2])


def side_glass(bm, rings, gh, gr, split_y=None):
    """Side windows from the belt to the greenhouse outline, on the cabin ring edge points gr
    ([[left edge, left crown, right crown, right edge] BMVerts per gh station]). split_y cuts a
    segment there (the van: glass in front of it, a painted cargo box behind it).
    The top edge gets its OWN vertices at the ring positions: welded to the rings, the smooth
    roof/rear-wall normals bent the side panel's corner normals by up to 58 deg - a dark smear
    on the van's flat cargo side in the engine (T-VEH-06 capture 06)."""
    for sx, ci in ((1.0, 3), (-1.0, 0)):
        base = [bm.verts.new(glass_base(rings, y, sx)) for (y, _hw, _z) in gh]
        top = [bm.verts.new(r[ci].co) for r in gr]
        for k in range(len(gh) - 1):
            strips = [(base[k], top[k])]
            if split_y is not None and gh[k][0] < split_y < gh[k + 1][0]:
                strips.append((bm.verts.new(glass_base(rings, split_y, sx)), bm.verts.new(gh_edge(gh, split_y, sx))))
            strips.append((base[k + 1], top[k + 1]))
            for (b0, t0), (b1, t1) in zip(strips, strips[1:]):
                q = (b0, b1, t1, t0)
                bm.faces.new(q if sx > 0 else q[::-1])


def _v(p):
    from mathutils import Vector
    return Vector(p)


def side_normal(rings, gh, sx):
    """Outward normal of the side glass plane (from the belt to the roof rail, mid cabin)."""
    from mathutils import Vector
    ym = 0.5 * (gh[1][0] + gh[2][0])
    tv = (_v(gh_edge(gh, ym, sx)) - _v(glass_base(rings, ym, sx))).normalized()
    n = Vector((0.0, 1.0, 0.0)).cross(tv).normalized()
    return n if n.x * sx > 0 else -n


def shell(bm, cols, normals, idx, off=SHELL_OFF, thick=SHELL_THICK):
    """Closed thin shell over a surface patch. cols: C columns x N points along the path; normals:
    same shape, outward. Outer skin at +off, inner skin at off - thick, side walls, end caps."""
    C, N = len(cols), len(cols[0])
    O = [[bm.verts.new(_v(cols[c][i]) + _v(normals[c][i]) * off) for i in range(N)] for c in range(C)]
    I = [[bm.verts.new(_v(cols[c][i]) + _v(normals[c][i]) * (off - thick)) for i in range(N)] for c in range(C)]
    faces = []
    for c in range(C - 1):
        for i in range(N - 1):
            faces.append(bm.faces.new((O[c][i], O[c + 1][i], O[c + 1][i + 1], O[c][i + 1])))
            faces.append(bm.faces.new((I[c][i + 1], I[c + 1][i + 1], I[c + 1][i], I[c][i])))
    for c, rev in ((0, False), (C - 1, True)):
        for i in range(N - 1):
            q = (O[c][i], O[c][i + 1], I[c][i + 1], I[c][i])
            faces.append(bm.faces.new(q[::-1] if rev else q))
    for i, rev in ((0, False), (N - 1, True)):
        for c in range(C - 1):
            q = (O[c][i], I[c][i], I[c + 1][i], O[c + 1][i])
            faces.append(bm.faces.new(q[::-1] if rev else q))
    for f in faces:
        f.material_index = idx
    return faces


def _edge_pillar(bm, g0, g1, inner0, inner1, n_side, w_glass, w_side, side_dir_sign, idx, n=6):
    """A or C pillar: a shell along the greenhouse edge g0 -> g1 that wraps onto the windshield /
    rear glass (towards inner*, w_glass) and onto the side glass (w_side)."""
    a_dir = (_v(g1) - _v(g0)).normalized()
    d_sd = n_side.cross(a_dir).normalized()
    if d_sd.y * side_dir_sign < 0:          # into the side glass: A -> rearward, C -> forward
        d_sd = -d_sd
    cols, nors = [[], [], []], [[], [], []]
    for i in range(n):
        t = i / (n - 1)
        a = _v(g0).lerp(_v(g1), t)
        w = _v(inner0).lerp(_v(inner1), t)
        d_gl = (w - a).normalized()
        n_gl = a_dir.cross(d_gl).normalized()
        if n_gl.z < 0:
            n_gl = -n_gl
        cols[0].append(a + d_gl * w_glass)
        cols[1].append(a)
        cols[2].append(a + d_sd * w_side)
        nors[0].append(n_gl)
        nors[1].append((n_gl + n_side).normalized())
        nors[2].append(n_side)
    return shell(bm, cols, nors, idx)


def _band_on_side(bm, rings, gh, sx, y0, y1, v0, v1, n_side, idx, ny=2, nv=2, anchor="base"):
    """Shell on the side glass between y0..y1, from v0 to v1 along the glass (base -> greenhouse edge).
    anchor 'base': v in metres from the glass base (negative = down into the body);
    'edge': metres from the greenhouse edge (negative = down the glass); 'frac': fractions of the height."""
    cols, nors = [], []
    for j in range(ny):
        y = y0 + (y1 - y0) * j / (ny - 1)
        b, e = _v(glass_base(rings, y, sx)), _v(gh_edge(gh, y, sx))
        up = e - b
        L = max(up.length, 1e-4)
        col = []
        for i in range(nv):
            v = v0 + (v1 - v0) * i / (nv - 1)
            col.append(b + up * (v if anchor == "frac" else (v / L if anchor == "base" else 1.0 + v / L)))
        cols.append(col)
        nors.append([n_side] * nv)
    return shell(bm, cols, nors, idx)


def pillars(bm, P, rings, idx_paint, idx_trim):
    """A / C pillars in body colour, black B pillar, belt seal and window frame (T-VEH-06).
    Only where the car has glass (P['glass_y_max'], the van's cargo box has none)."""
    gh = P["gh"]
    gy_max = P.get("glass_y_max", 99.0)
    rg = [gh_ring(*g) for g in gh]
    for sx, edge, inner in ((1.0, 3, 2), (-1.0, 0, 1)):
        n_side = side_normal(rings, gh, sx)
        # A: along the windshield edge, from the belt to the roof front corner
        _edge_pillar(bm, rg[0][edge], rg[1][edge], rg[0][inner], rg[1][inner], n_side,
                     PILLAR_A[0], PILLAR_A[1], +1.0, idx_paint)
        # C: from the roof rear corner down to the rear glass base (sail panel over the side glass)
        if gh[2][0] < gy_max:
            _edge_pillar(bm, rg[2][edge], rg[3][edge], rg[2][inner], rg[3][inner], n_side,
                         PILLAR_C[0], PILLAR_C[1], -1.0, idx_paint)
        # B: between the front and the rear door glass, from inside the body to the roof rail
        doors = [d for d in P["doors"] if (d[1] > 0) == (sx > 0)]
        if len(doors) > 1:
            yb = doors[0][3] + doors[0][4] / 2 + 0.03
            if gh[1][0] < yb < min(gh[2][0], gy_max):
                _band_on_side(bm, rings, gh, sx, yb - PILLAR_B / 2, yb + PILLAR_B / 2, -0.12, 1.0, n_side,
                              idx_trim, ny=2, nv=4, anchor="frac")
        # belt seal over the joint between the body's top edge and the glass
        y_end = min(gh[-1][0], gy_max)
        _band_on_side(bm, rings, gh, sx, gh[0][0], y_end, -SEAL_H[0], SEAL_H[1], n_side, idx_trim, ny=8, nv=2)
        # window frame under the roof rail (top edge of the door glass)
        y_hi = min(gh[2][0], gy_max)
        if y_hi > gh[1][0]:
            _band_on_side(bm, rings, gh, sx, gh[1][0], y_hi, -FRAME_H, 0.0, n_side, idx_trim, anchor="edge")
