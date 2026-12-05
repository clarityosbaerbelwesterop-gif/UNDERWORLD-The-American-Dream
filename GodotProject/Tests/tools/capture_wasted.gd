extends SceneTree
## T-OW-09 - WASTED and BUSTED titles in engine (lavapipe), plus the hospital exit.
func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(out: String, name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(out.path_join(name))
	print("[WASTED_SHOT] ", name)

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_wasted"
	DirAccess.make_dir_recursive_absolute(out)
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(5)
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6
	w.cash = 1000
	await frames(90)
	var rs := w.get_node("Respawn") as RespawnSystem
	rs.slowmo_seconds = 400.0      # lavapipe renders ~1 fps: hold the slow-motion title long enough for the shot
	var info := DamageInfo.new()
	info.amount = 999.0
	info.base_damage = 999.0
	(w.player.get_node("Health") as DamageReceiver).apply_damage(info)
	var hud := w.get_node("WorldHUD") as WorldHUD
	while hud.title_text() != "WASTED":
		await process_frame
	await frames(3)
	while w.player.visual.one_shot_left > 0.05:     # the fall plays out (slow renderer: state, not time)
		await process_frame
	_shot(out, "wasted.png")
	rs.slowmo_seconds = 0.0
	while rs.busy:
		await process_frame
	await frames(60)
	_shot(out, "hospital_exit.png")
	var wanted := w.get_node("Wanted") as WantedSystem
	wanted.set_level(1, "capture")
	rs.slowmo_seconds = 400.0
	wanted._spawn_cop(w.player.global_position + Vector3(0, 0.2, 6.0))
	for i in 1200:
		await physics_frame
		if hud.title_text() == "BUSTED":
			break
	await frames(3)
	_shot(out, "busted.png")
	Engine.time_scale = 1.0
	quit(0)
