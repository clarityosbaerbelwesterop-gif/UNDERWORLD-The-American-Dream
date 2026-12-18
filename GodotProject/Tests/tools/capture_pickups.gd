extends SceneTree
## T-WPN-07 evidence: weapon pickups in the LA open world, through a camera at eye height.
##   UW_CAPTURE_DIR=/tmp/x Tools/godot_phase8_capture.sh --renderer fwdplus --res 1920x1080 --script res://Tests/tools/capture_pickups.gd
## Shots: SMG pickup by day (3 m), the same at night, and the rifle drop of a killed gunman.

var out := "user://captures/pickups"
var w: WorldRoot
var cam: Camera3D

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(name: String) -> void:
	await frames(3)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("[PICKUP_CAP] ", name)

func stream_at(p: Vector3) -> void:
	var st := w.get_node("WorldStreamer") as WorldStreamer
	w.player.global_position = p
	for i in 120:
		await process_frame
		if st.pending.is_empty():
			break
	await frames(30)

func _run() -> void:
	await process_frame
	var d := OS.get_environment("UW_CAPTURE_DIR")
	if d != "":
		out = d
	DirAccess.make_dir_recursive_absolute(out)
	w = (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await frames(10)
	var sys := w.get_node("Pickups") as PickupSystem
	var pu: WeaponPickup = null
	for p in sys.pickups:
		if p.name == "PU_LA_SMG_EastHollow":   # block (5, 5), loop point 21
			pu = p
			break
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	if tod != null:
		tod.set_hour(15.0)
		tod._place_lamps()
	# keep the player out of his own pickup: on the same sidewalk, one loop point (~11 m) back
	var loop := WorldLayout.sidewalk_loop(5, 5)
	await stream_at(loop[20] + Vector3(0, PickupSystem.SIDEWALK_Y + 0.3, 0))
	w.player.visible = false
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 1500.0
	root.add_child(cam)
	var c := pu.global_position + Vector3(0, WeaponPickup.HOVER, 0)
	cam.global_position = c + Vector3(2.2, 0.75, 2.2)
	cam.look_at(c, Vector3.UP)
	cam.make_current()
	await frames(20)
	await shot("01_smg_pickup_day")
	if tod != null:
		tod.set_hour(22.0)
		tod._place_lamps()
	await frames(20)
	await shot("02_smg_pickup_night")
	# a gunman killed on the sidewalk drops his rifle
	if tod != null:
		tod.set_hour(15.0)
		tod._place_lamps()
	var npc := (load("res://Scenes/NPC/PT_NPC_Gunman.tscn") as PackedScene).instantiate() as NPCController
	CombatDB.apply(npc, "enemy_heavy")
	w.add_child(npc)
	npc.global_position = pu.global_position + Vector3(-3.0, 0.05, 0)
	await frames(10)
	var info := DamageInfo.new()
	info.amount = 10000.0
	info.armor_penetration = 1.0
	(npc.get_node("Health") as DamageReceiver).apply_damage(info)
	await frames(90)
	if npc.dropped != null and is_instance_valid(npc.dropped):
		var dc := npc.dropped.global_position + Vector3(0, WeaponPickup.HOVER * 0.6, 0)
		cam.global_position = dc + Vector3(2.6, 1.2, 1.6)
		cam.look_at(dc, Vector3.UP)
	await frames(10)
	await shot("03_rifle_drop_day")
	print("[PICKUP_CAP] done -> ", out)
	quit(0)
