extends SceneTree
## T-FX-02 (C3) - the per-shot visuals of a REAL Weapon rendered in engine (Forward Plus): muzzle
## flash side view, bullet holes on concrete, a tracer in flight, casings in the air and on the floor.
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 960x540 \
##       --fixed-fps 30 --script res://Tests/tools/capture_shot_fx.gd
## Look only (lavapipe = CPU Vulkan), never performance.

const SUN := preload("res://Scripts/game/sun_preset.gd")
const GUN_POS := Vector3(0, 1.4, 6.0)     # fires down -Z at the wall (front face z = 0)

var stage: Node3D
var sun: DirectionalLight3D
var we: WorldEnvironment
var cam: Camera3D
var out := ""

func _initialize() -> void:
	_run()

func secs(s: float) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += 1.0 / 30.0

func snap(name: String, info: String) -> void:
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(out.path_join("%s.png" % name))
	print("[SHOT_FX] %s %s" % [name, info])

func light(preset: String) -> void:
	if sun != null:
		sun.queue_free()
	sun = SUN.make_sun(preset)
	stage.add_child(sun)
	we.environment = (SUN.environment(preset) as Environment).duplicate()

func solid(size: Vector3, pos: Vector3, col: Color) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.9
	mi.material_override = mat
	b.add_child(mi)
	stage.add_child(b)
	b.global_position = pos

func gun(id: String) -> Weapon:
	var w := Weapon.new()
	var d := CombatDB.weapon(id).duplicate() as WeaponData
	w.data = d
	w.spread_seed = 5
	stage.add_child(w)
	w.global_transform = Transform3D(Basis(Vector3.UP, PI), GUN_POS)   # TD-004: model front +Z -> face -Z
	return w

func fire(w: Weapon, dir: Vector3) -> Dictionary:
	w.cooldown = 0.0
	w.ammo = maxi(w.ammo, 1)
	w.is_reloading = false
	return w.trigger(true, true, w.global_position, dir.normalized(), {})

func _run() -> void:
	out = OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_shot_fx"
	DirAccess.make_dir_recursive_absolute(out)
	stage = Node3D.new()
	root.add_child(stage)
	we = WorldEnvironment.new()
	stage.add_child(we)
	light("midday")
	solid(Vector3(40, 0.1, 40), Vector3(0, -0.05, 0), Color(0.32, 0.31, 0.3))     # asphalt-grey floor
	solid(Vector3(12, 6, 0.3), Vector3(0, 3, -0.15), Color(0.58, 0.56, 0.52))     # concrete wall
	cam = Camera3D.new()
	stage.add_child(cam)
	cam.make_current()
	await secs(0.5)                       # first lavapipe frames compile shaders (black)

	# 1) bullet holes: a rifle grouping on concrete, daylight, close up
	var r := gun("WPN_Rifle_01")
	await secs(0.1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 14:
		fire(r, Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.04, 0.04), -1))
		await secs(0.07)
	await secs(1.5)                       # let muzzle/impact particles die
	cam.fov = 40
	cam.global_position = Vector3(0.5, 1.6, 1.3)
	cam.look_at(Vector3(0, 1.4, 0), Vector3.UP)
	await snap("01_bullet_holes_concrete_day", "holes=%d" % r.get_impact_count())

	# 2) the same holes at a grazing angle (normal map / no smear)
	cam.global_position = Vector3(1.6, 1.5, 0.5)
	cam.look_at(Vector3(0, 1.4, 0), Vector3.UP)
	await snap("02_bullet_holes_grazing", "")
	r.queue_free()

	# 3) muzzle flash side view at night (new star + cone)
	light("night")
	var p := gun("WPN_Rifle_01")
	await secs(0.2)
	var mz := p.muzzle.global_position
	cam.fov = 35
	cam.global_position = mz + Vector3(1.3, 0.12, -0.25)
	cam.look_at(mz + Vector3(0, 0, -0.25), Vector3.UP)
	fire(p, Vector3.FORWARD)
	await snap("03_muzzle_flash_side_night", "")
	await secs(0.5)
	# 3b) the same flash from the player's camera position (behind, over the right shoulder)
	cam.fov = 55
	cam.global_position = GUN_POS + Vector3(0.45, 0.3, 1.3)
	cam.look_at(mz + Vector3(0, 0, -3.0), Vector3.UP)
	fire(p, Vector3.FORWARD)
	await snap("03b_muzzle_flash_shoulder_night", "")
	await secs(0.5)

	# 4) tracer in flight, night, seen from beside the trajectory (how a bystander / the 3rd-person camera
	#    sees a tracer cross the frame); the sniper fires over the wall (top 3.5 m) into the night
	var s := gun("WPN_Sniper_01")
	await secs(0.2)
	var dir := Vector3(0, 1.0, -1).normalized()    # 45 deg: clears the 6 m wall 6 m ahead
	var m0 := s.muzzle.global_position
	# the grabbed image is the frame rendered after the shot's own frame: the head is one frame of flight
	# (SPEED / 30 fps = 12.7 m) out of the muzzle, so frame the trajectory there
	var aim_pt := m0 + dir * (FXTracer.SPEED / 30.0)
	cam.fov = 50
	cam.global_position = aim_pt + Vector3(6.0, -1.0, 3.0)
	cam.look_at(aim_pt, Vector3.UP)
	fire(s, dir)
	var tr := s.last_tracer
	await snap("04_tracer_night", "tracer=%s expected head=%s screen=%s" % [tr != null, aim_pt, cam.unproject_position(aim_pt)])
	s.queue_free()
	p.queue_free()

	# 5) casings in the air and on the floor: SMG burst, dusk light, low camera at the gun's right
	light("midday")
	var m := gun("WPN_SMG_01")
	await secs(0.2)
	cam.fov = 45
	cam.global_position = GUN_POS + Vector3(1.0, -0.2, -1.6)
	cam.look_at(GUN_POS + Vector3(0.7, -0.5, 0.1), Vector3.UP)
	for i in 10:
		fire(m, Vector3.FORWARD)
		await secs(0.067)
	await snap("05_casings_in_air", "live=%d" % FXCasing.live_count())
	await secs(1.5)
	var c := Vector3.ZERO
	var n := 0
	for k in m.get_node("ShotMarks").get_children():
		if k is FXCasing:
			c += (k as Node3D).global_position
			n += 1
	c = c / maxi(n, 1)
	cam.fov = 40
	cam.global_position = c + Vector3(0.35, 0.55, 0.55)
	cam.look_at(c, Vector3.UP)
	await snap("06_casings_on_floor", "live=%d centre=%s" % [FXCasing.live_count(), c])
	quit(0)
