extends SceneTree
## T-OW-05 - chapter 2 stations 10-16 (The Farm, Revenge, Taken, Gold Depot, Revelation, Finale,
## Four Years Later) played objective by objective by a generic autopilot over the real
## MissionManager: areas are reached, enemy groups taken down (they must be awake), crates carried
## and loaded, wanted levels shaken off. Ends on THE END.
## Negative control (manual): UW_STORY_SABOTAGE=1 -> no mission starts -> FAIL.
const HZ := 60.0
var failures: PackedStringArray = []
var w: WorldRoot
var story: StoryMissions

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _wait_until(cond: Callable, max_s: float) -> bool:
	for i in int(max_s * HZ):
		if cond.call():
			return true
		await physics_frame
	return cond.call()

func _initialize() -> void:
	_run()

func _put(p: Vector3) -> void:
	if w.player.vehicle != null:
		var car := w.player.vehicle as Node3D
		car.global_transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.6, 0))
		if car is RigidBody3D:
			(car as RigidBody3D).linear_velocity = Vector3.ZERO
	else:
		w.player.global_position = p + Vector3(0, 0.3, 0)
		w.player.velocity = Vector3.ZERO

func _exit_car() -> void:
	var v := w.player.vehicle as Vehicle
	if v == null:
		return
	v.global_transform = Transform3D(Basis.IDENTITY, WorldLayout.node_pos(4, 4) + Vector3(0, 0.6, 0))
	v.linear_velocity = Vector3.ZERO
	await seconds(1.5)
	v.request_exit()
	await _wait_until(func(): return w.player.vehicle == null, 6.0)
	await seconds(0.6)

func _kill(g: StringName) -> int:
	var n := 0
	for f in get_nodes_in_group(g):
		var hp := f.get_node_or_null("Health") as DamageReceiver
		if hp != null and not hp.is_dead:
			var info := DamageInfo.new()
			info.amount = 999.0
			info.base_damage = 999.0
			info.source = w.player
			hp.apply_damage(info)
			n += 1
	return n

## Completes the current objective the way a player would (teleporting instead of travelling).
func _play_objective(obj: ObjectiveData) -> void:
	var m := story.manager
	var target := m.level.get_node_or_null(obj.target_path) if not obj.target_path.is_empty() else null
	match obj.kind:
		ObjectiveData.Kind.REACH, ObjectiveData.Kind.ENTER_AREA:
			if target is Vehicle:
				await _exit_car()
				_put((target as Node3D).global_position + Vector3(0, 0, 2.6))
				await seconds(0.6)
				(target as Vehicle).enter(w.player)
			elif target is Node3D:
				_put((target as Node3D).global_position)
		ObjectiveData.Kind.SURVIVE:
			await seconds(0.5)
			var g := get_nodes_in_group(obj.target_group)
			var awake := g.filter(func(n): return (n as Node3D).visible and (not (n is MissionEnemy) or (n as MissionEnemy).active))
			check(g.size() > 0 and awake.size() == g.size(), "%s: %d awake enemies in '%s'" % [story.current.get("id", ""), awake.size(), obj.target_group])
			_kill(obj.target_group)
		ObjectiveData.Kind.INTERACT:
			await _exit_car()
			_put((target as Node3D).global_position + Vector3(0, 0, -1.0))
			await seconds(0.8)
			w.player.try_interact()
		ObjectiveData.Kind.DELIVER:
			var pkg := m.package
			if pkg != null and not pkg.is_loaded():
				var st := w.get_node("WorldStreamer") as WorldStreamer
				var car := st.make_car("VH_Pickup_01", Transform3D(Basis.IDENTITY, w.player.global_position + Vector3(2.8, 0.6, 0)))
				w.vehicles_root.add_child(car)
				await seconds(1.0)
				car.enter(w.player)
				await _wait_until(func(): return pkg.is_loaded(), 6.0)
			_put((target as Node3D).global_position)
		ObjectiveData.Kind.NONE:
			if obj.has_meta(&"uw_wanted_clear"):
				var wanted := w.get_node("Wanted") as WantedSystem
				await _wait_until(func(): return wanted.stars > 0, 3.0)
				_put(WorldLayout.node_pos(0, 8) + Vector3(12, 0, -12))
			# otherwise: timed dialogue beat, just wait

func _play_mission(id: String) -> bool:
	await _wait_until(func(): return String(story.next_mission().get("id", "")) == id and story.marker != null, 8.0)
	if story.marker == null:
		check(false, "%s has a marker" % id)
		return false
	await _exit_car()
	_put(story.marker.global_position)
	var started := await _wait_until(func(): return story.is_active() and story.manager != null and story.manager.state == MissionManager.State.RUNNING, 4.0)
	check(started, "%s starts" % id)
	if not started:
		return false
	var guard := 0
	while story.is_active() and story.manager != null and guard < 20:
		guard += 1
		var idx := story.manager.current_index
		var obj := story.manager.current_objective()
		if obj == null:
			break
		await _play_objective(obj)
		var wanted := w.get_node("Wanted") as WantedSystem
		await _wait_until(func(): return story.manager == null or story.manager.current_index != idx or not story.is_active(), 40.0 + wanted.evade_time())
	var ok := w.story_done.has(id)
	check(ok, "%s passed (cash %d)" % [id, w.cash])
	await seconds(5.0)
	return ok

func _run() -> void:
	print("[GPTEST] == chapter 2 stations 10-16 (T-OW-05)")
	w = (load("res://Scenes/World/NY_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(3.0)
	(w.player.get_node("Health") as DamageReceiver).invulnerable = true
	story = w.get_node("Story") as StoryMissions
	story.auto_chapter_switch = false
	w.story_done.append_array(["M06_NewYork", "M07_Brooklyn", "M08_Production", "M09_BankJob"])
	story._refresh_marker()
	var finished := [false]
	story.game_finished.connect(func(): finished[0] = true)
	for id in ["M10_TheFarm", "M11_Revenge", "M12_Taken", "M13_GoldDepot", "M14_Revelation", "M15_Finale", "M16_Epilogue"]:
		if not await _play_mission(id):
			break
	check(finished[0], "the story ends: THE END")
	check(story.next_mission().is_empty(), "no mission left in chapter 2")
	w.queue_free()
	await seconds(0.5)
	WorldLayout.set_city("LA")
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)
