extends "res://Tests/tools/ny_m07_walk.gd"
## T-MIS-05. Private copy of the M06 profile, --fixed-fps 60. First take the
## fatal approach from ny_m07_walk; play the automatic retry in the SAME world.
## UW_PLAYTHROUGH_SABOTAGE=1 disables interact, =2 prevents loading the car.
const REVOLVER := "WPN_Revolver_01"
const AT_BUYER := AT_GARAGE + ["M07_Brooklyn"]
const REWARD := 3000
const RETRIED := [0, 1, 0, 1]
var inventory: PlayerWeaponController
var guards: Array[Node]
var hits: Array[StringName] = []
var checkpoints: Array[int] = []
var brick: CarriedItem
var cab: Vehicle
var la_hash: String
var ny_hash: String
var payouts: Array[int] = []
var passed: Array[String] = []

func _play_m07() -> bool:
	if OS.get_cmdline_user_args().has("--verify-sale"):
		return await _verify_sale()
	la_hash = FileAccess.get_sha256(SaveGame.path(LA))
	ny_hash = FileAccess.get_sha256(SaveGame.path(NY))
	if not OS.get_environment("UW_CAPTURE_DIR").is_empty():
		print("[M07] capture renderer=", ProjectSettings.get_setting("rendering/renderer/rendering_method"),
			" adapter=", RenderingServer.get_video_adapter_name())
	return await super._play_m07()

func _approach() -> bool:
	world.cash_changed.connect(func(_total: int, amount: int, reason: String):
		print("[M07] cash delta=", amount, " reason=", reason)
		payouts.append(amount))
	story.story_mission_completed.connect(func(id: String): passed.append(id))
	mm.checkpoint_saved.connect(func(i: int): checkpoints.append(i))
	if not await super._approach() or not await _talk([0, 1]):
		return false
	guards = get_nodes_in_group(&"stash")
	brick = story.set_root.get_node("Pickup_Brick") as CarriedItem
	inventory = player.get_node("WeaponController") as PlayerWeaponController
	return await _arm() and await _fight() and await _pickup() and await _board() and await _sell()

func _arm() -> bool:
	# Park Slope sidewalk pickup. Walk around the streetlight on the kerb.
	var pickup := world.get_node("Pickups/PU_NY_Revolver_ParkSlope") as WeaponPickup
	var pos := pickup.global_position
	if not _check(not inventory.has_weapon(REVOLVER) and pickup.available and checkpoints.is_empty()
			and failures == ["Jason died"] and _unpaid(), "retry starts without revolver or credit"):
		return false
	for point in [Vector2(-80, -76), Vector2(-80, -168), Vector2(pos.x + 0.85, -168), Vector2(pos.x + 0.85, pos.z)]:
		if not await _walk(point):
			return _check(false, "walk to Park Slope via %s" % point)
	await _tap(&"weapon_slot_2")
	var armed := await _wait(func(): return inventory.current_id == REVOLVER and inventory.can_fire(), 2)
	if not _check(armed and not pickup.available and pickup.taken_count == 1 and inventory.weapon.ammo == 6,
			"walked through pickup at %s, drew revolver with slot 2" % pos):
		return false
	for point in [Vector2(pos.x + 0.85, -168), Vector2(-168, -168), Vector2(-168, 99)]:
		if not await _walk(point):
			return _check(false, "approach from the north via %s" % point)
	return true

func _fight() -> bool:
	var weapon := inventory.weapon
	weapon.hit_confirmed.connect(func(info: DamageInfo):
		if info.source == player and info.receiver != null and info.receiver.get_parent() in guards:
			hits.append(info.receiver.get_parent().name)
			print("[M07] hit=", hits.back(), " damage=", info.amount, " lethal=", info.killed))
	weapon.fired.connect(func(shot: Dictionary):
		print("[M07] shot=", weapon.shots_fired, " spread=", shot.spread_deg, " end=", shot.end, " collider=", shot.collider))
	Input.action_press("aim")
	await _tap(&"crouch")
	var trigger := 0
	var capture_shot := false
	for frame in 60 * 40:
		if mm.current_index != 2 or failures.size() != 1 or player.is_dead():
			break
		var target := _visible_target()
		if frame % 60 == 0:
			var toward := (target - player.camera_rig.camera.global_position).normalized() if target.is_finite() else Vector3.INF
			var aim_angle := (-player.camera_rig.camera.global_basis.z).angle_to(toward) if target.is_finite() else INF
			print("[M07] at=", player.global_position, " HP=", player.health.health, " ammo=", weapon.ammo,
				" target=", target, " aim=%.4f bloom=%.3f" % [aim_angle, weapon.bloom],
				" shots/hits=", weapon.shots_fired, "/", hits)
		if target.is_finite():
			var aligned := _turn(target)
			# Semi-auto needs an actual press edge. Keep the button down across
			# the input sample, then release until the next settled sight picture.
			if trigger == 0 and aligned and player.camera_rig.aim_blend > 0.99 and player.get_planar_speed() < 0.05 \
					and weapon.cooldown <= 0 and weapon.bloom == 0 and weapon.ammo > 0 and not weapon.is_reloading:
				Input.action_press("fire")
				trigger = 2
				capture_shot = weapon.shots_fired == 0
		else:
			# Look past street furniture by moving along the road towards the far guard.
			var stick := player.camera_rig.get_planar_basis().inverse() * Vector3.BACK
			Input.action_press("move_right" if stick.x > 0 else "move_left", absf(stick.x))
			Input.action_press("move_back" if stick.z > 0 else "move_forward", absf(stick.z))
		if weapon.ammo == 0 and weapon.can_reload():
			Input.action_press("reload")
		await physics_frame
		if capture_shot and weapon.shots_fired > 0:
			capture_shot = false
			await _snap("04_stash")
		if trigger > 0:
			trigger -= 1
			if trigger == 0:
				Input.action_release("fire")
		for action in [&"look_left", &"look_right", &"look_up", &"look_down", &"reload",
				&"move_right", &"move_left", &"move_back", &"move_forward"]:
			Input.action_release(action)
	Input.action_release("fire")
	Input.action_release("aim")
	for g in guards:
		print("[M07] ", g.name, " at=", g.global_position, " HP=", g.health.health, " state=", g.get_state())
	print("[M07] player=", player.global_position, " HP=", player.health.health, " shots/hits=", weapon.shots_fired,
		"/", hits, " checkpoint=", mm.checkpoint_index, " wanted=", world.get_node("Wanted").stars)
	if not _check(failures == ["Jason died"] and _in_control() and weapon.shots_fired >= hits.size() and guards.size() == 3
			and guards.all(func(g): return g.is_dead() and g.name in hits and g.health.last_hit.source == player)
			and completed == RETRIED + [2] and checkpoints == [2] and mm.checkpoint_index == 2 and _unpaid()
			and mm.current_index == 3 and hud.objective_label.text == "Grab the product.",
			"stash cleared via stick, aim and fire; checkpoint 2: %s" % hud.objective_label.text):
		return false
	if player.is_crouching:
		await _tap(&"crouch")
	return true

func _visible_target() -> Vector3:
	var origin := player.camera_rig.get_aim_ray()[0] as Vector3
	var nearest := INF
	var target := Vector3.INF
	for enemy: MissionEnemy in guards:
		var d := player.global_position.distance_to(enemy.global_position)
		if enemy.is_dead() or d >= nearest:
			continue
		for box in enemy.hitboxes.hitboxes:
			if box.zone != Hitbox.Zone.HEAD:
				continue
			var point := (box.get_node("Shape") as CollisionShape3D).global_position
			if _clear(origin, point, enemy) and _clear(inventory.weapon.muzzle.global_position, point, enemy):
				nearest = d
				target = point
				break
	return target

func _clear(origin: Vector3, point: Vector3, enemy: MissionEnemy) -> bool:
	var q := PhysicsRayQueryParameters3D.create(origin, point, Weapon.SHOT_MASK, player.get_self_rids())
	q.collide_with_areas = true
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or enemy.is_ancestor_of(hit.collider)

func _turn(point: Vector3) -> bool:
	var rig := player.camera_rig
	var ray := rig.get_aim_ray()
	var to := point - (ray[0] as Vector3)
	var forward := ray[1] as Vector3
	var yaw := wrapf(atan2(to.x, -to.z) - atan2(forward.x, -forward.z), -PI, PI)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length()) - rig.get_effective_pitch()
	var error := Vector2(yaw, -pitch if rig.invert_y else pitch)
	var step := rig.stick_look_speed * lerpf(1, rig.aim_sensitivity_scale, rig.aim_blend) / 60.0
	var stick := error.normalized() * lerpf(InputMap.action_get_deadzone("look_left"), 1.0, minf(error.length() / step, 1.0))
	Input.action_press("look_right" if stick.x > 0 else "look_left", absf(stick.x))
	Input.action_press("look_up" if stick.y > 0 else "look_down", absf(stick.y))
	return error.length() < 0.0015

func _tap(action: StringName) -> void:
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)

func _unpaid() -> bool:
	return world.cash == CASH and Array(world.story_done) == AT_GARAGE and payouts.is_empty() and passed.is_empty() \
			and SaveGame.read(NY).get("story") == AT_GARAGE and FileAccess.get_sha256(SaveGame.path(NY)) == ny_hash

func _pickup() -> bool:
	var pos := brick.global_position
	if not await _walk(Vector2(-168, pos.z)) or not await _walk(Vector2(pos.x - 1, pos.z)):
		return _check(false, "approach Pickup_Brick at %s" % pos)
	var distance := player.global_position.distance_to(pos)
	if not _check(distance < 1.6 and not brick.is_held() and _in_control(), "on foot at %s, %.2f m to crate" % [player.global_position, distance]):
		return false
	await _tap(&"interact")
	var held := await _wait(func(): return brick.is_carried() and mm.current_index == 4, 2)
	_snap("05_pickup")
	return _check(held and brick.carrier == player and completed == RETRIED + [2, 3] and checkpoints == [2]
			and hud.objective_label.text == "Sell it to the buyer in Downtown Brooklyn." and _unpaid(),
			"interact picked up the crate: %s" % hud.objective_label.text)

func _board() -> bool:
	for car: Vehicle in get_nodes_in_group(&"parked_cars"):
		if car.global_position.distance_to(Vector3(-164, 0, 125.29)) < 3.0:
			cab = car
			break
	if not _check(cab != null and cab.data.id == "VH_Taxi_NY_01" and cab.driver == null and not cab.control_override,
			"parked cab south of the stash"):
		return false
	# Take the kerb-side route, out of the lane used by approaching police.
	var door := Vector2(cab.global_position.x - 1.75, cab.global_position.z)
	if not await _walk(door, func(): return cab.get_enter_distance(player) < 1.4):
		return _check(false, "carry to cab at %s" % door)
	if not _check(cab.get_enter_distance(player) < 1.5 and brick.is_carried() and brick.carrier == player,
			"at taxi door with the package at %s" % player.global_position):
		return false
	await _tap(&"enter_vehicle")
	var seated := await _wait(func(): return cab.state == Vehicle.State.DRIVING, ceili(cab.enter_duration()) + 2)
	_snap("06_cab")
	print("[M07] cab after enter: state=", cab.state, " driver=", cab.driver, " override=", cab.control_override,
		" package=", brick.state, " holder=", brick.vehicle, " failures=", failures)
	return _check(seated and cab.driver == player and player.vehicle == cab and cab.chase_camera.current
			and not cab.control_override and brick.is_loaded() and brick.vehicle == cab and mm.package == brick
			and mm.current_index == 4 and failures == ["Jason died"] and _unpaid(),
			"enter_vehicle loaded Pickup_Brick in the cab, driving at %s" % cab.global_position)

func _drive() -> bool:
	# Bypass the traffic pinch on z=85 via the parallel north street. Keep eastbound
	# travel on its right-hand lane (z=road+2), then approach the buyer from Downtown.
	var route: Array[Vector2] = [Vector2(-166.5, 85.5), Vector2(-84, 85.5), Vector2(-82, 2),
		Vector2(252, 2), Vector2(250, 20)]
	var leg := 0
	for frame in 60 * 135:
		if mm.current_index != 4:
			return mm.current_index == 5
		if cab.driver != player or cab.control_override or cab.is_wrecked() or failures.size() != 1 \
				or not brick.is_loaded() or brick.vehicle != cab:
			break
		var pos := cab.global_position
		var to := route[leg] - Vector2(pos.x, pos.z)
		if leg + 1 < route.size() and to.length() < (6.5 if leg < 2 else 2.0):
			leg += 1
			continue
		var remaining := to.length()
		var forward := cab.global_basis.z.slide(Vector3.UP)
		var angle := forward.signed_angle_to(Vector3(to.x, 0, to.y), Vector3.UP)
		var steer := clampf(angle * 2.3, -1, 1)
		var speed := 6.0 if absf(angle) > 0.25 else minf(11.0, 5.0 + maxf(remaining - 10.0, 0.0) * 0.3)
		if leg == route.size() - 1:
			speed = 3.0
		# Follow cars ahead rather than pinning an oncoming vehicle to the kerb.
		for offset in [-0.7, 0.0, 0.7]:
			var from := pos + Vector3.UP * 0.8 + forward * 2.5 + cab.global_basis.x * float(offset)
			var q := PhysicsRayQueryParameters3D.create(from, from + forward * 16, 4 | 8, [cab.get_rid()])
			var hit := cab.get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				speed = minf(speed, maxf(0, from.distance_to(hit.position) - 2.0))
		if frame % 300 == 0:
			print("[M07] drive=", leg, " at=", pos, " speed=", cab.forward_speed, " steer=", steer,
				" target=", speed, " HP=", cab.health, " wanted=", world.get_node("Wanted").stars)
		Input.action_press("move_left" if steer > 0 else "move_right", absf(steer))
		if speed < 0.5 and cab.forward_speed < 1.0:
			Input.action_press("vehicle_handbrake")
		elif cab.forward_speed < speed:
			Input.action_press("vehicle_accelerate", clampf((speed - cab.forward_speed) * 0.5, 0.1, 1.0))
		elif cab.forward_speed > speed + 0.2:
			Input.action_press("vehicle_brake", clampf((cab.forward_speed - speed) * 0.3, 0.0, 1.0))
		await physics_frame
		for action in [&"move_left", &"move_right", &"vehicle_accelerate", &"vehicle_brake", &"vehicle_handbrake"]:
			Input.action_release(action)
	return false

func _sell() -> bool:
	var area := story.set_root.get_node("Area_Buyer") as Area3D
	var speakers: Array[String] = []
	mm.subtitle.connect(func(speaker: String, _line: String):
		if not speaker.is_empty(): speakers.append(speaker))
	var delivered := await _drive()
	if not _check(delivered and area.overlaps_body(cab) and mm.package == null and checkpoints == [2, 4]
			and completed == RETRIED + [2, 3, 4] and speakers == ["Buyer"] and _unpaid(),
			"loaded taxi reached buyer at %s, checkpoint 4 before payout" % cab.global_position):
		return false
	_snap("07_buyer")
	Input.action_press("vehicle_brake")
	var stopped := await _wait(func(): return cab.forward_speed <= 1.0, 2)
	Input.action_release("vehicle_brake")
	Input.action_press("vehicle_handbrake")
	var sold := await _wait(func(): return mm.state == MissionManager.State.COMPLETED, 8)
	Input.action_release("vehicle_handbrake")
	if not _check(stopped and sold and area.overlaps_body(cab) and not is_instance_valid(brick)
			and speakers == ["Buyer", "Jason"] and completed == RETRIED + [2, 3, 4, 5] and failures == ["Jason died"]
			and passed == ["M07_Brooklyn"] and payouts == [REWARD] and world.cash == CASH + REWARD
			and Array(world.story_done) == AT_BUYER and hud.notice_label.text == "MISSION PASSED",
			"Buyer/Jason, crate consumed, one $3000 reward; total $%d" % world.cash):
		return false
	_snap("08_passed")
	var saved := SaveGame.read(NY)
	var pos := SaveGame.vec3_from_json(saved.get("player"))
	if not _check(_valid_sale(saved) and pos.distance_to(cab.global_position) < 0.5 and _live_rounds(saved)
			and FileAccess.get_sha256(SaveGame.path(LA)) == la_hash and FileAccess.get_sha256(SaveGame.path(NY)) != ny_hash,
			"profile 2 saved at %s, flags, cash, weapons and LA intact" % pos):
		return false
	await _tap(&"enter_vehicle")
	var ready := await _wait(func(): return _in_control() and _m08_offered(), 7)
	return _check(ready and payouts == [REWARD] and passed == ["M07_Brooklyn"] and SaveGame.read(NY) == saved,
			"out of cab; M08 available after M07 cleanup, no repeat payment")

func _valid_sale(saved: Dictionary) -> bool:
	var pos := SaveGame.vec3_from_json(saved.get("player"))
	return CampaignSlots.valid_world(saved, CampaignSlots.NY) and saved.get("story") == AT_BUYER \
			and saved.get("cash") == CASH + REWARD and pos.distance_to(Vector3(245, 0.5, 20)) < 10 \
			and saved.get("weapons", {}).get("current") == REVOLVER and saved.get("jobs") == [] \
			and SaveGame.read(LA).get("story") == AFTER and not SaveGame.exists("campaign2_campaign_m01") \
			and _checksum_valid(NY, saved) and not FileAccess.file_exists(SaveGame.path(NY) + ".tmp")

func _checksum_valid(slot: String, expected: Dictionary) -> bool:
	var wrapper := JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path(slot))) as Dictionary
	if wrapper.is_empty() or wrapper.get("format") != SaveGame.FORMAT or wrapper.get("version") != SaveGame.VERSION:
		return false
	var payload := String(wrapper.get("payload", ""))
	if payload.is_empty() or wrapper.get("checksum") != payload.sha256_text():
		return false
	return JSON.parse_string(payload) == expected

func _live_rounds(saved: Dictionary) -> bool:
	var rounds: Dictionary = saved.weapons.get("owned", {}).get(REVOLVER, {})
	return inventory.current_id == REVOLVER and rounds.get("ammo") == inventory.weapon.ammo \
			and rounds.get("reserve") == inventory.weapon.reserve and inventory.weapon.ammo + inventory.weapon.reserve < 42

func _m08_offered() -> bool:
	return not story.is_active() and story.manager == null and story.set_root == null \
			and story.next_mission().get("id") == "M08_Production" and is_instance_valid(story.marker) \
			and story.marker.name == &"StoryMarker_M08_Production" and story.marker.is_visible_in_tree() \
			and story.marker.global_position.is_equal_approx(Vector3(-77.5, 0.16, 9))

func _verify_sale() -> bool:
	# A second process must recover the earned state through Continue, without
	# starting M08, rewriting the slot or relying on any first-process nodes.
	var saved := SaveGame.read(NY)
	if not _check(_valid_sale(saved), "valid post-sale save and seven completions in profile 2"):
		return false
	if not _check(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) == OK, "boot title after sale"):
		return false
	await scene_changed
	world = await _continue_profile()
	if not _check(world != null and world.profile == 2 and world.city == "NY" and world.save_slot == NY
			and Array(world.story_done) == AT_BUYER and world.cash == CASH + REWARD, "Continue opens NY with exactly $7500"):
		return false
	story = world.get_node("Story") as StoryMissions
	hud = world.get_node("WorldHUD") as WorldHUD
	player = world.player
	inventory = player.get_node("WeaponController") as PlayerWeaponController
	var ready := await _wait(func(): return player.is_on_floor() and _m08_offered(), 5)
	if ready:
		_snap("09_continue")
	var result := _check(ready and _in_control() and _live_rounds(saved) and SaveGame.read(NY) == saved
			and player.global_position.distance_to(SaveGame.vec3_from_json(saved.player)) < 0.6,
			"fresh process at %s, spent ammo restored, M08 marker offered" % player.global_position)
	if current_scene != null:
		current_scene.queue_free()
	for i in 5:
		await process_frame
	await AudioDirector.quit_game(self, 0 if result else 1)
	return result
