## T-OW-15. Post-M08 profile. Long travel is staged at the indicated approach
## points. All short walks, decisions, aiming and shooting use player input.
## Run with --fixed-fps 60, UW_RNG_SEED=2 and a fresh UW_SAVE_DIR. A headless
## rehearsal uses the same physics steps without reading a viewport texture.
extends SceneTree

const FLAGS := ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop", "M04_TheRaid", "M05_Wings", "M06_NewYork", "M07_Brooklyn", "M08_Production"]
const SLOT := "campaign2_world_ny"
var world: WorldRoot
var jobs: SideJobManager
var player: PlayerController
var out: String
var errors := 0
var label_layer: CanvasLayer

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _snap(label: String, stage: String) -> bool:
	await _frames(3)
	var ok := jobs.stage == stage and not player.is_dead() and not player.health.invulnerable
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(out.path_join(label + ".png")) != OK:
			errors += 1
	print("[GPU_ACC] ", label, " phase=", jobs.stage, " expected=", stage, " hp=", player.health.health,
		" cash=", world.cash, " stars=", world.get_node("Wanted").stars, " at=", player.global_position,
		" saved=", SaveGame.read(SLOT).get("jobs", []), " trade=", world.trade)
	return ok

func _install_capture_label() -> void:
	label_layer = CanvasLayer.new()
	label_layer.layer = 100
	var label := Label.new()
	var driver := OS.get_environment("UW_CAPTURE_DRIVER")
	if driver.is_empty():
		driver = "driver unknown"
	label.text = "%s / %s / %s / %s" % [Engine.get_version_info().string.get_slice("-", 0),
		RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(), driver]
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label_layer.add_child(label)
	root.add_child(label_layer)

func _stage_trip(pos: Vector3, yaw: float) -> void:
	print("[TRAVEL_FIXTURE] ", pos)
	player.global_position = pos + Vector3.UP * 0.2
	player.velocity = Vector3.ZERO
	player.camera_rig.set_yaw(yaw)
	await _frames(16)

func _walk(goal: Vector3) -> bool:
	for i in 260:
		var d := goal - player.global_position
		d.y = 0
		if player.is_dead():
			break
		if d.length() < 0.9:
			return true
		var stick := player.camera_rig.get_planar_basis().inverse() * d.normalized()
		Input.action_press("move_right" if stick.x > 0 else "move_left", absf(stick.x))
		Input.action_press("move_back" if stick.z > 0 else "move_forward", absf(stick.z))
		if d.length() > 3:
			Input.action_press("sprint")
		await physics_frame
		for action in ["move_right", "move_left", "move_forward", "move_back", "sprint"]:
			Input.action_release(action)
	print("[GPU_ACC] walk blocked ", player.global_position, " -> ", goal)
	return false

func _walk_route(goals: Array[Vector3]) -> bool:
	for goal in goals:
		if not await _walk(goal):
			return false
	return true

func _take(pos: Vector3) -> bool:
	if not await _walk(pos):
		return false
	Input.action_press("interact")
	await physics_frame
	Input.action_release("interact")
	await _frames(2)
	return true

func _aim_at(enemy: MissionEnemy) -> bool:
	var rig := player.camera_rig
	var origin := player.global_position + Vector3.UP * (1.15 if player.is_crouching else 1.4)
	var point := Vector3.INF
	var distance := player.global_position.distance_to(enemy.global_position)
	var zone := Hitbox.Zone.HEAD if distance < 14.0 else Hitbox.Zone.BODY
	for box in enemy.hitboxes.hitboxes:
		if box.zone != zone:
			continue
		var candidate := (box.get_node("Shape") as CollisionShape3D).global_position
		var query := PhysicsRayQueryParameters3D.create(origin, candidate, Weapon.SHOT_MASK, player.get_self_rids())
		query.collide_with_areas = true
		var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or enemy.is_ancestor_of(hit.get("collider")):
			point = candidate
			break
	if not point.is_finite():
		return false
	var ray := rig.get_aim_ray()
	var to := point - (ray[0] as Vector3)
	var forward := ray[1] as Vector3
	var yaw := wrapf(atan2(to.x, -to.z) - atan2(forward.x, -forward.z), -PI, PI)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length()) - rig.get_effective_pitch()
	var error := Vector2(yaw, -pitch if rig.invert_y else pitch)
	var step := rig.stick_look_speed * lerpf(1.0, rig.aim_sensitivity_scale, rig.aim_blend) / 60.0
	if error.length() < 0.008:
		return true
	var strength := lerpf(InputMap.action_get_deadzone("look_left"), 1.0, minf(1.0, error.length() / step))
	var stick := error.normalized() * strength
	Input.action_press("look_right" if stick.x > 0 else "look_left", absf(stick.x))
	Input.action_press("look_up" if stick.y > 0 else "look_down", absf(stick.y))
	return error.length() < 0.008

func _visible_target(guards: Array) -> MissionEnemy:
	var origin := player.global_position + Vector3.UP * (1.15 if player.is_crouching else 1.4)
	var nearest := INF
	var target: MissionEnemy
	for enemy: MissionEnemy in guards:
		var distance := player.global_position.distance_to(enemy.global_position)
		if enemy.is_dead() or distance >= nearest:
			continue
		var zone := Hitbox.Zone.HEAD if distance < 14.0 else Hitbox.Zone.BODY
		for box in enemy.hitboxes.hitboxes:
			if box.zone != zone:
				continue
			var point := (box.get_node("Shape") as CollisionShape3D).global_position
			var query := PhysicsRayQueryParameters3D.create(origin, point, Weapon.SHOT_MASK, player.get_self_rids())
			query.collide_with_areas = true
			var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty() or enemy.is_ancestor_of(hit.get("collider")):
				nearest = distance
				target = enemy
				break
	return target

func _rescue() -> bool:
	var weapon := (player.get_node("WeaponController") as PlayerWeaponController).weapon
	var guards := get_nodes_in_group(&"job_targets")
	if guards.size() != 2:
		return false
	var combat := {"hits": 0, "guard_damage": false}
	var initial_health := player.health.health
	weapon.hit_confirmed.connect(func(info: DamageInfo):
		if info.receiver != null and guards.any(func(g): return info.receiver == g.health):
			combat.hits = int(combat.hits) + 1)
	player.health.damaged.connect(func(info: DamageInfo):
		if guards.has(info.source):
			combat.guard_damage = true)
	Input.action_press("aim")
	Input.action_press("crouch")
	const ENEMY_FIRE_WARMUP := 150
	for frame in 900:
		if jobs.stage != "fight" or player.is_dead():
			break
		var nearest := _visible_target(guards)
		if frame % 60 == 0:
			print("[GPU_ACC] combat frame=", frame, " player=", player.global_position, " hp=", player.health.health,
				" aim_blend=", player.camera_rig.aim_blend, " target=", nearest.global_position if nearest != null else Vector3.INF,
				" target_hp=", nearest.health.health if nearest != null else -1.0, " shots/hits=", weapon.shots_fired, "/", combat.hits,
				" cooldown=", weapon.cooldown, " bloom=", weapon.bloom, " aiming=", player.is_aiming)
		var aligned := nearest != null and _aim_at(nearest)
		if frame >= ENEMY_FIRE_WARMUP and aligned and player.camera_rig.aim_blend > 0.9 \
				and weapon.cooldown <= 0 and weapon.bloom < 0.15 and not weapon.is_reloading:
			Input.action_press("fire")
		elif nearest == null:
			var side := 1.0 if (frame / 90) % 2 == 0 else -1.0
			Input.action_press("move_right" if side > 0 else "move_left", 0.65)
		if weapon.ammo == 0 and weapon.can_reload():
			Input.action_press("reload")
		await physics_frame
		for action in ["look_left", "look_right", "look_up", "look_down", "fire", "reload", "move_left", "move_right"]:
			Input.action_release(action)
		# Preserve a full input edge between semi-auto trigger pulls. The SceneTree
		# continuation resumes after the physics tick; without this clear frame,
		# adjacent scripted press/release pairs can collapse into one input sample.
		await physics_frame
		if frame == 20:
			await _snap("06_sights", "fight")
	Input.action_release("aim")
	Input.action_release("crouch")
	print("[GPU_ACC] shots=", weapon.shots_fired, " landed=", combat.hits, " guard_damage=", combat.guard_damage,
		" damage_scale=", Difficulty.ai_damage_scale(), " hp=", player.health.health, "/", initial_health)
	var fight_ok := weapon.shots_fired >= 2 and int(combat.hits) >= 2 and bool(combat.guard_damage) \
		and player.health.health < initial_health and Difficulty.ai_damage_scale() == 1.0
	return await _snap("07_runner", "claim") and fight_ok

func _play() -> bool:
	var first: Vector3 = jobs.markers.dealer_01.global_position
	if not await _snap("01_contact", "") or not await _take(first) or not await _snap("02_ledger", "pickup"):
		return false
	await _stage_trip(jobs.target + Vector3(0, 0, 4), 0)
	if not await _snap("03_bag", "pickup") or not await _take(jobs.target) or jobs.stage != "return":
		return false
	await _stage_trip(first + Vector3(0, 0, 3), 0)
	if not await _take(first) or not await _snap("04_return", "") or world.cash != 4800:
		return false
	var pier: Vector3 = jobs.markers.dealer_02.global_position
	await _stage_trip(pier + Vector3(0, 0, 4), 0)
	if not await _take(pier) or jobs.stage != "approach":
		return false
	await _stage_trip(jobs.target + Vector3(3.6, 0, -24), PI - 0.3)
	if not await _snap("05_pier", "fight") or not await _rescue():
		return false
	await _stage_trip(jobs.target + Vector3(0, 0, 4), 0)
	if not await _take(jobs.target) or not await _snap("08_rescued", "") or world.cash != 5350:
		return false
	await _stage_trip(first + Vector3(0, 0, 4), 0)
	if not await _take(first) or jobs.stage != "pickup":
		return false
	await _stage_trip(jobs.target + Vector3(0, 0, 4), 0)
	if not await _take(jobs.target) or jobs.stage != "choose":
		return false
	player.camera_rig.set_yaw(PI / 2)
	if not await _snap("09_buyers", "choose") or not await _take(jobs.target + Vector3(0, 0, 3)):
		return false
	if not await _snap("10_local", "deliver"):
		return false
	if world.get_node("Wanted").stars < 1:
		return false
	# Escape on the waterfront road. The +Z offset is inside a block at this
	# marker; stage on the real street crossing so the pursuit can be shaken.
	await _stage_trip(Vector3(77, 0.16, 336), 0)
	for i in 900:
		if world.get_node("Wanted").stars == 0 or not jobs.is_active():
			break
		await physics_frame
	if world.get_node("Wanted").stars > 0 or not jobs.is_active():
		return false
	await _stage_trip(jobs.target + Vector3(0, 0, 3), 0)
	if not await _take(jobs.target) or not await _snap("11_unlock", ""):
		return false
	var saved := SaveGame.read(SLOT)
	return saved.get("story") == FLAGS and saved.get("cash") == 6450 and saved.get("trade", {}).get("buyer") == "port" \
		and jobs.markers.has("lab_west") and jobs.markers.has("lab_east") and errors == 0

func _run() -> void:
	out = OS.get_environment("UW_CAPTURE_DIR")
	if not OS.is_debug_build() or OS.get_environment("UW_SAVE_DIR").is_empty() or CampaignSlots.inspect(2).state != "empty" \
			or (out.is_empty() and DisplayServer.get_name() != "headless") or Difficulty.ai_damage_scale() != 1.0:
		quit(2)
		return
	CampaignSlots.active = 2
	if SaveGame.write(SLOT, {"kind": "world_ny", "story": FLAGS, "cash": 4500, "player": [-161, 0.16, 49]}) != OK:
		quit(2)
		return
	world = (load(CampaignSlots.NY_SCENE) as PackedScene).instantiate()
	world.get_node("WorldStreamer").load_radius = 3
	world.get_node("WorldStreamer").unload_radius = 3
	root.add_child(world)
	player = world.player
	jobs = world.get_node("SideJobs")
	_install_capture_label()
	await _frames(25)
	if jobs.markers.has("dealer_01"):
		await _stage_trip(jobs.markers.dealer_01.global_position + Vector3(0, 0, 4), 0)
	var ok := jobs.markers.has("dealer_01") and await _play()
	print("[GPU_ACC] dealer input=", "PASS" if ok else "FAIL", " travel=staged")
	await AudioDirector.quit_game(self, 0 if ok else 1)
