# UNDERWORLD - per-shot visuals (T-FX-02, C3): bullet-hole decals, tracers, ejected casings.
# Fixture: a 20 x 20 m floor (top at y = 0) and a wall 6 m ahead (front face z = -5.9), both
# StaticBody3D on layer 1 (World); a standalone Weapon at (0, 1.2, 0) firing down -Z with zero
# spread; a Camera3D behind it (tracers billboard toward the active camera).
# Negative control: UW_FX_SABOTAGE=shotfx (debug builds only, see shot_fx.gd) turns holes,
# tracers and casings off -> this suite must FAIL with rc=1; a normal run stays PASS.
extends SceneTree

const HZ := 60.0
const MUZZLE_POS := Vector3(0, 1.2, 0)
const WALL_Z := -5.9
const TRACER_MIN_RAD := 0.0018
const FIREARMS := ["WPN_Pistol_01", "WPN_Revolver_01", "WPN_SMG_01", "WPN_Shotgun_01", "WPN_Rifle_01", "WPN_Sniper_01"]

var failures: Array[String] = []
var _frames := 0
var world: Node3D
var wall: StaticBody3D

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	_run_all()

func _process(_d: float) -> bool:
	_frames += 1
	if _frames > 60 * 120:
		print("[GPTEST][FAIL] watchdog")
		quit(1)
	return false

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func seconds(s: float) -> void:
	await frames(int(round(s * HZ)))

func _box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	world.add_child(b)
	b.global_position = pos
	return b

func _build_world() -> void:
	world = Node3D.new()
	world.name = "ShotFXWorld"
	root.add_child(world)
	_box(Vector3(0, -0.1, 0), Vector3(20, 0.2, 20))
	wall = _box(Vector3(0, 1.5, WALL_Z - 0.1), Vector3(6, 4, 0.2))
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.global_position = Vector3(1.5, 1.7, 2.5)
	cam.make_current()

func _weapon(id: String) -> Weapon:
	var w := Weapon.new()
	w.name = "W_" + id
	var d := CombatDB.weapon(id).duplicate() as WeaponData
	for k in ["spread_hip", "spread_aim", "spread_moving", "spread_airborne", "bloom_per_shot"]:
		d.set(k, 0.0)
	w.data = d
	w.spread_seed = 77
	world.add_child(w)
	# held like the player holds it: TD-004 model front is +Z, so turn it to face the shots (-Z)
	w.global_transform = Transform3D(Basis(Vector3.UP, PI), MUZZLE_POS)
	return w

## One round at `dir` (cooldown and ammo topped up: this suite tests visuals, not fire rate).
func _shoot(w: Weapon, dir: Vector3 = Vector3.FORWARD) -> Dictionary:
	w.cooldown = 0.0
	w.ammo = maxi(w.ammo, 1)
	w.is_reloading = false
	return w.trigger(true, true, MUZZLE_POS, dir, {})

func _run_all() -> void:
	await frames(2)
	if ShotFX.sabotaged():
		print("[GPTEST] SABOTAGE MODE shotfx: bullet holes, tracers and casings disabled")
	_build_world()
	await frames(2)
	await _test_wall_hit_leaves_oriented_textured_hole()
	await _test_flesh_and_moving_bodies()
	await _test_holes_are_capped()
	await _test_tracer_cadence_by_class()
	await _test_tracer_flies_to_target_and_frees()
	await _test_casings_eject_and_come_to_rest()
	await _test_casing_variants()
	await _test_casings_are_capped_and_expire()
	if failures.is_empty():
		print("[GPTEST] RESULT: PASS")
		quit(0)
	else:
		print("[GPTEST] RESULT: FAIL (%d)" % failures.size())
		quit(1)

# --- bullet holes -----------------------------------------------------------
func _test_wall_hit_leaves_oriented_textured_hole() -> void:
	# Arrange
	var w := _weapon("WPN_Pistol_01")
	await frames(2)
	var n0 := w.get_impact_count()
	# Act
	var shot := _shoot(w)
	await frames(1)
	# Assert
	check(bool(shot.get("hit", false)) and shot.get("collider") == wall, "pistol round hits the wall")
	check(w.get_impact_count() == n0 + 1, "wall hit leaves one bullet hole (%d -> %d)" % [n0, w.get_impact_count()])
	var d := w._holes.back() as Decal if not w._holes.is_empty() else null
	check(d != null and String(d.name).begins_with("DC_BulletHole"), "the hole is a projected Decal DC_BulletHole")
	if d == null:
		w.queue_free()
		return
	check(d.texture_albedo != null and d.texture_normal != null, "hole has an albedo and a normal map")
	check(String(d.texture_albedo.resource_path).contains("T_FX_BulletHole_"), "hole albedo is a T_FX_BulletHole sheet (%s)" % d.texture_albedo.resource_path)
	var up := d.global_basis.y.normalized()
	check(up.dot(Vector3.BACK) > 0.99, "hole projects along the wall normal (dot %.3f)" % up.dot(Vector3.BACK))
	var hp: Vector3 = shot.get("end", Vector3.ZERO)
	check(d.global_position.distance_to(hp) < 0.03, "hole sits on the hit point (%.3f m)" % d.global_position.distance_to(hp))
	check(d.size.x >= ShotFX.HOLE_SIZE * 0.79 and d.size.x <= ShotFX.HOLE_SIZE * 1.21 and is_equal_approx(d.size.x, d.size.z),
			"hole footprint %.3f m within 0.8-1.2 x %.2f" % [d.size.x, ShotFX.HOLE_SIZE])
	check(d.cull_mask == 1, "hole projects onto world geometry only (cull_mask %d)" % d.cull_mask)
	# two holes do not share a roll: the random roll hides the repeat
	_shoot(w, Vector3(0.05, 0, -1).normalized())
	await frames(1)
	var d2 := w._holes.back() as Decal
	check(d2 != d and absf(d2.global_basis.x.normalized().dot(d.global_basis.x.normalized())) < 0.9999,
			"each hole gets its own roll")
	# a metal surface darkens the hole
	wall.add_to_group(&"surface_metal")
	_shoot(w, Vector3(-0.05, 0, -1).normalized())
	await frames(1)
	var d3 := w._holes.back() as Decal
	check(d3.modulate.r < 0.7, "hole on metal is tinted grey (r %.2f)" % d3.modulate.r)
	wall.remove_from_group(&"surface_metal")
	w.queue_free()
	await frames(1)

func _test_flesh_and_moving_bodies() -> void:
	var w := _weapon("WPN_Pistol_01")
	await frames(2)
	var n0 := w.get_impact_count()
	# a character (or its Hitbox) gets blood, never a hole
	var body := CharacterBody3D.new()
	world.add_child(body)
	w._spawn_impact(Vector3(0, 1, -3), Vector3.BACK, body)
	check(w.get_impact_count() == n0, "a hit on a character leaves no bullet hole")
	# a hole on a moving body is parented to it and rides along
	var rb := RigidBody3D.new()
	rb.freeze = true
	world.add_child(rb)
	rb.global_position = Vector3(2, 1, -3)
	w._spawn_impact(Vector3(2, 1, -2.9), Vector3.BACK, rb)
	var d := w._holes.back() as Decal if w.get_impact_count() == n0 + 1 else null
	check(d != null and d.get_parent() == rb, "a hole on a moving body is its child")
	if d != null:
		var off := d.global_position - rb.global_position
		rb.global_position += Vector3(3, 0, 0)
		check(d.global_position.distance_to(rb.global_position + off) < 0.001, "the hole moves with the body")
	body.queue_free()
	rb.queue_free()
	w.queue_free()
	await frames(1)

func _test_holes_are_capped() -> void:
	var w := _weapon("WPN_Pistol_01")
	await frames(2)
	for i in Weapon.MAX_IMPACTS + 8:
		_shoot(w, Vector3(randf_range(-0.2, 0.2), randf_range(-0.1, 0.1), -1).normalized())
		await frames(1)
	await frames(1)
	check(w.get_impact_count() == Weapon.MAX_IMPACTS, "bullet holes capped at %d per weapon (%d live)" % [Weapon.MAX_IMPACTS, w.get_impact_count()])
	w.queue_free()
	await frames(1)

# --- tracers ------------------------------------------------------------------
func _test_tracer_cadence_by_class() -> void:
	var expect := {"WPN_Pistol_01": 0, "WPN_SMG_01": 2, "WPN_Rifle_01": 3, "WPN_Sniper_01": 6}
	for id in expect:
		var w := _weapon(id)
		await frames(2)
		var n := 0
		for i in 6:
			_shoot(w)
			if w.last_tracer != null:
				n += 1
			await frames(1)
		check(n == int(expect[id]), "%s: %d tracers in 6 rounds (expected %d)" % [id, n, expect[id]])
		w.queue_free()
		await frames(1)
	check(ShotFX.tracer(world, Vector3.ZERO, Vector3(0, 0, -0.5)) == null, "no tracer for a hit closer than 1 m")

func _test_tracer_flies_to_target_and_frees() -> void:
	var w := _weapon("WPN_Sniper_01")
	await frames(2)
	var shot := _shoot(w, Vector3(0, 0.6, -1).normalized())   # over the wall (top 3.5 m): a long miss
	var t := w.last_tracer
	check(t != null and not bool(shot.get("hit", true)), "sniper miss fires a tracer")
	if t == null:
		w.queue_free()
		return
	var target: Vector3 = shot["end"]
	var start := t.from
	check(start.distance_to(w.muzzle.global_position) < 0.01, "tracer starts at SOCKET_Muzzle")
	check(t.to.distance_to(target) < 0.01, "tracer flies to the shot's end point")
	var d0 := t.global_position.distance_to(target)
	await frames(3)
	var d1 := t.global_position.distance_to(target) if is_instance_valid(t) else -1.0
	check(d1 >= 0.0 and d1 < d0 - 10.0, "tracer head advances toward the target (%.1f -> %.1f m)" % [d0, d1])
	check(is_instance_valid(t) and t.global_basis.y.normalized().dot((target - start).normalized()) > 0.999,
			"tracer streak points along the shot")
	# a 5 cm streak is sub-pixel beyond ~15 m (first capture: no tracer visible at 25 m); it keeps a
	# minimum apparent width of TRACER_MIN_RAD (~2 px at 1080p) at any range
	var cam := root.get_viewport().get_camera_3d()
	t.travelled = 60.0
	t._place()
	var dist := cam.global_position.distance_to(t.global_position)
	var width_rad := t.global_basis.x.length() * FXTracer.WIDTH / dist
	check(width_rad >= TRACER_MIN_RAD, "tracer at %.0f m keeps >= %.4f rad apparent width (%.4f)" % [dist, TRACER_MIN_RAD, width_rad])
	t.travelled = 3.0
	t._place()
	var near_w := t.global_basis.x.length() * FXTracer.WIDTH
	check(near_w <= FXTracer.WIDTH * 1.01, "tracer near the gun stays %.0f mm thin (%.0f mm)" % [FXTracer.WIDTH * 1000.0, near_w * 1000.0])
	var life := (start.distance_to(target) + FXTracer.LENGTH) / FXTracer.SPEED
	await seconds(life + 0.1)
	check(not is_instance_valid(t), "tracer frees itself once its tail reaches the target (%.2f s)" % life)
	w.queue_free()
	await frames(1)

# --- casings ------------------------------------------------------------------
func _test_casings_eject_and_come_to_rest() -> void:
	var w := _weapon("WPN_Pistol_01")
	await frames(2)
	check(w.eject != null, "pistol model has SOCKET_Eject")
	_shoot(w)
	var c := w.last_casing
	check(c != null, "pistol round ejects a casing")
	if c == null or w.eject == null:
		w.queue_free()
		return
	check(c.global_position.distance_to(w.eject.global_position) < 0.01, "casing leaves SOCKET_Eject")
	# TD-004: a weapon model's front is +Z, up +Y -> its right-hand side is front x up (= -X).
	# Regression: T-FX-02 first threw along +X, i.e. out of the LEFT side of every gun.
	var front := w.eject.global_basis.z.normalized()
	var right := front.cross(w.eject.global_basis.y.normalized())
	var vdir := c.velocity.normalized()
	check(vdir.dot(right) > 0.5 and c.velocity.y > 0.0, "casing is thrown to the gun's right and up (right %.2f)" % vdir.dot(right))
	check(vdir.dot(front) < 0.0, "casing flies back toward the shooter, not down range (front %.2f)" % vdir.dot(front))
	var p0 := c.global_position
	await seconds(2.0)
	check(is_instance_valid(c) and c.resting, "casing comes to rest within 2 s")
	if is_instance_valid(c):
		check(absf(c.global_position.y - c._radius) < 0.01, "casing lies on the floor (y %.3f)" % c.global_position.y)
		check(Vector2(c.global_position.x - p0.x, c.global_position.z - p0.z).length() > 0.3, "casing landed away from the gun")
		check(absf(c.global_basis.y.normalized().dot(Vector3.UP)) < 0.05, "casing lies on its side")
	w.queue_free()
	await frames(1)

func _test_casing_variants() -> void:
	for id in FIREARMS:
		var w := _weapon(id)
		await frames(2)
		_shoot(w)
		var c := w.last_casing
		if id in ShotFX.NO_CASING_IDS:
			check(c == null, "%s keeps its brass (no casing)" % id)
		else:
			var spec: Array = ShotFX.CASINGS[w.data.weapon_class]
			var m := c.mesh as CylinderMesh if c != null else null
			check(m != null and is_equal_approx(m.height, float(spec[1])) and w.eject != null
					and c.global_position.distance_to(w.eject.global_position) < 0.01,
					"%s ejects a %.0f mm %s case from SOCKET_Eject" % [id, float(spec[1]) * 1000.0, w.data.weapon_class])
			if id == "WPN_Shotgun_01" and m != null:
				var mat := m.material as StandardMaterial3D
				check(mat.albedo_color.r > mat.albedo_color.g * 3.0 and mat.metallic == 0.0, "shotgun ejects a red plastic shell")
		w.queue_free()
		await frames(1)

func _test_casings_are_capped_and_expire() -> void:
	var w := _weapon("WPN_SMG_01")
	await frames(2)
	for i in 40:
		_shoot(w)
		await frames(1)
	check(FXCasing.live_count() <= FXCasing.MAX_LIVE and FXCasing.live_count() > 0,
			"live casings capped at %d (%d after 40 rounds)" % [FXCasing.MAX_LIVE, FXCasing.live_count()])
	await seconds(FXCasing.LIFETIME + 0.2)
	check(FXCasing.live_count() == 0, "every casing is gone after %.0f s (%d left)" % [FXCasing.LIFETIME, FXCasing.live_count()])
	w.queue_free()
	await frames(1)
