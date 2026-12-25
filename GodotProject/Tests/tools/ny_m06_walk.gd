extends "res://Tests/tools/ny_m06_continue.gd"
## Use a scratch copy of both profile-2 saves from test_la_wings_resume.
## The two-process gate uses -- --straight. The detour reproduces the pre-fix route.
var world: WorldRoot
var story: StoryMissions
var player: PlayerController

func _continue_m06() -> bool:
	if not await super._continue_m06():
		return false
	world = current_scene as WorldRoot
	story = world.get_node("Story") as StoryMissions
	player = world.player
	var hud := world.get_node("WorldHUD") as WorldHUD
	var hp := player.get_node("Health") as DamageReceiver
	var straight := OS.get_cmdline_user_args().has("--straight")
	print("[M06] spawn=", player.global_position, " straight=", straight, " cash=", world.cash, " flags=", world.story_done)
	# Follow the open end of the subway rail west to the road, then turn north.
	if not straight:
		if not await _walk(Vector2(-80.65, 19.0)) or not await _walk(Vector2(-80.65, 12.0)):
			return false
	var marker := story.marker.global_position
	if not await _walk(Vector2(marker.x, marker.z), story.is_active):
		return false
	var started := await _wait(func(): return story.manager != null and story.manager.state == MissionManager.State.RUNNING, 3)
	if not _check(started and story.current.get("id") == "M06_NewYork" and story.manager.current_index == 0
			and hud.objective_label.text == "Pay the landlord for the room.", "M06 landlord objective at %s" % player.global_position):
		return false
	var mm := story.manager
	var room := story.set_root.get_node("Area_Room") as Area3D
	var garage := story.set_root.get_node("Area_Garage") as Area3D
	var completed: Array[int] = []
	mm.objective_completed.connect(func(index: int, _obj: ObjectiveData): completed.append(index))
	var door := room.global_position
	if not await _walk(Vector2(door.x, door.z), func(): return mm.current_index != 0):
		return false
	var cut := await _wait(func(): return is_instance_valid(story.dialogue_cam), 2)
	if not _check(cut and mm.current_index == 1 and completed == [0] and room.overlaps_body(player)
			and story.dialogue_cam.current and hud.letterbox_on() and not player.input_enabled,
			"landlord camera and input lock at %s, cash $%d" % [player.global_position, world.cash]):
		return false
	var back := await _wait(func(): return mm.current_index == 2 and story.dialogue_cam == null, 25)      # T-AUD-04: it lasts as long as its spoken lines, 14.3 s
	if not _check(back and completed == [0, 1] and player.input_enabled and player.camera_rig.camera.current and not hud.letterbox_on()
			and hud.objective_label.text == "Find work: Ozzie's cab garage by the waterfront.",
			"camera and controls returned, garage objective, cash $%d" % world.cash):
		return false
	# Follow the street grid between the two traffic lanes. No AI or traffic overrides.
	for point in [Vector2(-84, 14), Vector2(-84, 168), Vector2(76, 168)]:
		if not await _walk(point):
			return false
	var goal := garage.global_position
	if not await _walk(Vector2(goal.x, goal.z), func(): return world.story_done.has("M06_NewYork")):
		return false
	var saved := SaveGame.read(NY)
	print("[M06] garage=", player.global_position, " HP=", hp.health, " cash=", world.cash, " saved=", saved.get("cash"), " story=", world.story_done)
	if not _check(completed == [0, 1, 2] and not hp.invulnerable and not hp.is_dead and Array(world.story_done) == AFTER + ["M06_NewYork"]
			and saved.get("story") == Array(world.story_done) and saved.get("cash") == world.cash,
			"M06 completed at the garage and persisted on profile 2"):
		return false
	# T-MIS-11: he walks on into the ring of the cab garage and stands there. Nothing starts without him.
	if not await _walk(Vector2(goal.x, goal.z)):
		return false
	var jobs := world.get_node("SideJobs") as SideJobManager
	await _wait(func(): return jobs.is_active(), 8)
	return _check(not jobs.is_active() and not story.is_active() and is_instance_valid(story.marker) and story.marker.is_visible_in_tree()
			and story.marker.name == &"StoryMarker_M07_Brooklyn", "no shift by itself (job '%s'), the marker of M07 is there" % jobs.active.get("id", ""))

func _walk(goal: Vector2, stop := Callable()) -> bool:
	var origin := player.global_position
	var limit := int((origin.distance_to(Vector3(goal.x, origin.y, goal.y)) / 3.5 + 4.0) * 60)
	var way := Vector3(goal.x - origin.x, 0, goal.y - origin.z).normalized()
	var aside := Vector3.ZERO
	var dodge := 0
	for i in limit:
		if stop.is_valid() and stop.call():
			return true
		var offset := Vector3(goal.x - player.global_position.x, 0, goal.y - player.global_position.z)
		if offset.length() < 0.25 or player.is_dead():
			if not stop.is_valid() and not player.is_dead():
				print("[M06] reached ", player.global_position)
				return true
			break
		# He walks in the road: round a car that waits there, as a player would. Walls and props still stop him.
		for k in player.get_slide_collision_count():
			var car := player.get_slide_collision(k).get_collider() as Vehicle
			if car != null and dodge == 0:
				var off := (origin - car.global_position).slide(way) * Vector3(1, 0, 1)
				aside = off.normalized() if off.length() > 0.1 else way.cross(Vector3.UP)
				dodge = 45
				print("[M06] round a car at ", car.global_position)
		dodge = maxi(dodge - 1, 0)
		var stick := player.camera_rig.get_planar_basis().inverse() * (aside if dodge > 0 else offset.normalized())
		Input.action_press("move_right" if stick.x > 0.0 else "move_left", absf(stick.x))
		Input.action_press("move_back" if stick.z > 0.0 else "move_forward", absf(stick.z))
		if offset.length() > 5.0:
			Input.action_press("sprint")
		await physics_frame
		for action in [&"move_left", &"move_right", &"move_back", &"move_forward", &"sprint"]:
			Input.action_release(action)
	print("[M06] blocked from=", origin, " goal=", goal, " feet=", player.global_position, " HP=", player.health.health)
	for i in player.get_slide_collision_count():
		var hit := player.get_slide_collision(i)
		if hit.get_collider() is Node:
			print("[M06] contact=", hit.get_position(), " collider=", hit.get_collider().get_path())
	return false
