"""T-CHAR-03: vests that are worn, drawn on the measured torso of the people who wear them.

Reference body = mean of GodotProject/Data/Content/torso.json (characters/torso_fit.py). A point of a vest is given by the
angle around the body (degrees, 0 = front, 90 = his left, 180 = back), the height over the hips and how far it stands off
the cloth. In the game Scripts/game/armor_fit.gd moves every point by the difference between the wearer and the reference,
so the same vest sits on the thin and on the broad man. BASE is where the lower edge is: the file starts there at z = 0.
"""
import json
import math
from pathlib import Path

FIT = Path(__file__).resolve().parents[3] / "GodotProject/Data/Content/torso.json"
BASE = 0.075


class Torso:
    def __init__(self):
        d = json.loads(FIT.read_text())
        self.d, self.ring, self.sh = d, d["ref"]["ring"], d["ref"]["shoulder"]

    @staticmethod
    def _at(v, xs):
        v = min(max(v, xs[0]), xs[-1])
        i = max(0, min(len(xs) - 2, next((k for k in range(len(xs) - 1) if v <= xs[k + 1]), len(xs) - 2)))
        return i, (v - xs[i]) / (xs[i + 1] - xs[i])

    def radius(self, deg, z):
        deg = abs((deg + 180) % 360 - 180)
        i, t = self._at(z, self.d["heights"])
        j, u = self._at(deg, self.d["angles"])
        r = self.ring
        return (r[i][j] * (1 - u) + r[i][j + 1] * u) * (1 - t) + (r[i + 1][j] * (1 - u) + r[i + 1][j + 1] * u) * t

    def point(self, deg, z, off):
        r, a = self.radius(deg, z) + off, math.radians(deg)
        return (math.sin(a) * r, self.d["axis"] - math.cos(a) * r, z)

    def shoulder(self, x, y):
        i, t = self._at(abs(x), self.d["xs"])
        j, u = self._at(y, self.d["ys"])
        s = self.sh
        return (s[i][j] * (1 - u) + s[i][j + 1] * u) * (1 - t) + (s[i + 1][j] * (1 - u) + s[i + 1][j + 1] * u) * t

    def angle_at(self, x, z, back=False):
        """Angle where the cloth is x metres to the side of the middle."""
        for k in range(0, 91):
            deg = 180 - k if back else k
            if self.point(deg, z, 0)[0] >= abs(x):
                return (deg if not back else deg) * (1 if x >= 0 else -1)
        return 90


def sheet(P, pos, nu, nv, mat, back=None):
    """Grid pos(i, j) -> point, outside towards the viewer with u to his left; `back` closes it from behind."""
    before = set(P.bm.faces)
    g = [[P.bm.verts.new(pos(i, j)) for j in range(nv + 1)] for i in range(nu + 1)]
    for i in range(nu):
        for j in range(nv):
            P.bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
    if back:
        edge = lambda i, j: i in (0, nu) or j in (0, nv)
        h = [[g[i][j] if edge(i, j) else P.bm.verts.new(back(i, j)) for j in range(nv + 1)] for i in range(nu + 1)]
        for i in range(nu):
            for j in range(nv):
                P.bm.faces.new((h[i][j], h[i][j + 1], h[i + 1][j + 1], h[i + 1][j]))
    P._tag(P._new_faces(before), mat, smooth=True)


def pad(P, T, mat, a0, a1, z0, z1, off, thick, nu=6, nv=6, soft=0.02, narrow=None, dip=0.0, flat=0.0):
    """A sewn piece around the body: stands `thick` off, edges rounded over `soft` metres, closed behind.
    narrow(z) scales the width, dip lowers the upper edge in the middle, flat straightens the outside (hard plate)."""
    mid, half = (a0 + a1) / 2, (a1 - a0) / 2
    r_mid = T.radius(mid, (z0 + z1) / 2)
    # Rows close to the edge carry the roundness; the middle is one field.
    def steps(n, length):
        e = min(soft / max(length, 1e-6), 0.45)
        inner = [e + (1 - 2 * e) * k / max(n - 4, 1) for k in range(n - 3)] if n > 4 else [0.5]
        return [0.0, e * 0.3] + inner + [1 - e * 0.3, 1.0]
    us, vs = steps(nu, math.radians(2 * half) * r_mid), steps(nv, z1 - z0)

    def place(i, j, lift):
        u, v = us[i] * 2 - 1, vs[j]
        z = z0 + (z1 - dip * (1 - u * u) - z0) * v
        w = narrow(z) if narrow else 1.0
        deg = mid + half * u * w
        d = min(min(us[i], 1 - us[i]) * math.radians(2 * half * w) * r_mid, min(v, 1 - v) * (z1 - z0))
        k = math.sqrt(max(0.0, 1 - (1 - min(d / soft, 1.0)) ** 2)) if soft > 0 else 1.0
        plate = 0.0
        if flat:
            r = T.radius(deg, z)
            x = math.sin(math.radians(deg - mid)) * r
            plate = max(0.0, T.radius(mid, z) - x * x / (2 * flat) - math.cos(math.radians(deg - mid)) * r) * k
        return T.point(deg, z, off + (thick * k + plate) * lift)
    n, m = len(us) - 1, len(vs) - 1
    sheet(P, lambda i, j: place(i, j, 1.0), n, m, mat, back=lambda i, j: place(i, j, 0.0))


def strap(P, T, mat, x, wide=0.055, off=0.006, thick=0.013, front=0.405, back=0.44):
    """Padded band over the shoulder, from the upper edge in front to the upper edge behind."""
    f, b = T.point(T.angle_at(x, front), front, 0), T.point(T.angle_at(x, back, True), back, 0)
    n = 14
    side = 1 if x > 0 else -1
    cols = [-0.5, -0.42, 0.0, 0.42, 0.5]

    def line(i, c, lift):
        t = i / n
        y = f[1] + (b[1] - f[1]) * t
        xx = x + side * wide * c
        top = T.shoulder(xx, y)
        # The ends run down the chest and the back instead of sticking out where the shoulder falls away.
        z = max(top, front + (back - front) * t - 0.02)
        dy = 0.012
        slope = (T.shoulder(xx, y + dy) - T.shoulder(xx, y - dy)) / (2 * dy)
        nrm = (-slope / math.hypot(slope, 1), 1 / math.hypot(slope, 1))
        edge = 0.35 if abs(c) > 0.45 else 1.0
        o = off + thick * edge * lift
        return (xx, y + nrm[0] * o, z + nrm[1] * o)
    order = cols if side > 0 else cols[::-1]
    sheet(P, lambda i, j: line(j, order[i], 1.0), len(cols) - 1, n, mat, back=lambda i, j: line(j, order[i], 0.0))


def rows(P, T, mat, zs, a0, a1, off, flat_of=None, high=0.024):
    """MOLLE webbing: flat bands, sewn on every 4 cm (the stitches are a dip in the band)."""
    for z in zs:
        n = max(4, int(abs(a1 - a0) / 9))

        def place(i, j, lift=1.0, z=z, n=n):
            deg = a0 + (a1 - a0) * i / n
            o = off(deg, z) if callable(off) else off
            return T.point(deg, z + high * (j - 0.5), o + 0.0035 * (0.4 if i % 2 == 0 else 1.0))
        sheet(P, place, n, 1, mat)


def plate_off(T, mid, off, thick, flat, z_of=None):
    """How far a hard plate stands off at an angle (the same sum as in pad)."""
    def f(deg, z):
        r = T.radius(deg, z)
        x = math.sin(math.radians(deg - mid)) * r
        return off + thick + max(0.0, T.radius(mid, z) - x * x / (2 * flat) - math.cos(math.radians(deg - mid)) * r)
    return f


def patch(P, T, deg, z, off, size, label, mat):
    """Hook-and-loop board with a name on it. It bends with the panel it is sewn to; off is a number or off(deg, z)."""
    lift = off if callable(off) else (lambda _a, _z: off)
    half = math.degrees(math.asin(min(size[0] / 2 / T.radius(deg, z), 0.95)))
    n = 8
    before = set(P.bm.faces)
    rim_a, rim_z = math.degrees(0.004 / T.radius(deg, z)), 0.004

    def at(i, j, out):
        a = deg - half - rim_a + (2 * (half + rim_a)) * i / n
        h = z + (size[1] / 2 + rim_z) * (2 * j - 1)
        return T.point(a, h, lift(a, h) + out)
    sheet(P, lambda i, j: at(i, j, 0.0045), n, 1, mat)                          # the board
    for j in (0, 1):                                                             # its edge above and below
        sheet(P, lambda i, k, j=j: at(i, j, 0.0045 * (k if j == 0 else 1 - k)), n, 1, mat)
    before = set(P.bm.faces)

    def text(i, j):
        a = deg - half + 2 * half * i / n
        h = z + size[1] / 2 * (2 * j - 1)
        return T.point(a, h, lift(a, h) + 0.0060)
    g = [[P.bm.verts.new(text(i, j)) for j in (0, 1)] for i in range(n + 1)]
    strips = [P.bm.faces.new((g[i][0], g[i + 1][0], g[i + 1][1], g[i][1])) for i in range(n)]
    P._tag(P._new_faces(before), label, smooth=True)
    for i, f in enumerate(strips):
        f[P.uvmode] = -(i * 64 + n)


def pouch(P, T, mat, web, deg, z0, z1, off, wide=0.074, deep=0.030):
    r = T.radius(deg, (z0 + z1) / 2) + off
    h = math.degrees(wide / 2 / r)
    o = lambda: off
    pad(P, T, mat, deg - h, deg + h, z0, z1, o(), deep, nu=5, nv=5, soft=0.010)
    pad(P, T, mat, deg - h * 1.06, deg + h * 1.06, z1 - 0.040, z1 + 0.006, off, deep + 0.004, nu=5, nv=5, soft=0.008)      # lid
    pad(P, T, web, deg - h * 0.18, deg + h * 0.18, z1 - 0.062, z1 - 0.012, off + deep * 0.9, 0.007, nu=4, nv=4, soft=0.004)   # tongue


def light(P, cloth="cordura_black", web="webbing_black", front=None, back=None, police=False):
    """Soft vest over the shirt: two panels, straps, side bands."""
    T = Torso()
    top = lambda z: 1.0 - 0.36 * _s((z - 0.32) / 0.11)
    pad(P, T, cloth, -62, 62, 0.085, 0.425, 0.003, 0.016, nu=9, nv=8, soft=0.012, narrow=top, dip=0.035)
    pad(P, T, cloth, 180 - 60, 180 + 60, 0.075, 0.455, 0.003, 0.016, nu=9, nv=8, soft=0.012, narrow=top, dip=0.015)
    for s in (-1, 1):
        lo, hi = sorted((s * 56, s * 126))
        pad(P, T, cloth, lo, hi, 0.105, 0.275, 0.002, 0.013, nu=6, nv=5, soft=0.010)
        rows(P, T, web, (0.150, 0.230), lo + 6, hi - 6, 0.0155, high=0.034)
        strap(P, T, cloth, s * 0.092, wide=0.058)
    rows(P, T, web, (0.135, 0.175, 0.215), -40, 40, 0.019)
    rows(P, T, web, (0.135, 0.175, 0.215), 142, 218, 0.019)
    for deg in ((-26, 26) if police else (-22,)):
        pouch(P, T, cloth, web, deg, 0.112, 0.205, 0.021, wide=0.070, deep=0.026)
    if police:
        radio(P, T, cloth, 38, 0.29)
    if front:
        patch(P, T, 0, 0.290, 0.019, (0.165, 0.050), front, cloth)
    if back:
        patch(P, T, 180, 0.340, 0.019, (0.225, 0.072), back, cloth)
    P.col_box((0, 0.03, 0.27), (0.42, 0.34, 0.50))


def heavy(P, cloth="cordura_olive", web="webbing_olive", front=None, back=None):
    """Plate carrier: hard plates in front and behind, broad side bands, magazines on the chest, radio."""
    T = Torso()
    cut = lambda z: 1.0 - 0.30 * _s((z - 0.33) / 0.10)
    F = dict(off=0.004, thick=0.026, flat=0.36)
    pad(P, T, cloth, -56, 56, 0.090, 0.430, nu=9, nv=9, soft=0.020, narrow=cut, **F)
    pad(P, T, cloth, 180 - 54, 180 + 54, 0.080, 0.460, nu=9, nv=9, soft=0.020, narrow=cut, **F)
    on_front, on_back = plate_off(T, 0, **F), plate_off(T, 180, **F)
    for s in (-1, 1):
        lo, hi = sorted((s * 50, s * 132))
        pad(P, T, cloth, lo, hi, 0.105, 0.265, 0.003, 0.016, nu=7, nv=5, soft=0.012)
        rows(P, T, web, (0.140, 0.185, 0.230), lo + 8, hi - 8, 0.0185)
        strap(P, T, cloth, s * 0.092, wide=0.062, thick=0.017)
    rows(P, T, web, (0.268, 0.304), -40, 40, on_front)
    rows(P, T, web, (0.130, 0.170, 0.210, 0.250), 144, 216, on_back)
    for deg in (-27, 0, 27):
        pouch(P, T, cloth, web, deg, 0.108, 0.226, on_front(deg, 0.17), wide=0.072, deep=0.030)
    radio(P, T, cloth, 40, 0.285, on_front(40, 0.31))
    pad(P, T, cloth, 152, 208, 0.285, 0.400, on_back(180, 0.34) - 0.002, 0.034, nu=6, nv=6, soft=0.014)          # flat pack
    if front:
        patch(P, T, 0, 0.352, on_front, (0.135, 0.050), front, cloth)
    if back:
        patch(P, T, 180, 0.342, lambda a, h: on_back(180, 0.34) + 0.031, (0.150, 0.072), back, cloth)
    P.col_box((0, 0.03, 0.27), (0.44, 0.38, 0.50))


def radio(P, T, cloth, deg, z, off=0.020):
    pad(P, T, cloth, deg - 11, deg + 11, z, z + 0.095, off, 0.030, nu=5, nv=5, soft=0.008)
    p = T.point(deg, z + 0.11, off + 0.016)
    P.box(p, (0.044, 0.024, 0.040), "plastic_black", bevel=0.004, rot=(0, 0, math.radians(deg)))
    P.tube([(p[0] + 0.010, p[1], p[2] + 0.02), (p[0] + 0.012, p[1] + 0.004, p[2] + 0.075), (p[0] + 0.013, p[1] + 0.012, p[2] + 0.125)], 0.0035, "plastic_black", segs=6)


def _s(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


WHITE = "e8e8e4"
ARMOR = {
    "SM_Prop_Vest_Light": (light, "Props"),
    "SM_Prop_Vest_Heavy": (heavy, "Props"),
    "SM_Prop_Vest_Police": (lambda P: light(P, "cordura_navy", "webbing_navy", f"label:PoliceFront:POLICE|{WHITE}|10141f|384x120",
                                            f"label:PoliceBack:POLICE|{WHITE}|10141f|512x164", police=True), "Props"),
    "SM_Prop_Vest_FBI": (lambda P: heavy(P, "cordura_black", "webbing_black", "label:FbiFront:FBI|e9b949|0c0d10|256x96",
                                         "label:FbiBack:FBI|e9b949|0c0d10|256x124"), "Props"),
}
