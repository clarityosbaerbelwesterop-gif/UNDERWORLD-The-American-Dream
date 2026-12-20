extends SceneTree
## T-OW-07 - weather: a shower wets the streets (darker, glossier asphalt), rain particles follow the
## camera, the key light dims and fog thickens, traffic slows, fewer people outside; after the rain
## the streets dry. Negative control (manual): UW_WEATHER_SABOTAGE=1 -> no shower -> FAIL.
## UW_STREAM_SABOTAGE=dry skips wetness when attaching a cell during rain.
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

func _run() -> void:
	print("[GPTEST] == weather (T-OW-07)")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(3.0)
	var wx := w.get_node("Weather") as Weather
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	var tr := w.get_node("Traffic") as TrafficSystem
	var ps := w.get_node("Pedestrians") as PedestrianSystem
	tod.day_minutes = 1.0e6
	tod.set_hour(12.0)
	var sun := w.get_node("Lighting/Sun") as DirectionalLight3D
	var dry_sun := sun.light_energy
	var asphalt := load(WorldLayout.cell_dir() + "Shared/M_World_Asphalt.tres") as StandardMaterial3D
	var dry_rough := asphalt.roughness
	var dry_col := asphalt.albedo_color
	var cruise0 := tr.cruise_speed
	var peds0 := ps.max_peds
	wx.ramp_seconds = 3.0
	wx.set_rain(1.0)
	await seconds(6.0)
	wx.apply_wetness()
	check(wx.raining and wx.intensity > 0.95, "a shower starts (intensity %.2f)" % wx.intensity)
	check(wx.wetness > 0.9 and asphalt.roughness < dry_rough - 0.3 and asphalt.albedo_color.v < dry_col.v,
		"wet streets: asphalt roughness %.2f -> %.2f, darker" % [dry_rough, asphalt.roughness])
	var streamed := _stream_in_rain(w)
	var emitting := wx._parts.filter(func(p): return (p as GPUParticles3D).emitting)
	var cam := w.get_viewport().get_camera_3d()
	check(not emitting.is_empty() and cam != null and wx._fx.global_position.distance_to(cam.global_position) < 15.0,
		"rain particles fall around the camera")
	tod.set_hour(12.0)
	check(sun.light_energy < dry_sun * 0.6, "the sun dims under the clouds (%.2f -> %.2f)" % [dry_sun, sun.light_energy])
	check(tr.cruise_speed < cruise0 and ps.max_peds < peds0, "traffic slows (%.1f -> %.1f m/s), fewer people out (%d -> %d)" % [cruise0, tr.cruise_speed, peds0, ps.max_peds])
	wx.set_rain(0.0)
	wx.dry_seconds = 4.0
	await seconds(8.0)
	wx.apply_wetness()
	check(not wx.raining and wx.wetness < 0.1 and asphalt.roughness > dry_rough - 0.05, "after the rain the streets dry (wetness %.2f)" % wx.wetness)
	check(streamed.albedo_color.is_equal_approx(Color(0.4, 0.7, 0.6)), "drying a late cell retains the facade's original tint")
	w.queue_free()
	await seconds(0.5)
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)

func _stream_in_rain(w: WorldRoot) -> StandardMaterial3D:
	var st := w.get_node("WorldStreamer") as WorldStreamer
	var active := MaterialPass.wet_materials(st)
	var marked := active.filter(func(m): return m.has_meta(&"uw_dry") and is_equal_approx(m.albedo_color.v, m.get_meta(&"uw_dry")[1].v * 0.55))
	check(active.size() > 5 and marked.size() == active.size(), "all eligible materials and surface overrides are wet (%d/%d)" % [marked.size(), active.size()])
	var key := Vector2i(3, 1)
	var cell := (load(WorldLayout.cell_path(key)) as PackedScene).instantiate() as Node3D
	var base := StandardMaterial3D.new()
	base.resource_name = "M_Test_ConcreteWall"
	base.albedo_color = Color(0.8, 0.7, 0.6)
	MaterialPass.wet(base, 1.0)
	var mat := preload("res://Scripts/world/building_variant.gd")._tinted(base, Color(0.5, 1, 1)) as StandardMaterial3D
	MaterialPass.wet(mat, 0.0)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.material_override = mat
	cell.add_child(mesh)
	st._prepare(cell)
	st._publish(key, cell, Time.get_ticks_usec())
	var expected := Color(0.4, 0.7, 0.6).darkened(0.45)
	check(mat.albedo_color.is_equal_approx(expected) and base.albedo_color.is_equal_approx(Color(0.8, 0.7, 0.6).darkened(0.45)),
		"late concrete override inherits rain on publication without changing the shared dry reference")
	return mat
