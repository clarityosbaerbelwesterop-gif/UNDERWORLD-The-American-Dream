extends SceneTree
## T-FX-02 (C3) - the shot visuals IN MOTION for review: real Weapons fire through their own trigger and
## fire rate (no cooldown reset) at a night-time concrete wall and a metal box. Muzzle flash, tracers,
## impacts, bullet holes and casings as the player would see them, plus a side view of a rifle burst.
##   Tools/godot_phase8_capture.sh --renderer fwdplus --res 960x540 --movie /abs/out.avi --fps 30 \
##       --frames 330 --script res://Tests/tools/record_shot_fx.gd
## Look only (lavapipe = CPU Vulkan), never performance. Movie Maker fixes the frame time, so the
## timing in the video is game time.

const SUN := preload("res://Scripts/game/sun_preset.gd")
const GUN_POS := Vector3(0, 1.4, 8.0)     # fires down -Z at the wall (front face z = 0)

var stage: Node3D
var cam: Camera3D

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func solid(size: Vector3, pos: Vector3, col: Color, group := "") -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	if group != "":
		b.add_to_group(group)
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
	mat.roughness = 0.85
	mat.metallic = 0.8 if group == "surface_metal" else 0.0
	mi.material_override = mat
	b.add_child(mi)
	stage.add_child(b)
	b.global_position = pos

func gun(id: String, pos: Vector3) -> Weapon:
	var w := Weapon.new()
	w.data = CombatDB.weapon(id).duplicate() as WeaponData
	w.spread_seed = 7
	stage.add_child(w)
	w.global_transform = Transform3D(Basis(Vector3.UP, PI), pos)   # TD-004: model front +Z -> face -Z
	return w

## Holds the trigger for `secs` seconds of game time, aiming at `target`; the weapon's own fire rate
## and spread decide when and where rounds go (SEMI weapons get a fresh press every `tap` s).
func hold(w: Weapon, target: Vector3, secs: float, tap := 0.0) -> void:
	var n := int(secs * 30.0)
	var since := 999.0
	for i in n:
		var dir := (target - w.global_position).normalized()
		var press := i == 0 or (tap > 0.0 and since >= tap)
		if press:
			since = 0.0
		w.trigger(press, true, w.global_position, dir, {})
		since += 1.0 / 30.0
		await process_frame

func _run() -> void:
	await process_frame                      # the root joins the tree after _initialize
	stage = Node3D.new()
	root.add_child(stage)
	var we := WorldEnvironment.new()
	we.environment = (SUN.environment("night") as Environment).duplicate()
	stage.add_child(we)
	stage.add_child(SUN.make_sun("night"))
	var lamp := OmniLight3D.new()            # a street lamp so wall, holes and casings read at night
	lamp.light_color = Color(1.0, 0.82, 0.6)
	lamp.light_energy = 2.2
	lamp.omni_range = 14.0
	stage.add_child(lamp)
	lamp.global_position = Vector3(-3.0, 4.5, 4.0)
	solid(Vector3(40, 0.1, 40), Vector3(0, -0.05, 0), Color(0.3, 0.3, 0.3))
	solid(Vector3(14, 6, 0.3), Vector3(0, 3, -0.15), Color(0.58, 0.56, 0.52))
	solid(Vector3(1.2, 1.0, 1.2), Vector3(2.2, 0.5, 3.0), Color(0.35, 0.38, 0.42), "surface_metal")
	cam = Camera3D.new()
	stage.add_child(cam)
	cam.make_current()
	cam.fov = 60
	await frames(12)                         # first lavapipe frames compile shaders

	# A) over the right shoulder (third-person camera): SMG full auto at the wall, 1.6 s
	var smg := gun("WPN_SMG_01", GUN_POS)
	cam.global_position = GUN_POS + Vector3(0.55, 0.35, 1.6)
	cam.look_at(GUN_POS + Vector3(0, 0, -8), Vector3.UP)
	await frames(6)
	await hold(smg, Vector3(-0.6, 1.6, 0), 1.6)
	await frames(24)

	# B) side view at the muzzle: rifle bursts (flash side plume, casings to the gun's right).
	#    Used guns are parked below the floor: ShotMarks is top level, so their holes stay on the wall.
	smg.global_position = Vector3(0, -50, 0)
	var rifle := gun("WPN_Rifle_01", GUN_POS)
	await frames(3)
	var mz := rifle.muzzle.global_position
	cam.fov = 45
	cam.global_position = mz + Vector3(2.6, 0.25, -0.6)
	cam.look_at(mz + Vector3(0, -0.1, -0.6), Vector3.UP)
	for b in 3:
		await hold(rifle, Vector3(0.4 * b, 1.5, 0), 0.3)
		await frames(10)
	await frames(12)

	# C) shotgun into the metal box (sparks, red shells), from behind and left
	rifle.global_position = Vector3(0, -50, 0)
	var sg := gun("WPN_Shotgun_01", GUN_POS + Vector3(-0.5, 0, 0))
	cam.fov = 60
	cam.global_position = GUN_POS + Vector3(-1.6, 0.6, 1.8)
	cam.look_at(Vector3(2.2, 0.8, 3.0), Vector3.UP)
	await frames(4)
	await hold(sg, Vector3(2.2, 0.6, 3.0), 2.4, 0.8)
	await frames(10)

	# D) slow push-in on the SMG's bullet holes in the wall
	cam.fov = 40
	for i in 60:
		var t := i / 59.0
		cam.global_position = Vector3(-0.6, 1.6, 0).lerp(Vector3(-0.2, 1.6, 0), t) + Vector3(0.6, 0.05, 2.6 - 1.4 * t)
		cam.look_at(Vector3(-0.6, 1.6, 0), Vector3.UP)
		await process_frame
	print("[SHOT_FX_REC] done holes smg=%d rifle=%d shotgun=%d" % [smg.get_impact_count(), rifle.get_impact_count(), sg.get_impact_count()])
	quit(0)
