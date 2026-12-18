extends SceneTree
## T-FX-02 (C3) - flipbook / sprite-sheet effects replace the T-FX-01 gradient discs.
##   sheets (Assets/FX/Textures, from `Tools/uwp build-fx-textures`):
##     * size and frame grid match fx_textures.json; every cell border is transparent (no bleeding
##       between flipbook cells, also not in the first mip levels)
##     * the fire sheet loops seamlessly (last -> first frame no bigger a jump than frame -> frame)
##     * smoke grows over its sheet; the explosion starts as hot fire and ends as smoke
##     * spark streak: head at the top; muzzle side cones point up (velocity-aligned quads), stars centred
##   scenes (Scenes/FX, from build_fx.gd), checked on spawned effects:
##     * every layer that the build_fx table gives a "tex" draws that sheet with the add / mix
##       particle shader, its frame grid, animated (cross-faded) or one random frame as declared,
##       velocity alignment, soft-particle distance, HDR intensity for additive layers, no shadows
##     * no effect except FX_Rain still draws an untextured gradient disc
## Negative control: UW_FX_SABOTAGE=notex (debug builds) -> FXEffect drops the sheets -> FAIL.

const TEX_DIR := "res://Assets/FX/Textures/"
const SHADER_ADD := "res://Scripts/fx/spatial_fx_particle_add.gdshader"
const SHADER_MIX := "res://Scripts/fx/spatial_fx_particle_mix.gdshader"
const BORDER_PX := 2
const BORDER_ALPHA_MAX := 0.03

var failures: PackedStringArray = []
var meta: Dictionary = {}

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run()

func _run() -> void:
	print("[GPTEST] == FX flipbooks (T-FX-02)")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(TEX_DIR + "fx_textures.json"))
	check(parsed is Dictionary and (parsed as Dictionary).size() >= 11, "fx_textures.json lists the 7 particle sheets + 4 bullet-hole decal maps")
	if not parsed is Dictionary:
		_finish()
		return
	meta = parsed
	_sheets()
	await _scenes()
	_finish()

func _finish() -> void:
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)

# ---------------------------------------------------------------- sheets

func _img(id: String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(TEX_DIR + id + ".png"))

func _cells(id: String) -> Array:
	var img := _img(id)
	var m: Dictionary = meta[id]
	var fh := int(m["frames_h"])
	var fv := int(m["frames_v"])
	var cw := img.get_width() / fh
	var ch := img.get_height() / fv
	var out := []
	for r in fv:
		for c in fh:
			out.append(img.get_region(Rect2i(c * cw, r * ch, cw, ch)))
	return out

func _border_alpha(cell: Image) -> float:
	var w := cell.get_width()
	var h := cell.get_height()
	var mx := 0.0
	for y in h:
		for x in w:
			if x < BORDER_PX or y < BORDER_PX or x >= w - BORDER_PX or y >= h - BORDER_PX:
				mx = maxf(mx, cell.get_pixel(x, y).a)
	return mx

## alpha-weighted mean of a measure over a cell, sampled every `step` px
func _stats(cell: Image, step := 2) -> Dictionary:
	var w := cell.get_width()
	var h := cell.get_height()
	var cover := 0
	var n := 0
	var top := 0.0
	var bottom := 0.0
	var side := 0.0
	var hot := 0
	var cx := 0.0
	var asum := 0.0
	for y in range(0, h, step):
		for x in range(0, w, step):
			var p := cell.get_pixel(x, y)
			n += 1
			if p.a > 0.05:
				cover += 1
			if p.a > 0.5 and p.r - p.b > 0.3:
				hot += 1
			var lum := p.a * (p.r + p.g + p.b) / 3.0
			if y < h / 2:
				top += lum
			else:
				bottom += lum
			if x < w / 8 or x >= w - w / 8:
				side += p.a
			cx += p.a * (float(x) / w)
			asum += p.a
	return {"cover": float(cover) / n, "top": top, "bottom": bottom, "side": side / maxf(asum, 1e-6),
			"hot": float(hot) / n, "cx": cx / maxf(asum, 1e-6)}

func _diff(a: Image, b: Image, step := 4) -> float:
	var d := 0.0
	var n := 0
	for y in range(0, a.get_height(), step):
		for x in range(0, a.get_width(), step):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			d += absf(p.a - q.a) + (absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b)) / 3.0
			n += 1
	return d / n

func _sheets() -> void:
	for id in meta:
		var m: Dictionary = meta[id]
		var img := _img(id)
		var size: Array = m["size"]
		check(img != null and img.get_width() == int(size[0]) and img.get_height() == int(size[1])
				and img.get_width() % int(m["frames_h"]) == 0 and img.get_height() % int(m["frames_v"]) == 0,
				"%s: %dx%d sheet, %dx%d frames" % [id, int(size[0]), int(size[1]), int(m["frames_h"]), int(m["frames_v"])])
		if String(m.get("kind", "")) == "decal_normal":
			continue                       # a normal map is opaque by design (alpha 1)
		var worst := 0.0
		var empty := 0
		var cells := _cells(id)
		for cell in cells:
			worst = maxf(worst, _border_alpha(cell))
			if _stats(cell, 4)["cover"] <= 0.0:
				empty += 1
		check(worst < BORDER_ALPHA_MAX, "%s: every cell border transparent (max alpha %.3f < %.2f)" % [id, worst, BORDER_ALPHA_MAX])
		check(empty <= cells.size() / 16, "%s: %d of %d frames empty (<= 1/16)" % [id, empty, cells.size()])
	# fire loops seamlessly
	var fire := _cells("T_FX_Fire_8x8")
	var step_sum := 0.0
	for i in range(1, fire.size()):
		step_sum += _diff(fire[i - 1], fire[i])
	var step_mean := step_sum / (fire.size() - 1)
	var wrap := _diff(fire[fire.size() - 1], fire[0])
	check(wrap <= step_mean * 1.5, "fire loop seamless: last->first %.4f <= 1.5 x frame->frame %.4f" % [wrap, step_mean])
	# smoke grows, explosion turns from fire to smoke
	var smoke := _cells("T_FX_Smoke_8x8")
	var s0: float = _stats(smoke[0])["cover"]
	var s24: float = _stats(smoke[24])["cover"]
	check(s24 > s0 * 1.3, "smoke puff grows: cover frame 24 %.3f > 1.3 x frame 0 %.3f" % [s24, s0])
	var ex := _cells("T_FX_Explosion_8x8")
	var hot_early := 0.0
	for f in range(0, 16, 2):
		hot_early = maxf(hot_early, _stats(ex[f])["hot"])
	var h60: float = _stats(ex[60])["hot"]
	check(hot_early > 0.1 and h60 < 0.01, "explosion: hot fire in frames 0-15 (%.3f > 0.1), smoke at frame 60 (%.3f < 0.01)" % [hot_early, h60])
	# streak head at the top
	var st := _stats(_img("T_FX_Streak"))
	check(st["top"] > st["bottom"] * 1.5, "spark streak: head (bright) at the top %.1f vs %.1f" % [st["top"], st["bottom"]])
	# muzzle: stars centred, side cones vertical (narrow, nothing at the left/right edge)
	var mz := _cells("T_FX_Muzzle_2x2")
	for i in [0, 1]:
		var s := _stats(mz[i])
		check(absf(s["cx"] - 0.5) < 0.06, "muzzle star %d centred (x %.2f)" % [i, s["cx"]])
	for i in [2, 3]:
		var s := _stats(mz[i])
		check(s["side"] < 0.03 and absf(s["cx"] - 0.5) < 0.06 and s["bottom"] > s["top"],
				"muzzle cone %d points up from a bright base (side alpha %.3f, x %.2f, base %.1f > tip %.1f)" % [i, s["side"], s["cx"], s["bottom"], s["top"]])
	# side cones are a flame plume, not a column: widest just ahead of the muzzle, ragged tapering tip,
	# base off the cell edge (first version: straight-sided columns of rings cut flat at the cell bottom)
	for i in [2, 3]:
		var prof := _row_widths(mz[i])
		check(prof["bottom"] < 0.02, "muzzle cone %d starts off the cell bottom (bottom rows width %.3f)" % [i, prof["bottom"]])
		check(prof["tip"] < prof["max"] * 0.45 and prof["argmax"] > 0.45, "muzzle cone %d tapers to the tip (tip %.3f < 0.45 x max %.3f, widest at %.2f from the top)" % [i, prof["tip"], prof["max"], prof["argmax"]])
	# bullet holes read on concrete: black core, a LIGHT ring of freshly spalled material, darker dust halo
	# (first version: the crater was darker than the wall, so holes read as tiny black dots in engine)
	for id in meta:
		if String(meta[id].get("kind", "")) != "decal_albedo":
			continue
		var img := _img(id)
		var core := _radial(img, 0.0, 0.06)
		var ring := _radial(img, 0.18, 0.3)
		var halo := _radial(img, 0.55, 0.8)
		check(core["lum"] < 0.12 and core["a"] > 0.9, "%s: opaque black core (lum %.2f, alpha %.2f)" % [id, core["lum"], core["a"]])
		check(ring["lum"] > 0.6 and ring["a"] > 0.6, "%s: light spalled ring (lum %.2f > 0.6, alpha %.2f)" % [id, ring["lum"], ring["a"]])
		check(halo["lum"] < ring["lum"] - 0.2, "%s: dust halo darker than the ring (%.2f vs %.2f)" % [id, halo["lum"], ring["lum"]])

## Width profile of a sprite: fraction of each row with alpha > 0.15. bottom = mean of the last 6 % of
## rows, tip = mean of rows 8-25 % from the top, max/argmax (0 top .. 1 bottom) over all rows.
func _row_widths(cell: Image) -> Dictionary:
	var w := cell.get_width()
	var h := cell.get_height()
	var rows: Array[float] = []
	for y in h:
		var c := 0
		for x in w:
			if cell.get_pixel(x, y).a > 0.15:
				c += 1
		rows.append(float(c) / w)
	var mx := 0.0
	var arg := 0
	for y in h:
		if rows[y] > mx:
			mx = rows[y]
			arg = y
	var bottom := 0.0
	for y in range(int(h * 0.94), h):
		bottom += rows[y]
	var tip := 0.0
	for y in range(int(h * 0.08), int(h * 0.25)):
		tip += rows[y]
	return {"bottom": bottom / (h - int(h * 0.94)), "tip": tip / (int(h * 0.25) - int(h * 0.08)), "max": mx, "argmax": float(arg) / h}

## alpha-weighted mean colour luminance and mean alpha in the annulus r0..r1 (fractions of the half size)
func _radial(img: Image, r0: float, r1: float) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var lum := 0.0
	var asum := 0.0
	var n := 0
	for y in h:
		for x in w:
			var r := Vector2((x + 0.5) / w * 2.0 - 1.0, (y + 0.5) / h * 2.0 - 1.0).length()
			if r < r0 or r >= r1:
				continue
			var p := img.get_pixel(x, y)
			lum += p.a * (p.r + p.g + p.b) / 3.0
			asum += p.a
			n += 1
	return {"lum": lum / maxf(asum, 1e-6), "a": asum / maxi(n, 1)}

# ---------------------------------------------------------------- scenes

func _scenes() -> void:
	var table: Dictionary = (load("res://Scripts/tools/build_fx.gd") as GDScript).get_script_constant_map()["FX"]
	var holder := Node3D.new()
	root.add_child(holder)
	await physics_frame
	var textured := 0
	for id in table:
		var fx := FXEffect.spawn(id, holder, Transform3D.IDENTITY)
		check(fx != null, "%s spawns" % id)
		if fx == null:
			continue
		await process_frame
		var discs := 0
		for L in table[id]["layers"]:
			var extra: Dictionary = L[10]
			var p := fx.get_node_or_null(String(L[0])) as GPUParticles3D
			if p == null:
				check(false, "%s/%s layer exists" % [id, L[0]])
				continue
			var mat: Material = p.draw_pass_1.surface_get_material(0) if p.draw_pass_1 != null and p.draw_pass_1.get_surface_count() > 0 else null
			if not extra.has("tex"):
				discs += 1
				continue
			textured += 1
			_layer(id, p, mat, L, extra)
		check(discs == 0 or id == "FX_Rain", "%s: %d untextured gradient-disc layer(s) left (only FX_Rain may keep its streaks)" % [id, discs])
		fx.free()
	check(textured >= 22, "%d textured layers checked (>= 22)" % textured)
	# the muzzle star is the gas disc at the muzzle plane: seen from behind/front, gone from the side
	# (from the side a flash reads as the forward plume = the Cone layer). First version: a radial
	# star billboard from every angle, 15 cm in front of the muzzle.
	var flash: Array = (table["FX_MuzzleFlash"]["layers"] as Array).filter(func(L): return L[0] == "Flash")
	check(flash.size() == 1 and float(flash[0][10].get("axis_fade", 0.0)) >= 0.9, "FX_MuzzleFlash/Flash fades out when seen from the side (axis_fade)")
	# the side plume must be drawn from the first frame: a velocity-aligned quad has no direction until the
	# particle has moved (first version: the plume appeared one frame after the shot, i.e. never at 30 fps)
	var cone: Array = (table["FX_MuzzleFlash"]["layers"] as Array).filter(func(L): return L[0] == "Cone")
	check(cone.size() == 1 and bool(cone[0][10].get("axis", false)) and not bool(cone[0][10].get("align", false)),
			"FX_MuzzleFlash/Cone is an axis billboard along the barrel, not velocity-aligned")
	check(flash.size() == 1 and (flash[0][4] as Vector2).y <= 1.0, "FX_MuzzleFlash/Flash stays at the muzzle (max speed %.1f m/s <= 1)" % (flash[0][4] as Vector2).y if flash.size() == 1 else "FX_MuzzleFlash/Flash exists")
	holder.queue_free()

func _layer(id: String, p: GPUParticles3D, mat: Material, L: Array, extra: Dictionary) -> void:
	var name := "%s/%s" % [id, L[0]]
	var tex_id: String = extra["tex"]
	var m: Dictionary = meta.get(tex_id, {})
	var sm := mat as ShaderMaterial
	if sm == null or sm.shader == null:
		check(false, "%s draws sheet %s with a particle shader (no ShaderMaterial)" % [name, tex_id])
		return
	var want_shader := SHADER_ADD if String(m.get("blend", "")) == "add" else SHADER_MIX
	var tex := sm.get_shader_parameter("sheet_texture") as Texture2D
	check(sm.shader.resource_path == want_shader and tex != null and tex.resource_path == TEX_DIR + tex_id + ".png",
			"%s draws %s with %s" % [name, tex_id, want_shader.get_file()])
	check(int(sm.get_shader_parameter("frames_h")) == int(m.get("frames_h", -1)) and int(sm.get_shader_parameter("frames_v")) == int(m.get("frames_v", -1)),
			"%s frame grid %sx%s" % [name, sm.get_shader_parameter("frames_h"), sm.get_shader_parameter("frames_v")])
	var pm := p.process_material as ParticleProcessMaterial
	if extra.has("frames"):
		var fr: Array = extra["frames"]
		check(pm.anim_speed_max == 0.0 and is_equal_approx(pm.anim_offset_min, float(fr[0])) and is_equal_approx(pm.anim_offset_max, float(fr[1]))
				and not bool(sm.get_shader_parameter("frame_blend")),
				"%s keeps one random frame in [%.2f, %.2f]" % [name, fr[0], fr[1]])
	elif int(m.get("frames_h", 1)) * int(m.get("frames_v", 1)) > 1:
		check(pm.anim_speed_min > 0.0 and bool(sm.get_shader_parameter("frame_blend")),
				"%s plays its flipbook (speed %.2f, cross-faded)" % [name, pm.anim_speed_min])
	var ab: Variant = sm.get_shader_parameter("axis_billboard")
	if extra.get("axis", false):
		check(ab == true and not bool(sm.get_shader_parameter("billboard")) and p.transform_align == GPUParticles3D.TRANSFORM_ALIGN_DISABLED,
				"%s quads lie along the emitter axis, turned to the camera (axis billboard, no velocity dependency)" % name)
	else:
		check(ab == false, "%s is not an axis billboard" % name)
	if extra.get("align", false):
		check(p.transform_align == GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY and not bool(sm.get_shader_parameter("billboard")),
				"%s quads follow the velocity" % name)
	elif not extra.get("axis", false):
		check(bool(sm.get_shader_parameter("billboard")), "%s faces the camera" % name)
	if extra.has("soft"):
		check(is_equal_approx(float(sm.get_shader_parameter("soft_distance")), float(extra["soft"])) and float(extra["soft"]) > 0.0,
				"%s soft particle fade %.2f m" % [name, float(extra["soft"])])
	var af: Variant = sm.get_shader_parameter("axis_fade")
	check(af != null and is_equal_approx(float(af), float(extra.get("axis_fade", 0.0))),
			"%s axis fade %.1f wired to the shader" % [name, float(extra.get("axis_fade", 0.0))])
	if String(m.get("blend", "")) == "add":
		check(float(sm.get_shader_parameter("intensity")) >= 1.0, "%s additive HDR intensity %.1f >= 1" % [name, float(sm.get_shader_parameter("intensity"))])
	check(p.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts no shadow" % name)
	# a sheet whose sprite fills less of its cell than the old disc gets a bigger quad (same apparent size)
	var q := p.draw_pass_1 as QuadMesh
	var qs := float(m.get("quad_scale", 0.0))
	check(q != null and qs >= 1.0 and is_equal_approx(q.size.x, qs),
			"%s quad width %.2f = sheet quad_scale %.2f" % [name, q.size.x if q != null else -1.0, qs])
