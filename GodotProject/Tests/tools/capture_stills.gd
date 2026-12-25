extends SceneTree
## T-UI-06 - the pictures of the loading screen, taken in the game itself: people, cars and a lens with depth of field.
## UW_CITY=LA|NY UW_STILLS=1,3 (empty = all) UW_CAPTURE_DIR=...; Forward Plus, not headless. The painted finish is
## Tools/underworld_pipeline/ui/loading_stills.py.
## NY 2 is not shipped (2026-12-25): far headlamps shine through the rifle and the eyes glare. Look before painting it.
##   people: [body or "Jason", x, z, degrees he faces, role]   cars: [model, x, z, degrees, [crew], emergency]
const STILLS := {
	"LA": {
		1: {"hour": 18.55, "eye": [-248.4, 1.1, 93.2], "at": [-251.55, 1.38, 88.15], "fov": 21.5, "focus": 5.5,
			"people": [["Jason", -250.6, 88.6, -5.0, ""]], "cars": [["VH_Muscle_01", -253.9, 84.5, 335.0, [], false]]},
		2: {"hour": 18.9, "eye": [-262.0, 0.9, 166.2], "at": [-268.0, 1.30, 169.6], "fov": 24.0, "focus": 6.5,
			"people": [["SK_NPC_Cop_LA", -267.2, 167.6, 108.0, "police_patrol"], ["SK_NPC_FBI_Tactical", -266.1, 169.95, 128.0, "fbi_tactical"]],
			"cars": [["VH_Police_01", -272.5, 171.0, 70.0, [], true]]},
		3: {"hour": 6.6, "eye": [-307.0, 1.0, 344.0], "at": [-311.6, 1.36, 340.0], "fov": 21.0, "focus": 5.5,
			"people": [["Jason", -311.5, 341.3, 88.0, ""], ["SK_NPC_Sam", -311.0, 339.6, 12.0, ""]], "cars": [["VH_Pickup_01", -317.5, 334.6, 250.0, [], false]]},
		4: {"hour": 19.15, "eye": [-88.2, 0.95, -81.3], "at": [-82.07, 1.30, -83.78], "fov": 26.5, "focus": 7.0,
			"people": [["SK_NPC_Cuervos_Heavy", -84.4, -83.6, -72.0, "enemy_heavy"], ["SK_NPC_Cuervos_Soldier", -83.2, -81.8, -78.0, "enemy_medium"], ["SK_NPC_Cartel_A", -82.6, -85.9, -66.0, "enemy_light"]],
			"cars": [["VH_Van_01", -78.6, -83.6, -90.0, [], false]]},
	},
	"NY": {
		1: {"hour": 17.9, "eye": [-76.4, 1.1, -66.0], "at": [-80.4, 1.36, -72.4], "fov": 13.5, "focus": 7.5,
			"people": [["Jason", -79.6, -72.8, -12.0, ""]], "cars": [["VH_Taxi_NY_01", -86.4, -80.0, 325.0, ["SK_NPC_Civ_Senior_M"], false]]},
		2: {"hour": 19.6, "eye": [-167.4, 1.0, 104.6], "at": [-165.5, 1.32, 98.9], "fov": 19.5, "focus": 8.0,
			"people": [["SK_NPC_Hermandad_Heavy", -165.6, 99.8, -25.0, "enemy_heavy"], ["SK_NPC_Hermandad_Soldier", -164.2, 99.1, -30.0, "enemy_medium"], ["SK_NPC_Hermandad_A", -166.9, 98.6, 5.0, "enemy_light"]],
			"cars": [["VH_Sedan_01", -165.8, 90.4, 35.0, [], false]]},
		3: {"hour": 18.2, "eye": [203.6, 1.0, -83.4], "at": [199.16, 1.40, -87.4], "fov": 21.5, "focus": 8.0,
			"people": [["Jason", 199.03, -87.2, 35.0, ""], ["SK_NPC_Kings_A", 197.95, -86.65, 80.0, ""], ["SK_NPC_Kings_B", 199.65, -88.6, 8.0, ""]], "cars": []},
		4: {"hour": 18.4, "eye": [-222.0, 26.0, 60.0], "at": [-120.0, 5.0, -40.0], "fov": 34.0, "focus": 90.0, "people": [], "cars": []},
	},
}

func frames(n: int) -> void:
	for i in n:
		await physics_frame

## Height of the ground here: people stand on it. A fixed height left them in the air with hanging toes.
func ground(at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, 2.0, at.z), Vector3(at.x, -2.0, at.z), 1)
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		push_error("no ground at %s" % at)
		return 0.0
	return hit.position.y

func _initialize() -> void:
	_run()

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	var city := "NY" if OS.get_environment("UW_CITY") == "NY" else "LA"
	var only := OS.get_environment("UW_STILLS").split(",", false)
	var w := (load("res://Scenes/World/%s_World.tscn" % city) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	RenderingServer.render_loop_enabled = false
	await frames(10)
	(w.get_node("Story") as StoryMissions).set_physics_process(false)
	(w.get_node("TimeOfDay") as TimeOfDay).day_minutes = 1.0e6
	(w.get_node("Story") as StoryMissions).marker.hide()
	w.player.health.invulnerable = true
	WorldMarker.quiet = true
	for h in root.find_children("*", "CanvasLayer", true, false):
		(h as CanvasLayer).hide()
	var traffic := w.get_node("Traffic") as TrafficSystem
	var streamer := w.get_node("WorldStreamer") as WorldStreamer
	for n: int in STILLS[city]:
		if not only.is_empty() and not str(n) in only:
			continue
		var s: Dictionary = STILLS[city][n]
		var stage := Node3D.new()
		w.add_child(stage)
		(w.get_node("TimeOfDay") as TimeOfDay).hour = s.hour
		var here := Vector3(s.at[0], 0.2, s.at[2])
		w.player.global_position = here + Vector3(0, 0, 3)
		await frames(20)
		for i in 600:
			if streamer.settled():
				break
			await physics_frame
		traffic.suspended = true
		for c: Array in s.cars:
			var car := streamer.make_car(c[0], Transform3D(Basis(Vector3.UP, deg_to_rad(c[3])), Vector3(c[1], 0.3, c[2])))
			stage.add_child(car)
			for i in c[4].size():
				CarCrew.seat(car, {"body": c[4][i], "tints": {}, "key": c[4][i]}, null, CarCrew.SEATS.keys()[i])
			var lamps := car.get_node_or_null("Lights") as CarLights
			if lamps != null:
				lamps.emergency = c[5]
				lamps.left_on = s.hour > 18.0 or s.hour < 7.0
		var cast: Array = []
		var jason := false
		for p: Array in s.people:
			var turn := deg_to_rad(p[3])
			if p[0] == "Jason":
				jason = true
				w.player.global_position = Vector3(p[1], 0.25, p[2])
				w.player.facing_yaw = turn
				w.player.velocity = Vector3.ZERO
				continue
			var npc := (load(StoryMissions.GUNMAN if p[4] != "" else StoryMissions.CIV) as PackedScene).instantiate() as NPCController
			CombatDB.cast(npc, p[0], 0, p[4])
			npc.position = Vector3(p[1], ground(Vector3(p[1], 0.0, p[2])), p[2])
			npc.rotation.y = turn
			stage.add_child(npc)
			npc.set_physics_process(false)                 # nobody thinks, nobody draws on Jason: they stand for their portrait
			if npc.weapon != null and p[4] == "":
				npc.weapon.visible = false
			cast.append([npc, npc.position, turn])
		w.player.visual.visible = jason
		for i in 45:
			await physics_frame
			for c: Array in cast:
				var npc := c[0] as NPCController
				npc.visual.set_speed(0.0)
				npc.visual.update_generic(1.0 / 60.0)
				if npc.weapon != null and npc.weapon.visible and not npc.visual.hold_long_gun(npc.weapon, npc.get_forward(), false, 0.0, 1.0 / 60.0):
					npc.visual.hold_pistol(npc.weapon, npc.get_forward())
		for c: Array in cast:
			c[0].process_mode = Node.PROCESS_MODE_DISABLED
		var cam := Camera3D.new()
		stage.add_child(cam)
		cam.fov = s.fov
		cam.global_position = Vector3(s.eye[0], s.eye[1], s.eye[2])
		cam.look_at(Vector3(s.at[0], s.at[1], s.at[2]))
		var lens := CameraAttributesPractical.new()
		lens.dof_blur_far_enabled = true
		lens.dof_blur_far_distance = float(s.focus) + 4.0
		lens.dof_blur_far_transition = 30.0
		lens.dof_blur_amount = 0.07
		cam.attributes = lens
		cam.make_current()
		await frames(40)
		paused = true
		RenderingServer.render_loop_enabled = true
		for f in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, city, n])
		RenderingServer.render_loop_enabled = false
		paused = false
		var faces := []                                    # where the brush has to be fine: [x, y, half the width], 0..1
		for who: Node3D in cast.map(func(c: Array) -> Node3D: return c[0]) + ([w.player] if jason else []):
			var head := DialogueDirector.head_of(who)
			var at := cam.unproject_position(head) / root.get_visible_rect().size
			var edge := cam.unproject_position(head + cam.global_basis.x * 0.17) / root.get_visible_rect().size
			faces.append([at.x, at.y, absf(edge.x - at.x)])
		FileAccess.open("%s/%s_%d.json" % [out, city, n], FileAccess.WRITE).store_string(JSON.stringify(faces))
		print("[STILLS] ", city, " ", n)
		stage.queue_free()
		w.player.visual.visible = true
		await frames(5)
	print("[STILLS] done")
	quit()
