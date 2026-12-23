# UNDERWORLD - hitscan weapon runtime (T-GP-02). All tuning comes from `data` (WeaponData .tres).
# Owner-agnostic: the player (PlayerWeaponController) or later the enemy AI (T-AI-01) calls
# trigger() with an aim ray + stance; the weapon handles fire rate, ammo, reload, spread/bloom,
# hitscan with muzzle correction, damage (falloff + hit zones), hit feedback and impact FX.
class_name Weapon
extends Node3D

signal fired(shot: Dictionary)          ## every shot: origin, direction, end, spread_deg, kick_deg, hit
signal hit_confirmed(info: DamageInfo)  ## hit marker payload (a DamageReceiver was hit)
signal impact(position: Vector3, normal: Vector3, collider: Object)
signal dry_fired
signal reload_started(duration: float)
signal reload_finished
signal reload_cancelled
signal ammo_changed(magazine: int, reserve: int)

## World | Vehicles | Hitboxes. Character bodies (layer 3) are NOT shot directly.
const SHOT_MASK := 1 | 8 | 16
const MAX_IMPACTS := 32

@export var data: WeaponData:
	set(v):
		data = v
		if is_inside_tree():
			_apply_data()
## 0 = random seed; tests set a fixed seed for deterministic spread.
@export var spread_seed := 0

var ammo := 0
var reserve := 0
var is_reloading := false
var reload_left := 0.0
var cooldown := 0.0
var bloom := 0.0
## Seconds until bloom starts recovering (reset by every shot).
var bloom_delay_left := 0.0
var shots_fired := 0
var model: Node3D
var muzzle: Node3D
## T-WPN-02: found recursively in the model (in the real glb Magazine/Slide live under
## WeaponRig/Skeleton3D, not as direct children of the root).
var magazine: Node3D
var slide: Node3D
var grip: Node3D
var eject: Node3D          # SOCKET_Eject: casings leave here (T-FX-02)
## AnimationPlayer inside the model (weapon-grammar glbs ship A_<id>_Fire/Reload/Empty).
var model_player: AnimationPlayer
var _rng := RandomNumberGenerator.new()
var _impacts: Node3D
## Last spawned effects (P6) - for tests and tools; the effects free themselves.
var last_fx: FXEffect
var last_muzzle_fx: FXEffect
var last_tracer: FXTracer       # T-FX-02: the last shot's tracer / casing (null when none)
var last_casing: FXCasing
var _holes: Array = []          # live bullet-hole Decals, oldest first
var _flash: Node3D
var _flash_left := 0.0
var _pattern_index := 0

## Deterministic replays (T-BUILD-02): UW_RNG_SEED=<n> seeds every weapon/NPC RNG that has no
## explicit seed, from the seed and the node path, so an input-driven playthrough is exactly
## reproducible. Debug builds only (TD-020); a release export always randomizes.
static func replay_seed() -> int:
	if not OS.is_debug_build():
		return 0
	var v := OS.get_environment("UW_RNG_SEED").strip_edges()
	return int(v) if v.is_valid_int() else 0

## Negative control (UW_WEAPON_SABOTAGE, debug builds only, TD-020). Each mode breaks exactly
## one T-WPN-02 behaviour, so Tests/test_weapon.gd must FAIL (rc=1):
##   lookup - sockets/parts are searched only among the direct children (pre-T-WPN-02)
##   ucx    - the imported UCX_ collision is NOT stripped from the held weapon
##   clips  - the model's own A_<id>_Fire/Reload/Empty clips are not played
static func sabotage_mode() -> String:
	if not OS.is_debug_build():
		return ""
	return OS.get_environment("UW_WEAPON_SABOTAGE").strip_edges()

func _ready() -> void:
	if spread_seed != 0:
		_rng.seed = spread_seed
	elif Weapon.replay_seed() != 0:
		_rng.seed = Weapon.replay_seed() + hash(str(get_path()))
	else:
		_rng.randomize()
	var sab := Weapon.sabotage_mode()
	if sab != "":
		print("[GPTEST] SABOTAGE MODE %s: %s" % [sab, {
			"lookup": "socket/part lookup limited to direct children of the model",
			"ucx": "imported UCX_ collision kept on the held weapon",
			"clips": "model clips A_<id>_Fire/Reload/Empty not played",
		}.get(sab, "unknown mode")])
	_impacts = Node3D.new()
	_impacts.name = "ShotMarks"           # bullet holes, tracers, casings (top level)
	_impacts.top_level = true
	add_child(_impacts)
	_apply_data()
	# T-WPN-02: drive the model's own clips (A_<id>_Fire/Reload/Empty) from the gameplay state.
	fired.connect(func(_s): _play_model_clip("Fire"))
	reload_started.connect(func(_d): _play_model_clip("Reload"))
	dry_fired.connect(func(): _play_model_clip("Empty"))

func _apply_data() -> void:
	if data == null:
		return
	if model != null:
		model.queue_free()
		model = null
	muzzle = null
	_flash = null
	magazine = null
	slide = null
	grip = null
	eject = null
	model_player = null
	if data.scene != null:
		model = data.scene.instantiate() as Node3D
		model.name = "Model"
		add_child(model)
		muzzle = _find_name(model, "SOCKET_Muzzle") as Node3D
		_flash = _find_name(model, "PT_MuzzleFlash") as Node3D
		magazine = _find_name(model, "Magazine") as Node3D
		slide = _find_name(model, "Slide") as Node3D
		grip = _find_name(model, "SOCKET_Grip") as Node3D
		eject = _find_name(model, "SOCKET_Eject") as Node3D
		model_player = _find_class(model, "AnimationPlayer") as AnimationPlayer
		# T-WPN-02: the imported glb ships its UCX hull as a StaticBody3D on layer 1 (World);
		# SHOT_MASK includes World, so a held weapon would eat its own shots. A held weapon is
		# a pure visual - hits resolve on the targets' hitboxes. Drop the collision.
		# Negative control UW_WEAPON_SABOTAGE=ucx keeps it -> the collision check goes red.
		if Weapon.sabotage_mode() != "ucx":
			Weapon.strip_collision(model)
	ammo = data.magazine_size
	reserve = data.reserve_ammo
	is_reloading = false
	cooldown = 0.0
	bloom = 0.0
	bloom_delay_left = 0.0
	_pattern_index = 0
	ammo_changed.emit(ammo, reserve)

## Removes the imported UCX hull (StaticBody3D on World) from a weapon model: a held or thrown
## weapon is a visual, its own collision would eat shots or block its own throw.
static func strip_collision(root: Node) -> void:
	var ucx: Array[Node] = []
	_collect_prefix(root, "UCX_", ucx)
	for body in ucx:
		var par := body.get_parent()
		if par != null:
			par.remove_child(body)
		body.queue_free()

static func _collect_prefix(n: Node, prefix: String, acc: Array[Node]) -> void:
	if String(n.name).begins_with(prefix):
		acc.append(n)
	for c in n.get_children():
		_collect_prefix(c, prefix, acc)

## T-WPN-06: restore a weapon's rounds after a switch (the data setter refills the magazine).
func set_ammo(magazine: int, reserve_rounds: int) -> void:
	ammo = maxi(magazine, 0)
	reserve = maxi(reserve_rounds, 0)
	if model != null and data != null and data.is_thrown():
		model.visible = ammo > 0
	ammo_changed.emit(ammo, reserve)

func _find(n: Node, nm: String) -> Node:
	if String(n.name) == nm:
		return n
	for c in n.get_children():
		var r := _find(c, nm)
		if r != null:
			return r
	return null

## Named-node lookup. Negative control UW_WEAPON_SABOTAGE=lookup (debug builds) searches only
## the direct children - the pre-T-WPN-02 behaviour - so Magazine/Slide/SOCKET_* under
## WeaponRig are not found and the setup checks go red.
func _find_name(n: Node, nm: String) -> Node:
	if Weapon.sabotage_mode() == "lookup":
		return n.get_node_or_null(nm)
	return _find(n, nm)

## Public socket lookup: finds a socket node by name in the weapon model (recursive).
func find_socket(name: String) -> Node3D:
	if model == null:
		return null
	return _find_name(model, name) as Node3D

func _find_prefix(n: Node, prefix: String, acc: Array[Node]) -> void:
	if String(n.name).begins_with(prefix):
		acc.append(n)
	for c in n.get_children():
		_find_prefix(c, prefix, acc)

func _find_class(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find_class(c, cls)
		if r != null:
			return r
	return null

## Play A_<data.id>_<suffix> on the model's own AnimationPlayer if it ships the clip
## (weapon-grammar glbs do, PT_ stand-ins don't) - model anim stays in lockstep with gameplay.
func _play_model_clip(suffix: String) -> void:
	if model_player == null or data == null:
		return
	# Negative control UW_WEAPON_SABOTAGE=clips (debug builds): the model's own clip is not
	# played -> the test_model_clips checks go red.
	if Weapon.sabotage_mode() == "clips":
		return
	var clip := "A_%s_%s" % [data.id, suffix]
	if model_player.has_animation(clip):
		model_player.play(clip)

func _physics_process(delta: float) -> void:
	if data == null:
		return
	cooldown = maxf(cooldown - delta, 0.0)
	if bloom_delay_left > 0.0:
		bloom_delay_left = maxf(bloom_delay_left - delta, 0.0)
	else:
		bloom = maxf(bloom - data.bloom_recovery * delta, 0.0)
	if bloom <= 0.0:
		_pattern_index = 0
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0 and _flash != null:
			_flash.visible = false
	if is_reloading:
		reload_left -= delta
		if reload_left <= 0.0:
			_finish_reload()

# --- ammo / reload ----------------------------------------------------------

func can_reload() -> bool:
	return data != null and not is_reloading and ammo < data.magazine_size and reserve > 0

func start_reload() -> bool:
	if not can_reload():
		return false
	is_reloading = true
	reload_left = data.reload_time
	reload_started.emit(data.reload_time)
	return true

func cancel_reload() -> bool:
	if not is_reloading or not data.reload_interruptible:
		return false
	is_reloading = false
	reload_left = 0.0
	reload_cancelled.emit()
	return true

func _finish_reload() -> void:
	is_reloading = false
	reload_left = 0.0
	var take := mini(data.magazine_size - ammo, reserve)
	ammo += take
	reserve -= take
	if model != null and data.is_thrown():
		model.visible = ammo > 0
	reload_finished.emit()
	ammo_changed.emit(ammo, reserve)

# --- spread -----------------------------------------------------------------

## Current cone half-angle in degrees for a stance:
## {aiming: bool, crouching: bool, airborne: bool, move_frac: float (speed / run speed)}.
func get_spread_deg(stance: Dictionary) -> float:
	var aiming: bool = stance.get("aiming", false)
	var s := data.spread_aim if aiming else data.spread_hip
	if stance.get("crouching", false):
		s *= data.crouch_multiplier
	s += data.spread_moving * clampf(float(stance.get("move_frac", 0.0)), 0.0, 1.5) * (0.5 if aiming else 1.0)
	if stance.get("airborne", false):
		s += data.spread_airborne
	return s + bloom * (data.bloom_aim_multiplier if aiming else 1.0)

func _spread_dir(dir: Vector3, spread_deg: float) -> Vector3:
	if spread_deg <= 0.0:
		return dir
	var r := deg_to_rad(spread_deg) * sqrt(_rng.randf())
	var phi := _rng.randf() * TAU
	var perp := dir.cross(Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT).normalized()
	var axis := perp.rotated(dir, phi)
	return dir.rotated(axis, r).normalized()

# --- firing -----------------------------------------------------------------

## Trigger input for one physics frame. Returns the shot dictionary if a round was fired, else {}.
## `just_pressed` = trigger pulled this frame, `held` = trigger held (AUTO fire).
func trigger(just_pressed: bool, held: bool, aim_origin: Vector3, aim_dir: Vector3,
		stance: Dictionary, shooter: Node = null, exclude: Array[RID] = []) -> Dictionary:
	if data == null:
		return {}
	var wants := just_pressed if data.fire_mode == WeaponData.FireMode.SEMI else (held or just_pressed)
	if not wants:
		return {}
	if data.is_melee():  # T-WPN-06: a swing needs no rounds and never reloads
		if cooldown > 0.0:
			return {}
		return _swing(aim_dir.normalized(), shooter, exclude)
	if is_reloading:
		if ammo > 0 and data.reload_interruptible:
			cancel_reload()
		else:
			return {}  # no fire during (non-interruptible / empty-mag) reload
	if ammo <= 0:
		if just_pressed:
			dry_fired.emit()
			if data.auto_reload_on_empty:
				start_reload()
		return {}
	if cooldown > 0.0:
		return {}
	return _fire(aim_origin, aim_dir.normalized(), stance, shooter, exclude)

func _fire(origin: Vector3, aim_dir: Vector3, stance: Dictionary, shooter: Node, exclude: Array[RID]) -> Dictionary:
	last_fx = null
	ammo -= 1
	shots_fired += 1
	cooldown = data.get_fire_interval()
	if data.is_thrown():
		return _throw(origin, aim_dir, shooter)
	var spread := get_spread_deg(stance)
	var space := get_world_3d().direct_space_state
	# T-WPN-06: a shotgun shell is `pellets` rays, each with its own spread and full `damage`;
	# one round, one kick, one noise. The shot reports the first pellet that hit something.
	var pellet_list: Array = []
	var first := {}
	for i in (1 if WeaponData.arsenal_sabotage() else maxi(data.pellets, 1)):
		var dir := _spread_dir(aim_dir, spread)
		var r := _cast(space, origin, dir, exclude)
		var hit: Dictionary = r["hit"]
		var p := {"direction": dir, "end": r["end"], "hit": not hit.is_empty(), "damage": null,
			"collider": hit.get("collider"), "normal": hit.get("normal")}
		if not hit.is_empty():
			p["damage"] = _resolve_hit(hit, origin, dir, shooter)
			impact.emit(hit.position, hit.normal, hit.collider)
			_spawn_impact(hit.position, hit.normal, hit.collider)
			if i < 3:  # P6 (T-FX-01) impact effect; a full shell would spawn 8 of them
				var n := hit.normal as Vector3
				var up := Vector3.UP if absf(n.y) < 0.99 else Vector3.FORWARD
				last_fx = FXEffect.spawn(FXEffect.impact_id_for(hit.collider), self, Transform3D(Basis.looking_at(-n, up), hit.position + n * 0.02))
			if first.is_empty():
				first = p
		pellet_list.append(p)
	if first.is_empty():
		first = pellet_list[0]
	var kick := _next_kick(stance.get("aiming", false))
	bloom = minf(bloom + data.bloom_per_shot, data.bloom_max)
	bloom_delay_left = data.bloom_recovery_delay
	var shot := {"origin": origin, "direction": first["direction"], "end": first["end"], "spread_deg": spread, "kick_deg": kick,
		"hit": first["hit"], "collider": first["collider"], "damage": first["damage"],
		# T-AI-03: callers need to know WHAT and WHERE it hit (vehicle damage is separate).
		"hit_body": first["collider"], "hit_position": first["end"], "hit_normal": first["normal"]}
	if data.pellets > 1:
		shot["pellets"] = pellet_list
	if _flash != null:
		_flash.visible = true
		_flash_left = 0.05
	if muzzle != null and muzzle.is_inside_tree():
		last_muzzle_fx = FXEffect.spawn("FX_MuzzleFlash", self, muzzle.global_transform)
	# T-FX-02: tracer every Nth round (weapon class), casing out of SOCKET_Eject
	last_tracer = null
	if ShotFX.wants_tracer(data.weapon_class, shots_fired):
		var from := muzzle.global_position if muzzle != null and muzzle.is_inside_tree() else origin
		last_tracer = ShotFX.tracer(_impacts, from, first["end"])
	var ex := eject if eject != null and eject.is_inside_tree() else (muzzle if muzzle != null and muzzle.is_inside_tree() else null)
	last_casing = ShotFX.casing(_impacts, ex.global_transform, data.weapon_class, data.id) if ex != null else null
	ammo_changed.emit(ammo, reserve)
	AIPerception.emit_noise(get_tree(), origin, data.noise_radius, shooter, "gunshot")
	fired.emit(shot)
	if ammo == 0 and data.auto_reload_on_empty:
		start_reload()
	return shot

## One ray from the crosshair, then the muzzle correction: the bullet really leaves the muzzle; if
## something sits between the muzzle and the crosshair point (a wall corner next to the shoulder),
## it is hit instead. Returns {hit: Dictionary (empty = miss), end: Vector3}.
func _cast(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, exclude: Array[RID]) -> Dictionary:
	var to := origin + dir * data.max_range
	var q := PhysicsRayQueryParameters3D.create(origin, to, SHOT_MASK, exclude)
	q.collide_with_areas = true
	var hit := space.intersect_ray(q)
	var end := to if hit.is_empty() else hit.position as Vector3
	if muzzle != null and muzzle.is_inside_tree():
		var m := muzzle.global_position
		var seg := end - m
		if seg.length() > 0.1:
			var q2 := PhysicsRayQueryParameters3D.create(m, end - seg.normalized() * 0.05, SHOT_MASK, exclude)
			q2.collide_with_areas = true
			var hit2 := space.intersect_ray(q2)
			if not hit2.is_empty():
				hit = hit2
				end = hit2.position
	return {"hit": hit, "end": end}

# --- melee (T-WPN-06) ---------------------------------------------------------

## Melee reach is measured from the attacker's chest, not from the camera 3 m behind him. Three
## rays (centre, +-14 deg) forgive a slightly off swing; a hitbox beats a wall.
const MELEE_CHEST := 1.25
const MELEE_FAN_DEG := 14.0

func _swing(aim_dir: Vector3, shooter: Node, exclude: Array[RID]) -> Dictionary:
	last_fx = null
	shots_fired += 1
	cooldown = data.get_fire_interval()
	var origin := global_position
	if shooter is Node3D:
		origin = (shooter as Node3D).global_position + Vector3(0.0, MELEE_CHEST, 0.0)
	var flat := Vector3(aim_dir.x, clampf(aim_dir.y, -0.5, 0.5), aim_dir.z).normalized()
	var space := get_world_3d().direct_space_state
	var best := {}
	var best_dir := flat
	for deg in [0.0, MELEE_FAN_DEG, -MELEE_FAN_DEG]:
		var dir := flat.rotated(Vector3.UP, deg_to_rad(deg))
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * data.max_range, SHOT_MASK, exclude)
		q.collide_with_areas = true
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		if hit.collider is Hitbox:
			best = hit
			best_dir = dir
			break
		if best.is_empty():
			best = hit
			best_dir = dir
	var end: Vector3 = origin + best_dir * data.max_range if best.is_empty() else best.position
	var shot := {"origin": origin, "direction": best_dir, "end": end, "spread_deg": 0.0, "kick_deg": Vector2.ZERO,
		"hit": not best.is_empty(), "collider": best.get("collider"), "damage": null, "melee": true,
		"hit_body": best.get("collider"), "hit_position": end, "hit_normal": best.get("normal")}
	if not best.is_empty():
		shot["damage"] = _resolve_hit(best, origin, best_dir, shooter)
		impact.emit(best.position, best.normal, best.collider)
		var n := best.normal as Vector3
		var up := Vector3.UP if absf(n.y) < 0.99 else Vector3.FORWARD
		last_fx = FXEffect.spawn(FXEffect.impact_id_for(best.collider), self, Transform3D(Basis.looking_at(-n, up), best.position + n * 0.02))
	AIPerception.emit_noise(get_tree(), origin, data.noise_radius, shooter, "melee")
	fired.emit(shot)
	return shot

# --- thrown (T-WPN-06) --------------------------------------------------------

## Throw speed from the weapon's range: a 45 deg throw on flat ground lands at max_range.
func throw_speed() -> float:
	return clampf(sqrt(maxf(data.max_range, 1.0) * 9.8), 8.0, 24.0)

var last_thrown: ThrownExplosive

func _throw(origin: Vector3, aim_dir: Vector3, shooter: Node) -> Dictionary:
	var from := global_position
	var flat := Vector3(aim_dir.x, 0.0, aim_dir.z)
	if shooter is Node3D:
		from = (shooter as Node3D).global_position + Vector3(0.0, 1.6, 0.0)
		if flat.length() > 0.01:
			from += flat.normalized() * 0.45
	# aim a little above the crosshair so the arc lands near it at mid range
	var right := aim_dir.cross(Vector3.UP)
	var dir := aim_dir if right.length() < 0.01 else aim_dir.rotated(right.normalized(), deg_to_rad(12.0))
	var t := ThrownExplosive.new()
	t.setup(data, shooter)
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	host.add_child(t)
	t.global_position = from
	t.linear_velocity = dir.normalized() * throw_speed()
	t.angular_velocity = Vector3(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-3.0, 3.0), _rng.randf_range(-6.0, 6.0))
	if shooter is PhysicsBody3D:
		t.add_collision_exception_with(shooter)
	last_thrown = t
	if model != null:
		model.visible = ammo > 0
	var shot := {"origin": origin, "direction": dir, "end": from, "spread_deg": 0.0, "kick_deg": Vector2.ZERO,
		"hit": false, "collider": null, "damage": null, "thrown": t,
		"hit_body": null, "hit_position": from, "hit_normal": null}
	ammo_changed.emit(ammo, reserve)
	fired.emit(shot)
	if ammo == 0 and data.auto_reload_on_empty:
		start_reload()
	return shot

func _next_kick(aiming: bool) -> Vector2:
	var k: Vector2
	if _pattern_index < data.recoil_pattern.size():
		k = data.recoil_pattern[_pattern_index]
	else:
		k = Vector2(_rng.randf_range(-data.recoil_yaw, data.recoil_yaw), data.recoil_pitch)
	_pattern_index += 1
	return k * (data.recoil_aim_multiplier if aiming else 1.0)

## Negative control (debug builds): UW_CREW_SABOTAGE=bulletproof (cars shrug off the player's rounds).
static func _sabotage_cars() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_CREW_SABOTAGE").strip_edges() == "bulletproof"

func _resolve_hit(hit: Dictionary, origin: Vector3, dir: Vector3, shooter: Node) -> DamageInfo:
	# T-OW-20: the player's rounds went through cars as if they were walls. (An NPC settles his own hits on a
	# car, npc_controller TD-015 R2.)
	if hit.collider is Vehicle and shooter != null and shooter.is_in_group("player") and not _sabotage_cars():
		var on_car := (hit.collider as Vehicle).apply_hit_damage(data.damage_at(origin.distance_to(hit.position)), hit.position, shooter)
		return on_car if on_car.amount > 0.0 else null
	var box := hit.collider as Hitbox
	if box == null:
		return null
	var recv := box.get_receiver()
	if recv == null:
		return null
	# Propagate the exact hit bone: in BONE MODE each Hitbox sits on a BoneAttachment3D
	# whose bone_name identifies the struck bone. In REST MODE (no skeleton) this stays
	# empty and RagdollLite falls back to zone-based reactions.
	var hit_bone_name := ""
	var parent := box.get_parent()
	while parent != null:
		if parent is BoneAttachment3D:
			hit_bone_name = (parent as BoneAttachment3D).bone_name
			break
		parent = parent.get_parent()
	var info := DamageInfo.new()
	info.hit_bone_name = hit_bone_name
	info.distance = origin.distance_to(hit.position)
	info.base_damage = data.damage
	info.falloff = data.falloff_multiplier(info.distance)
	info.zone = box.zone
	info.headshot = box.zone == Hitbox.Zone.HEAD
	info.amount = data.damage * info.falloff * data.zone_multiplier(box.zone)
	info.position = hit.position
	info.normal = hit.normal
	info.direction = dir
	info.source = shooter
	info.weapon_id = data.id
	info.armor_penetration = data.armor_penetration
	recv.apply_damage(info)
	hit_confirmed.emit(info)
	return info

## T-FX-02: projected bullet hole (ShotFX.bullet_hole) on what a round hit; replaces the T-FX-01
## PT_ImpactDecal box. Flesh and characters get FX_Blood only, never a hole. On a moving body (car,
## rigid prop) the hole is parented to it and rides along. At most MAX_IMPACTS per weapon (oldest goes).
func _spawn_impact(pos: Vector3, normal: Vector3, collider: Object = null) -> void:
	if collider is Hitbox or collider is CharacterBody3D:
		return
	var parent: Node = _impacts
	if collider is PhysicsBody3D and not (collider is StaticBody3D):
		parent = collider as Node
	var d := ShotFX.bullet_hole(parent, pos, normal, collider)
	if d == null:
		return
	_holes.append(d)
	get_impact_count()
	while _holes.size() > MAX_IMPACTS:
		var old: Variant = _holes.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()

## Live bullet holes of this weapon.
func get_impact_count() -> int:
	_holes = _holes.filter(func(h): return is_instance_valid(h) and not (h as Node).is_queued_for_deletion())
	return _holes.size()
