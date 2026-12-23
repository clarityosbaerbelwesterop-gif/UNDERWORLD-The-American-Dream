extends SceneTree
## T-LOOK-10 - clouds and stars over the city: every level has them, they follow clock and rain, the
## street haze does not paint over them, and they cost no shadow and no light.
## Negative control: UW_SKY_SABOTAGE=empty (no sky node) | stuck (ignores the weather)
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run.call_deferred()

func _end() -> void:
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)

func _run() -> void:
	for scene in ["res://Scenes/World/LA_World.tscn", "res://Scenes/World/NY_World.tscn"]:
		print("[GPTEST] == ", scene.get_file())
		var w := (load(scene) as PackedScene).instantiate() as WorldRoot
		w.save_slot = ""
		root.add_child(w)
		for i in 30:
			await physics_frame
		var sky := w.find_child("CitySky", true, false) as CitySky
		check(sky != null, "there is a sky")
		if sky == null:
			_end()
			return
		var tod := w.get_node("TimeOfDay") as TimeOfDay
		var rain := w.get_node("Weather") as Weather
		rain.intensity = 0.0
		tod.set_hour(13.0)
		var noon := sky.target()
		tod.set_hour(23.5)
		var night := sky.target()
		check(noon.stars == 0.0 and night.stars > 0.3, "stars at night only (%.2f, %.2f)" % [noon.stars, night.stars])
		check(noon.lit.get_luminance() > night.lit.get_luminance() * 3.0, "clouds are bright by day and dark at night (%.2f, %.2f)" % [noon.lit.get_luminance(), night.lit.get_luminance()])
		tod.set_hour(13.0)
		rain.intensity = 1.0
		check(sky.target().cover > maxf(0.95, noon.cover), "rain closes the sky (%.2f -> %.2f)" % [noon.cover, sky.target().cover])
		var env := (w.get_node("Lighting/WorldEnvironment") as WorldEnvironment).environment
		check(env.fog_sky_affect < 0.6, "the haze leaves the sky its colours (%.2f)" % env.fog_sky_affect)
		check(sky.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no shadow pass for it")
		w.free()
	_end()
