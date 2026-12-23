"""LOD + collision generation (in-memory only; the source .blend is never saved)."""
import bmesh
import bpy
from mathutils import Matrix

from . import scene as S


def _bake_copy(ob, name, extra_mod=None):
    """Copy ob with its modifiers (+ optional extra) baked into a new mesh."""
    tmp = ob.copy()
    tmp.data = ob.data.copy()
    S.link_like(tmp, ob)
    # A skinned mesh is baked as it was bound, and stays bound: otherwise the far LODs of every character stood
    # in the walking figure as a stiff doll (T-PERF-09).
    rigs = [(m.name, m.object) for m in tmp.modifiers if m.type == "ARMATURE" and m.object]
    for name_, _rig in rigs:
        tmp.modifiers.remove(tmp.modifiers[name_])
    if extra_mod:
        extra_mod(tmp)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    old = tmp.data
    tmp.modifiers.clear()
    tmp.data = me
    bpy.data.meshes.remove(old)
    for name_, rig in rigs:
        tmp.modifiers.new(name_, "ARMATURE").object = rig
    tmp.name = name
    me.name = name
    return tmp


def _tris(me):
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def _clean_lod_mesh(lod):
    """Remove degenerate geometry created by Blender's COLLAPSE decimation so LODs are not
    "zersplittert" (shard / zero-area faces) and UVs are not stretched by degenerate collapses.

    Faces whose UVs collapsed to near-zero area (decimation UV-collapse) produce
    area3D/areaUV >> 1 ("gestreckte UVs"). They are dropped together with zero-3D-area
    shards and orphaned edges/verts. The source .blend is not saved.
    """
    import bmesh as _bm

    me = lod.data
    bm = _bm.new()
    bm.from_mesh(me)
    uv_layer = bm.loops.layers.uv.active
    # Dissolve degenerate edges / verts / faces first.
    try:
        _bm.ops.dissolve_degenerate(
            bm, edges=list(bm.edges), verts=list(bm.verts), faces=list(bm.faces)
        )
    except Exception:
        pass
    # Drop faces with near-zero UV area (decimation UV-collapse -> stretched UVs)
    # and faces with near-zero 3D area (degenerate shards).
    delete_faces = []
    for f in bm.faces:
        if len(f.loops) < 3:
            delete_faces.append(f)
            continue
        if uv_layer is not None:
            l0, l1, l2 = f.loops[0], f.loops[1], f.loops[2]
            ua = abs(
                (l1[uv_layer].uv.x - l0[uv_layer].uv.x)
                * (l2[uv_layer].uv.y - l0[uv_layer].uv.y)
                - (l2[uv_layer].uv.x - l0[uv_layer].uv.x)
                * (l1[uv_layer].uv.y - l0[uv_layer].uv.y)
            )
            if ua < 1e-12:
                delete_faces.append(f)
                continue
        if f.calc_area() < 1e-9:
            delete_faces.append(f)
    if delete_faces:
        _bm.ops.delete(bm, geom=delete_faces, context="FACES")
        _bm.ops.delete(
            bm, geom=[e for e in bm.edges if not e.link_faces], context="EDGES"
        )
        _bm.ops.delete(
            bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS"
        )
    bm.to_mesh(me)
    me.update()
    bm.free()
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def thin_cards(ob, ratio):
    """LOD of hair cards (T-LOOK-08): keep every n-th card whole and widen it.

    Edge-collapse eats cards from their ends and leaves a bald head with splinters; fewer but
    wider cards keep the outline and the coverage.
    """
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    seen, cards = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        seen.add(v.index)
        stack, card = [v], []
        while stack:
            w = stack.pop()
            card.append(w)
            for e in w.link_edges:
                o = e.other_vert(w)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        cards.append(card)
    grow = min(ratio ** -0.75, 2.6)
    drop, due = [], 0.0
    for card in cards:
        due += ratio
        if due < 1.0:
            drop += card
            continue
        due -= 1.0
        card.sort(key=lambda w: w.index)
        for a, b in zip(card[0::2], card[1::2]):          # the pair across the card
            mid = (a.co + b.co) / 2
            a.co, b.co = mid + (a.co - mid) * grow, mid + (b.co - mid) * grow
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def generate_lods(ctx, ratios, distances):
    """LOD1..n as children of each static visible mesh, named <Name>_LOD<n>.

    LOD0 keeps its original name (Bot 3 / smoke tests address nodes by name).
    Each LOD node carries glTF extras uw_lod / uw_visibility_range ([begin, end] m)
    so Godot (post-import script Tools/underworld_pipeline/godot/uw_lod_post_import.gd)
    can set GeometryInstance3D.visibility_range_*.
    """
    sc = bpy.context.scene
    min_tris = ctx.cfg.get("lod_min_triangles") or 0
    made = []
    if not ratios:
        ctx.issues.info("LOD_NONE", f"no LOD ratios configured for {ctx.category}")
        return made
    # In gate mode, require LODs for categories in gate_profile.lod_required even if skinned
    gate = getattr(ctx.opts, "profile", "dev") == "gate"
    gp = ctx.cfg.get("gate_profile") or {}
    lod_required_cats = gp.get("lod_required", [])
    for ob in S.visible_meshes(sc):
        base, hint = S.split_hint(ob.name)
        if S.is_skinned(ob):
            if gate and ctx.category in lod_required_cats:
                # Don't skip skinned meshes in gate mode for categories that require LODs
                ctx.issues.info("LOD_SKINNED_GATE", f"skinned mesh in gate-required category {ctx.category}: generating baked LODs", ob.name)
            else:
                ctx.issues.info("LOD_SKIP_SKINNED", "skinned mesh: no baked LODs (Godot generates mesh LODs on import)", ob.name)
                continue
        if ob.get("uw_no_lod") or any(S.lod_level(c.name) > 0 for c in ob.children):
            ctx.issues.info("LOD_SKIP", "uw_no_lod set or hand-made LODs present", ob.name)
            # Collect existing LOD info for budget checking
            dg = bpy.context.evaluated_depsgraph_get()
            base_tris = S.evaluated_mesh_stats(ob, dg, geometry=False)["triangles"]
            levels = [{"name": ob.name, "level": 0, "triangles": base_tris}]
            for c in ob.children:
                lod_lvl = S.lod_level(c.name)
                if lod_lvl > 0:
                    c_dg = bpy.context.evaluated_depsgraph_get()
                    c_tris = S.evaluated_mesh_stats(c, c_dg, geometry=False)["triangles"]
                    levels.append({"name": c.name, "level": lod_lvl, "triangles": c_tris})
            made.append({"object": ob.name, "levels": levels})
            print(f"[UWP] LODs {ob.name} (existing): " + ", ".join(f"LOD{l['level']}={l['triangles']}" for l in levels))
            continue
        dg = bpy.context.evaluated_depsgraph_get()
        base_tris = S.evaluated_mesh_stats(ob, dg, geometry=False)["triangles"]
        if base_tris < min_tris:
            ctx.issues.info("LOD_SKIP_SMALL", f"{base_tris} tris < lod_min_triangles {min_tris}", ob.name)
            continue
        ob["uw_lod"] = 0
        own = ob.get("uw_lod_distances_m")                  # per-object override (terrain: km, T-TERR-01)
        dists = [float(x) for x in own] if own else distances
        if dists:
            ob["uw_visibility_range"] = [0.0, float(dists[0])]
        levels = [{"name": ob.name, "level": 0, "triangles": base_tris}]
        for i, r in enumerate(ratios, start=1):
            def add_dec(t, r=r):
                m = t.modifiers.new("UW_Decimate", "DECIMATE")
                m.decimate_type = "COLLAPSE"
                m.ratio = r
                m.use_collapse_triangulate = True
            lod_name = f"{base}_LOD{i}"
            if ob.get("uw_hair_cards"):
                lod = _bake_copy(ob, lod_name, lambda t: None)
                thin_cards(lod, r)
            else:
                lod = _bake_copy(ob, lod_name, add_dec)
            lod.parent = ob
            lod.matrix_parent_inverse = Matrix.Identity(4)
            lod.matrix_basis = Matrix.Identity(4)
            for k in list(lod.keys()):
                del lod[k]
            lod["uw_lod"] = i
            if dists and len(dists) > i:
                lod["uw_visibility_range"] = [float(dists[i - 1]), float(dists[i])]
            t = _clean_lod_mesh(lod)
            if t == 0:
                # Decimation collapsed this LOD to nothing (e.g. thin hair/beard cards): drop it
                # instead of emitting an empty / shard node ("gestreckte/zersplitterte LOD-Shards").
                bpy.data.objects.remove(lod, do_unlink=True)
                try:
                    bpy.data.meshes.remove(lod.data)
                except Exception:
                    pass
                continue
            levels.append({"name": lod_name, "level": i, "ratio": r, "triangles": t})
        made.append({"object": ob.name, "levels": levels})
        print(f"[UWP] LODs {ob.name}: " + ", ".join(f"LOD{l['level']}={l['triangles']}" for l in levels))
    return made


def _hull_object(name, points, root, max_verts, issues):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    for p in points:
        bm.verts.new(p)
    res = bmesh.ops.convex_hull(bm, input=bm.verts, use_existing_faces=False)
    bmesh.ops.delete(bm, geom=list(set(res["geom_interior"]) | set(res["geom_unused"])), context="VERTS")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    # Decimate is approximate (64 asked -> 65 came out, T-PIPE-06): shrink the ratio until the
    # hull really is within the convex_max_vertices budget.
    ratio = max_verts / max(len(me.vertices), 1)
    for _attempt in range(8):
        if len(me.vertices) <= max_verts:
            break
        m = ob.modifiers.new("UW_Decimate", "DECIMATE")
        m.ratio = max(0.02, ratio)
        ratio *= 0.92
        dg = bpy.context.evaluated_depsgraph_get()
        dec = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
        ob.modifiers.clear()
        pts = [v.co.copy() for v in dec.vertices]
        bpy.data.meshes.remove(dec)
        bm = bmesh.new()
        for p in pts:
            bm.verts.new(p)
        res = bmesh.ops.convex_hull(bm, input=bm.verts)
        bmesh.ops.delete(bm, geom=list(set(res["geom_interior"]) | set(res["geom_unused"])), context="VERTS")
        bm.to_mesh(me)
        bm.free()
    if len(me.vertices) > max_verts:
        issues.warn("COLLISION_BUDGET", f"convex hull still {len(me.vertices)} verts > {max_verts} after decimation", name)
    _parent_world(ob, root)
    return ob


def _parent_world(ob, root):
    if root is not None:
        ob.parent = root
        ob.matrix_parent_inverse = root.matrix_world.inverted()


def _world_points(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for ob in objs:
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        pts.extend(ev.matrix_world @ v.co for v in me.vertices)
        ev.to_mesh_clear()
    return pts


def generate_collision(ctx, mode):
    """mode: box | convex | trimesh | none. Skipped when authored collision exists."""
    sc = bpy.context.scene
    name = ctx.asset_name
    root = sc.objects.get(name)
    existing = [o.name for o in sc.objects if S.is_collision(o)]
    if mode == "none":
        return {"mode": "none", "generated": [], "existing": existing}
    if existing and not ctx.opts.force_collision:
        ctx.issues.info("COLLISION_AUTHORED", f"authored collision kept, nothing generated: {existing}")
        return {"mode": "authored", "generated": [], "existing": existing}
    srcs = S.visible_meshes(sc)
    if not srcs:
        ctx.issues.warn("COLLISION_NO_SOURCE", "no visible meshes to build collision from")
        return {"mode": mode, "generated": [], "existing": existing}
    # Hull-type proxies (box/convex) may use the lowest LOD (fewer points, same hull).
    # A TRIMESH proxy must come from LOD0: decimation closes openings - the M01 garage's
    # LOD2-derived collision sealed the roll-up door shut (B-PT-02, T-BUILD-02).
    low = []
    for ob in srcs:
        lods = sorted((c for c in ob.children if S.lod_level(c.name) > 0), key=lambda c: S.lod_level(c.name))
        low.append(lods[-1] if (lods and mode != "trimesh") else ob)
    with S.rest_pose(sc):
        pts = _world_points(low)
    made = []
    if mode == "box":
        lo = [min(p[i] for p in pts) for i in range(3)]
        hi = [max(p[i] for p in pts) for i in range(3)]
        corners = [(x, y, z) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]
        ob = _hull_object(f"UCX_{name}-convcolonly", corners, root, 8, ctx.issues)
        made.append(ob)
    elif mode == "convex":
        ob = _hull_object(f"UCX_{name}-convcolonly", pts, root, ctx.cfg.get("convex_max_vertices") or 64, ctx.issues)
        made.append(ob)
    elif mode == "trimesh":
        for i, src in enumerate(low):
            base = S.split_hint(src.name)[0]
            ob = _bake_copy(src, f"UCX_{base}-colonly")
            for k in list(ob.keys()):
                del ob[k]
            mw = src.matrix_world.copy()
            ob.data.materials.clear()
            ob.parent = None
            ob.matrix_world = mw
            # bake world transform into the mesh, then parent to root
            ob.data.transform(ob.matrix_world)
            ob.matrix_world = Matrix.Identity(4)
            _parent_world(ob, root)
            made.append(ob)
    else:
        raise ValueError(f"unknown collision mode {mode}")
    out = []
    for ob in made:
        ob.data.name = ob.name
        out.append({"name": ob.name, "vertices": len(ob.data.vertices), "triangles": _tris(ob.data)})
        print(f"[UWP] collision {ob.name}: {len(ob.data.vertices)} verts")
    return {"mode": mode, "generated": out, "existing": existing}


def check_collision_micro_lips(ctx, max_lip_m=0.02, min_lip_m=0.0005):
    """T-BUILD-02 bug B-PT-01: a near-vertical collision face lower than the character
    controller's step threshold (2 cm, PlayerController.step_min_height) is a "micro-lip": the
    cylinder (TD-011) snags on it and stops dead. The road kit's 4 mm paint stripes inside the
    trimesh collision did exactly that. Walkable collision must be coplanar or a real step.
    Returns a list of {object, height_m, at} findings; each one is reported as an error."""
    import bmesh
    findings = []
    sc = bpy.context.scene
    for ob in sc.objects:
        if not S.is_collision(ob):
            continue
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.transform(ob.matrix_world)
        bm.normal_update()
        for f in bm.faces:
            if f.calc_area() < 1e-8 or abs(f.normal.z) > 0.2:
                continue                      # floor/ceiling-like faces are fine
            zs = [v.co.z for v in f.verts]
            h = max(zs) - min(zs)
            if min_lip_m < h < max_lip_m:
                c = f.calc_center_median()
                findings.append({"object": ob.name, "height_m": round(h, 4),
                                 "at": [round(c.x, 3), round(c.y, 3), round(c.z, 3)]})
        bm.free()
    for fd in findings[:8]:
        ctx.issues.error("COLLISION_MICRO_LIP",
                         f"{fd['height_m'] * 1000:.1f} mm vertical collision face at {fd['at']} snags the player "
                         f"(walkable collision must be coplanar or >= {max_lip_m * 100:.0f} cm; author a flat UCX_ proxy)",
                         fd["object"])
    if len(findings) > 8:
        ctx.issues.error("COLLISION_MICRO_LIP", f"... {len(findings) - 8} more micro-lip faces", findings[8]["object"])
    return findings


def check_lod_and_collision_budgets(ctx, lods, col, lod_skipped):
    """T-PIPE-05/06: TD-012 budgets after generation. LOD<n> above its fraction of the LOD0 budget
    and trimesh/authored collision above its triangle budget are reported (warning in the dev
    profile = error in --strict / --profile gate). The gate profile also REQUIRES LODs and
    collision for the categories in gate_profile (an asset without them cannot be production-ready)."""
    from . import config as C
    cfg = ctx.cfg
    top = C.Config.top(ctx.category)
    gate = getattr(ctx.opts, "profile", "dev") == "gate"
    gp = cfg.get("gate_profile") or {}
    budget = cfg.max_triangles(ctx.budget_key) if ctx.budget_key else None
    frac = cfg.get("lod_triangle_fraction_max") or {}
    n_levels = 0
    for entry in lods or []:
        for lv in entry.get("levels", []):
            if lv["level"] == 0:
                continue
            n_levels += 1
            f = frac.get("LOD%d" % lv["level"])
            if budget and f and lv["triangles"] > budget * float(f):
                ctx.issues.warn("LOD_BUDGET", f"{lv['name']}: {lv['triangles']} tris > {f:.0%} of the {budget} budget",
                                lv["name"])
    # LODs are pointless below lod_min_triangles (a 60-tri road slab): only required above it.
    lod_min = int(cfg.get("lod_min_triangles") or 64)
    sc0 = bpy.context.scene
    lod0_tris = sum(_tris(o.data) for o in sc0.objects if o.type == "MESH" and not S.is_collision(o)
                    and S.lod_level(o.name) == 0)
    if gate and top in gp.get("lod_required", []) and n_levels == 0 and lod0_tris >= lod_min:
        ctx.issues.error("LOD_MISSING", "release gate: LOD1+ required for %s (TD-012; skipped=%s)" % (top, lod_skipped),
                         ctx.asset_name)
    cb = cfg.get("collision_budget") or {}
    tri_max = (cb.get("trimesh_max_triangles") or {}).get(top)
    sc = bpy.context.scene
    col_objs = [o for o in sc.objects if S.is_collision(o)]
    for o in col_objs:
        hint = S.split_hint(o.name)[1]
        t = _tris(o.data)
        if hint in ("-convcolonly", "-convcol"):
            if len(o.data.vertices) > int(cb.get("convex_max_vertices", 64)):
                ctx.issues.warn("COLLISION_BUDGET", f"convex proxy {len(o.data.vertices)} verts > {cb.get('convex_max_vertices', 64)}", o.name)
        elif tri_max is not None and t > int(tri_max):
            ctx.issues.warn("COLLISION_BUDGET", f"trimesh proxy {t} tris > {tri_max} for {top}", o.name)
    if gate and top in gp.get("collision_required", []) and not col_objs:
        ctx.issues.error("COLLISION_MISSING", "release gate: collision proxy required for %s" % top, ctx.asset_name)


def check_anim_report(ctx, out_dir):
    """T-PIPE-06 A-13: the character builder MEASURES foot sliding per locomotion clip and writes
    it to <asset>.anim_report.json - but nothing compared it with a budget (Jason: 4.86 cm vs the
    1 cm of master prompt §6.3). Warning in dev, error in --profile gate / --strict."""
    import json as _json
    import os as _os
    path = _os.path.join(out_dir, ctx.asset_name + ".anim_report.json")
    if not _os.path.isfile(path):
        return None
    rep = _json.load(open(path))
    limit = float((ctx.cfg.get("animation") or {}).get("foot_slide_max_m", 0.01))
    worst = {}
    for clip, info in (rep.get("clips") or {}).items():
        sl = info.get("foot_sliding_m")
        if sl is not None and float(sl) > limit:
            worst[clip] = float(sl)
    for clip, sl in sorted(worst.items(), key=lambda kv: -kv[1])[:6]:
        ctx.issues.warn("ANIM_FOOT_SLIDE", f"{clip}: foot sliding {sl * 100:.2f} cm > {limit * 100:.1f} cm", clip)
    return {"report": path, "limit_m": limit, "over_budget": worst}
