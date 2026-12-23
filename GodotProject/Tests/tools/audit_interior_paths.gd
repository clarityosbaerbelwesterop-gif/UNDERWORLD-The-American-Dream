extends SceneTree
## T-OW-19 - plan of a furnished shop as the player's capsule sees it ('.' free, '#' blocked) + what blocks the door.
##   godot --headless --path GodotProject --script res://Tests/tools/audit_interior_paths.gd
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	for i in 60:
		await physics_frame
	var it := w.get_node("Interiors") as InteriorSystem
	for key in ["liquor", "cleaners", "garage"]:
		var site := {}
		for s: String in it.config.tapes.sites:
			if it.index[s].type.key == key:
				site = it.index[s]
				break
		w.player.global_position = site.xform * Vector3(0, 0.3, float(site.type.room[1]) + 3.0)
		for i in 600:
			await physics_frame
			if it.open_sites.has(site.id):
				break
		for i in 30:
			await physics_frame
		print("[AUDIT] ", site.id, " player y ", w.player.global_position.y)
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.75
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.collision_mask = 1
		var sp := w.get_world_3d().direct_space_state
		var rx := int(float(site.type.room[0]) / 0.2) + 2
		var rz := int(float(site.type.room[1]) / 0.2) + 2
		for z in range(-rz, rz + 14):
			var line := ""
			for x in range(-rx, rx + 1):
				q.transform = Transform3D(Basis.IDENTITY, site.xform * Vector3(x * 0.2, 0.26 + 0.875, z * 0.2))
				line += "." if sp.intersect_shape(q, 1).is_empty() else "#"
			print("[AUDIT] ", line)
		for z in range(rz + 6, rz - 8, -1):
			q.transform = Transform3D(Basis.IDENTITY, site.xform * Vector3(0, 0.26 + 0.875, z * 0.2))
			for h in sp.intersect_shape(q, 4):
				var o := h.collider as Node3D
				print("[AUDIT] z %.1f: %s / %s" % [z * 0.2, o.name, o.owner.name if o.owner else o.get_parent().name])
			var ray := PhysicsRayQueryParameters3D.create(site.xform * Vector3(0, 2.2, z * 0.2), site.xform * Vector3(0, -1, z * 0.2), 1)
			var g := sp.intersect_ray(ray)
			print("[AUDIT] z %.1f floor %.3f" % [z * 0.2, g.position.y if g else -9.0])
	quit(0)
