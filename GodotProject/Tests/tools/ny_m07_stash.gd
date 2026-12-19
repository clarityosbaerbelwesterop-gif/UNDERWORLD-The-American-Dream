extends "res://Tests/tools/ny_m07_walk.gd"
## Same M06 save and start as ny_m07_walk. This variant tries to survive the stash.
## No camera writes: look_* goes through the right stick, including its circular dead zone.
## UW_PLAYTHROUGH_SABOTAGE=1 disables the real interact action at the crate.
var guards: Array[Node]
var hits := 0
var checkpoints: Array[int] = []
var brick: CarriedItem

func _approach() -> bool:
	for point in [Vector2(-84, -72), Vector2(-84, 84), Vector2(-168, 84), Vector2(-168, 94.5)]:
		if not await _walk(point):
			return _check(false, "approach via %s" % point)
	guards = get_nodes_in_group(&"stash")
	brick = story.set_root.get_node("Pickup_Brick") as CarriedItem
	mm.checkpoint_saved.connect(func(i: int): checkpoints.append(i))
	return await _fight() and await _pickup()

func _fight() -> bool:
	var weapon := (player.get_node("WeaponController") as PlayerWeaponController).weapon
	weapon.hit_confirmed.connect(func(info: DamageInfo):
		if info.receiver != null and info.receiver.get_parent() in guards:
			hits += 1)
	Input.action_press("aim")
	Input.action_press("crouch")
	for frame in 60 * 40:
		if mm.current_index != 2 or not failures.is_empty() or player.is_dead():
			break
		var target := _visible_target()
		if frame % 120 == 0:
			var toward := (target - player.camera_rig.camera.global_position).normalized() if target.is_finite() else Vector3.INF
			var aim_angle := (-player.camera_rig.camera.global_basis.z).angle_to(toward) if target.is_finite() else INF
			print("[M07] at=", player.global_position, " HP=", player.health.health, " ammo=", weapon.ammo,
				" target=", target, " aim=%.4f bloom=%.3f" % [aim_angle, weapon.bloom],
				" shots/hits=", weapon.shots_fired, "/", hits)
		if target.is_finite():
			var aligned := _turn(target)
			if aligned and player.camera_rig.aim_blend > 0.9 and weapon.bloom < 0.15 and weapon.ammo > 0 and not weapon.is_reloading:
				Input.action_press("fire")
		else:
			# Look past street furniture by moving along the road towards the far guard.
			var stick := player.camera_rig.get_planar_basis().inverse() * Vector3.BACK
			Input.action_press("move_right" if stick.x > 0 else "move_left", absf(stick.x))
			Input.action_press("move_back" if stick.z > 0 else "move_forward", absf(stick.z))
		if weapon.ammo == 0 and weapon.can_reload():
			Input.action_press("reload")
		await physics_frame
		for action in [&"look_left", &"look_right", &"look_up", &"look_down", &"crouch", &"fire", &"reload",
				&"move_right", &"move_left", &"move_back", &"move_forward"]:
			Input.action_release(action)
	Input.action_release("aim")
	for g in guards:
		print("[M07] ", g.name, " at=", g.global_position, " HP=", g.health.health, " state=", g.get_state())
	print("[M07] player=", player.global_position, " HP=", player.health.health, " shots/hits=", weapon.shots_fired,
		"/", hits, " checkpoint=", mm.checkpoint_index, " wanted=", world.get_node("Wanted").stars)
	if not _check(failures.is_empty() and _in_control() and hits > 0 and guards.size() == 3
			and guards.all(func(g): return g.is_dead()) and completed == [0, 1, 2] and checkpoints == [2]
			and mm.current_index == 3 and hud.objective_label.text == "Grab the product.",
			"stash cleared via stick, aim and fire; checkpoint 2: %s" % hud.objective_label.text):
		return false
	if player.is_crouching:
		await _tap(&"crouch")
	return true

func _visible_target() -> Vector3:
	# Keep the sight line independent of camera orbit while turning around.
	var origin := player.global_position + Vector3.UP * 1.4
	var nearest := INF
	var target := Vector3.INF
	for enemy: MissionEnemy in guards:
		var d := player.global_position.distance_to(enemy.global_position)
		if enemy.is_dead() or d >= nearest:
			continue
		var zone := Hitbox.Zone.HEAD if d < 14.0 else Hitbox.Zone.BODY
		for box in enemy.hitboxes.hitboxes:
			if box.zone != zone:
				continue
			var point := (box.get_node("Shape") as CollisionShape3D).global_position
			var q := PhysicsRayQueryParameters3D.create(origin, point, Weapon.SHOT_MASK, player.get_self_rids())
			q.collide_with_areas = true
			var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty() or enemy.is_ancestor_of(hit["collider"]):
				nearest = d
				target = point
				break
	return target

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
	return error.length() < 0.008

func _tap(action: StringName) -> void:
	Input.action_press(action)
	await physics_frame
	Input.action_release(action)

func _pickup() -> bool:
	var pos := brick.global_position
	if not await _walk(Vector2(-168, pos.z)) or not await _walk(Vector2(pos.x - 1, pos.z)):
		return _check(false, "approach Pickup_Brick at %s" % pos)
	var distance := player.global_position.distance_to(pos)
	if not _check(distance < 1.6 and not brick.is_held() and _in_control(), "on foot at %s, %.2f m to crate" % [player.global_position, distance]):
		return false
	await _tap(&"interact")
	var held := await _wait(func(): return brick.is_carried() and mm.current_index == 4, 2)
	return _check(held and brick.carrier == player and completed == [0, 1, 2, 3] and checkpoints == [2]
			and hud.objective_label.text == "Sell it to the buyer in Downtown Brooklyn." and world.cash == CASH
			and SaveGame.read(NY).get("story") == AT_GARAGE, "interact picked up the crate: %s" % hud.objective_label.text)
