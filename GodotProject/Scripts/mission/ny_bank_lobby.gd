## M09. Open just the Fulton bank for the duration of the mission, including
## when its streamed cell returns after leaving the neighbourhood. Dimensions
## match bank_ny() in props/buildings.py. Never edit a shared imported mesh.
extends Node3D

const BANK := "SM_NY_Bldg_Bank"
const FLOOR := "res://Scenes/World/NY/Shared/sidewalk.mesh"
const BENCH := "res://Assets/Props/SM_Prop_Workbench/SM_Prop_Workbench.glb"
const CASH := "res://Assets/Props/SM_Prop_CashBundle/SM_Prop_CashBundle.glb"
var _disabled := {}
var _shell: Node3D
var _originals := {}

func bind(streamer: WorldStreamer) -> void:
	streamer.cell_loaded.connect(_open)
	for c in streamer.loaded:
		_open(c, streamer.loaded[c])
	# The original portico is one 1.2 m high collider. Use the five visible
	# 20 cm steps and the plinth, with a clear path through the bronze doors.
	var body := StaticBody3D.new()
	add_child(body)
	for i in 5:
		_box(body, Vector3(0, 0, 13.64 - 0.32 * i), Vector3(14.5 - 0.3 * i, 0.2 * (i + 1), 0.32))
	_box(body, Vector3(0, 0, 10.6), Vector3(13, 1.2, 3.2))
	_box(body, Vector3.ZERO, Vector3(20, 1.2, 18))
	for sign_x in [-1.0, 1.0]:
		_box(body, Vector3(sign_x * 9.82, 0, 0), Vector3(0.36, 13.4, 18))
		_box(body, Vector3(sign_x * 5.7, 1.2, 8.82), Vector3(8.6, 12.2, 0.36))
		for x in [1.4, 4.4]:
			_box(body, Vector3(sign_x * x, 1.2, 11.5), Vector3(1.04, 8.6, 1.04))
	_box(body, Vector3(0, 6.4, 8.82), Vector3(2.8, 7, 0.36))
	_box(body, Vector3(0, 0, -8.82), Vector3(20, 13.4, 0.36))
	_box(body, Vector3(0, 12.4, 0), Vector3(20, 1, 18))
	# Reuse the project's procedural concrete slabs, counters and bundles.
	# Autoloads compile this script before GLBs exist during a cold import.
	var floor_mesh := load(FLOOR) as Mesh
	var bench_scene := load(BENCH) as PackedScene
	var cash_scene := load(CASH) as PackedScene
	for x in range(-8, 9, 4):
		for z in [-4.5, 4.5]:
			var slab := MeshInstance3D.new()
			slab.mesh = floor_mesh
			slab.scale.z = 0.9
			slab.position = Vector3(x, 1.2 - floor_mesh.get_aabb().end.y, z)
			add_child(slab)
	for x in [-4, -2, 0, 2, 4]:
		var counter := bench_scene.instantiate() as Node3D
		counter.position = Vector3(x, 1.2, -1)
		add_child(counter)
		if x != 0:
			var bundle := cash_scene.instantiate() as Node3D
			bundle.position = Vector3(x, 2.11, -1)
			add_child(bundle)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 6.8, 0)
	light.omni_range = 15
	light.light_color = Color(1, 0.92, 0.8)
	light.light_energy = 2.0
	add_child(light)

func _box(body: StaticBody3D, base: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = base + Vector3.UP * size.y * 0.5
	body.add_child(collider)

func _open(_cell_id: Vector2i, cell: Node3D) -> void:
	var buildings := cell.get_node_or_null("Buildings")
	if buildings == null:
		return
	for building in buildings.get_children():
		if building.scene_file_path.get_file().get_basename() != BANK or building.global_position.distance_to(global_position) > 0.2:
			continue
		_shell = building
		_disabled.clear()
		_originals.clear()
		var blocker := building.get_node_or_null("WallOccluder") as OccluderInstance3D
		if blocker != null:
			blocker.hide()
		for body in building.find_children("*", "StaticBody3D", true, false):
			_disabled[body] = body.collision_layer
			body.collision_layer = 0
		for mi in building.find_children("*", "MeshInstance3D", true, false):
			_open_door(mi)

func _open_door(mi: MeshInstance3D) -> void:
	var mesh := mi.mesh
	if mesh == null:
		return
	var opened := ArrayMesh.new()
	var previous: Array = []
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var mat := mesh.surface_get_material(i)
		previous.append(mi.get_surface_override_material(i))
		if mat != null and mat.resource_name.contains("MetalDark"):
			# The door is a recessed quad sharing a surface with window frames.
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			for j in range(0, indices.size(), 3):
				var p := points[indices[j]]
				if absf(p.x) < 1.41 and absf(p.z - 8.66) < 0.02:
					continue
				keep.append_array(indices.slice(j, j + 3))
			arrays[Mesh.ARRAY_INDEX] = keep
		opened.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		opened.surface_set_material(i, mat)
	_originals[mi] = [mesh, previous]
	mi.mesh = opened
	for i in opened.get_surface_count():
		var mat := mi.get_active_material(i) as BaseMaterial3D
		if mat != null:
			var two_sided := mat.duplicate() as BaseMaterial3D
			two_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.set_surface_override_material(i, two_sided)

func _exit_tree() -> void:
	if not is_instance_valid(_shell) or not _shell.is_inside_tree():
		return
	for body in _disabled:
		if is_instance_valid(body):
			body.collision_layer = _disabled[body]
	for mi in _originals:
		if is_instance_valid(mi):
			mi.mesh = _originals[mi][0]
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, _originals[mi][1][i])
	var blocker := _shell.get_node_or_null("WallOccluder") as OccluderInstance3D
	if blocker != null:
		blocker.show()
