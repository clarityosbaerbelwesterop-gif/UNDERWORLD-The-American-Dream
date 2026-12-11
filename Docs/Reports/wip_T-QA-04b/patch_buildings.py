"""T-QA-04b: building collision follows the facade. Usage: python3 patch_buildings.py <repo>"""
import sys, re
p = sys.argv[1] + "/Tools/underworld_pipeline/props/buildings.py"
s = open(p).read()
old = '''    origin, normal, length = _frame(side, w, d)
    Pb.wall(origin, normal, length, height, mat, [o[:4] for o in openings], reveal_mat=reveal, depth=depth)'''
new = '''    origin, normal, length = _frame(side, w, d)
    Pb.__dict__.setdefault("_facades", []).append((side, w, d, height, list(openings), depth))   # T-QA-04b
    Pb.wall(origin, normal, length, height, mat, [o[:4] for o in openings], reveal_mat=reveal, depth=depth)'''
assert s.count(old) == 1; s = s.replace(old, new, 1)
helper = '''

def body_cols(Pb, w, d, height, z0=0.0, min_recess=0.25, max_sill=1.2):
    """T-QA-04b - collision is the picture. A single footprint box closed every recessed ground-floor
    opening (shop fronts, doors, roll-up gates) flush with the facade: an invisible wall up to `depth`
    in front of the glass (world audit: OfficeDowntown 680, Hangar 396 rays). Here the body box is
    inset on every side that has such openings, and the wall between them (piers) and above them
    (lintels) gets boxes flush with the facade - the solid now ends where the drawn face is."""
    inset = {}
    for (side, fw, fd, _h, openings, depth) in getattr(Pb, "_facades", []):
        if abs(fw - w) > 1e-3 or abs(fd - d) > 1e-3 or depth < min_recess:
            continue                                  # annex facades have their own frame
        ground = [o for o in openings if o[2] <= max_sill]
        if ground:
            inset[side] = (depth - 0.01, ground)      # fill quads sit at depth - 0.01 (facade())
    t = {s_: (inset[s_][0] if s_ in inset else 0.0) for s_ in ("front", "right", "back", "left")}
    x0, x1 = -w / 2 + t["left"], w / 2 - t["right"]
    y0, y1 = -d / 2 + t["front"], d / 2 - t["back"]
    Pb.col_box(((x0 + x1) / 2, (y0 + y1) / 2, z0 + height / 2), (x1 - x0, y1 - y0, height))
    for side, (dep, ops) in inset.items():
        origin, normal, length = _frame(side, w, d)
        P, u, _n = _P(origin, normal)
        rot = (0, 0, _yaw(u))
        cur = 0.0
        for (u0, u1, _v0, v1, _k) in sorted(ops) + [(length, length, 0.0, 0.0, "")]:
            if u0 - cur > 0.02:                       # pier: wall between two recessed openings
                Pb.col_box(tuple(P((cur + u0) / 2, z0 + height / 2, dep / 2)), (u0 - cur, dep, height), rot=rot)
            if u1 > u0 and z0 + height - v1 > 0.05:   # lintel over the opening
                Pb.col_box(tuple(P((u0 + u1) / 2, (v1 + z0 + height) / 2, dep / 2)), (u1 - u0, dep, z0 + height - v1), rot=rot)
            cur = max(cur, u1)
'''
i = s.index("\n\ndef band(")
s = s[:i] + helper + s[i:]
reps = [
    ("Pb.col_box((0, 0, h / 2 + 0.4), (w, d, h + 0.8))", "body_cols(Pb, w, d, h + 0.8)"),
    ("Pb.col_box((0, 0, h / 2), (w, d, h + 0.5))", "body_cols(Pb, w, d, h + 0.5, z0=-0.25)"),
    ("Pb.col_box((0, 0, h / 2 + 0.3), (w, d, h + 0.6))", "body_cols(Pb, w, d, h + 0.6)"),
    ("Pb.col_box((0, 0, (hw + rise) / 2), (w, d, hw + rise))", "body_cols(Pb, w, d, hw + rise)"),
    ("Pb.col_box((0, 0, h / 2 + 0.55), (w, d, h + 1.1))", "body_cols(Pb, w, d, h + 1.1)"),
    ("Pb.col_box((0, 0, h / 2 + 0.8), (w, d, h + 1.6))", "body_cols(Pb, w, d, h + 1.6)"),
    ("Pb.col_box((0, 0, h / 2 + 0.35), (w, d, h + 0.7))", "body_cols(Pb, w, d, h + 0.7)"),
    ("Pb.col_box((0, 0, h / 2 + 0.28), (w, d, h + 0.55))", "body_cols(Pb, w, d, h + 0.55)"),
    ("Pb.col_box((0, 0, h / 2 + 0.25), (w, d, h + 0.5))", "body_cols(Pb, w, d, h + 0.5)"),
    ("Pb.col_box((0, 0, h / 2 + 0.45), (w, d, h + 0.9))", "body_cols(Pb, w, d, h + 0.9)"),
]
for a, b in reps:
    n = s.count(a)
    print(f"{n}x  {a}  ->  {b}")
    s = s.replace(a, b)
open(p, "w").write(s)
