extends SceneTree
## T-OW-06 - day/night cycle: the clock runs, the sun follows the calibrated presets, the graded
## environment switches, street lamps light up at night and go out by day, the HUD shows the time.
## Negative control (manual): UW_TOD_SABOTAGE=1 freezes the clock -> FAIL (time runs).
const HZ := 60.0
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _initialize() -> void:
	_run()

func _first_window(w: WorldRoot) -> ShaderMaterial:
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	for cell in streamer.loaded.values():
		for node in cell.get_node("Buildings").find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(i) as ShaderMaterial
				if mat != null and mat.shader == streamer.windows.GLASS:
					return mat
	return null

func _run() -> void:
	print("[GPTEST] == time of day (T-OW-06)")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(3.0)
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	var sun := w.get_node("Lighting/Sun") as DirectionalLight3D
	var we := w.get_node("Lighting/WorldEnvironment") as WorldEnvironment
	var h0 := tod.hour
	tod.day_minutes = 0.4                      # one game hour per real second
	await seconds(3.0)
	check(fposmod(tod.hour - h0, 24.0) > 2.0, "the clock runs (%.2f h -> %.2f h)" % [h0, tod.hour])
	tod.day_minutes = 1.0e6                     # hold still for the checks
	tod.set_hour(12.5)
	check(tod.env_preset == "midday" and sun.light_energy > 2.0 and -sun.rotation_degrees.x > 55.0,
		"midday: high sun (%.0f deg, energy %.2f), env %s" % [-sun.rotation_degrees.x, sun.light_energy, tod.env_preset])
	check(sun.light_specular > 0.9, "a clear sun glints in glass and chrome (%.2f)" % sun.light_specular)
	WorldLayout.city = "NY"
	tod.apply()
	check(sun.light_specular < 0.15, "nobody mirrors a sun that stands behind clouds: Brooklyn's day %.2f" % sun.light_specular)
	WorldLayout.city = "LA"
	tod.apply()
	tod.set_hour(18.4)
	check(tod.preset_a == "midday" and tod.preset_b == "golden_hour" and -sun.rotation_degrees.x < 30.0,
		"evening: the sun sinks toward the golden hour (%.0f deg)" % -sun.rotation_degrees.x)
	check(sun.rotation_degrees.y > 220.0, "the evening sun stands in the west (azimuth %.0f)" % sun.rotation_degrees.y)
	var window := _first_window(w)
	tod.set_hour(19.5)
	check(window != null and is_equal_approx(window.get_shader_parameter("night"), 0.5), "LA windows fade halfway through dusk")
	tod.set_hour(23.0)
	check(window != null and is_equal_approx(window.get_shader_parameter("night"), 1.0), "LA windows reach full night lighting")
	await seconds(1.5)
	check(tod.env_preset == "night" and we.environment.adjustment_enabled, "night: graded night environment (%s)" % tod.env_preset)
	check(tod.lit_lamps() >= 6, "street lamps are on around the player at night (%d)" % tod.lit_lamps())
	tod.set_hour(12.0)
	check(window != null and is_zero_approx(window.get_shader_parameter("night")), "window lights go out by day")
	await seconds(1.5)
	check(tod.lit_lamps() == 0, "lamps are off by day (%d)" % tod.lit_lamps())
	var hud := w.get_node("WorldHUD") as WorldHUD
	await seconds(0.2)
	check(hud.clock_label.text.begins_with("12:"), "the HUD shows the time (%s)" % hud.clock_label.text)
	w.queue_free()
	await seconds(0.5)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
