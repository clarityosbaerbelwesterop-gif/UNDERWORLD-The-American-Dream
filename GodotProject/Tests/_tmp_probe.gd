extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var ps: PackedScene = load("res://Assets/Vehicles/VH_Sedan_01/VH_Sedan_01.glb")
	var m := ps.instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	for nm in [&"SOCKET_Enter_Left", &"SOCKET_Enter_Right", &"SOCKET_SteeringWheel", &"SOCKET_Seat_Driver", &"SOCKET_Exit_Left", &"Door_FL", &"Wheel_FL"]:
		var n := m.find_child(String(nm), true, false) as Node3D
		if n == null:
			print(nm, " MISSING")
			continue
		var gt := n.global_transform
		print(nm, " pos=", gt.origin, " +Z=", gt.basis.z, " +X=", gt.basis.x)
	quit()
