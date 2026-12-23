# UNDERWORLD - the people in the cars (T-OW-20). Traffic, taxis and cruisers used to drive themselves.
#
# A driver is a picture, not an NPC: the body model is posed once with the seated clip of the shared library,
# baked into a plain mesh and then shared by everybody with that body (clothes tinted per person, PedLooks).
# No skeleton, no brain, no collision per car. What makes him a person is what happens to him:
#   take_over()  the player pulled the door open: he is out on the street and runs (TrafficSystem)
#   hit()        a round through his window: he slumps over the wheel and the car rolls out
class_name CarCrew
extends RefCounted

const DRIVER := &"CrewDriver"
const PASSENGER := &"CrewPassenger"
const SEATS := {DRIVER: &"SOCKET_Seat_Driver", PASSENGER: &"SOCKET_Seat_Passenger"}
const SLOTS := {DRIVER: "sit_driver", PASSENGER: "sit_passenger"}
const VISIBLE_TO := 42.0        # m; behind glass nobody is recognised from further away
const COP := "SK_NPC_Cop_LA"
const UNSEEN := ["_Teeth", "_Eyelashes", "_Shoes"]   # nobody sees these through a car window

static var _baked: Dictionary = {}      # "body|slot|slumped" -> ArrayMesh

## Negative control (debug builds): UW_CREW_SABOTAGE=empty (cars drive themselves again).
static func sabotage() -> String:
	return OS.get_environment("UW_CREW_SABOTAGE").strip_edges() if OS.is_debug_build() else ""


## Puts somebody with `look` (PedLooks.pick) on a seat of `car`, which has to be in the tree.
static func seat(car: Vehicle, look: Dictionary, looks: PedLooks, place := DRIVER) -> MeshInstance3D:
	if car == null or sabotage() == "empty" or car.get_node_or_null(NodePath(place)) != null:
		return null
	var socket := car.get_socket(SEATS[place])
	var mesh := _mesh(car, String(look.get("body", "")), place, false)
	if socket == null or mesh == null:
		return null
	var m := MeshInstance3D.new()
	m.name = place
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = VISIBLE_TO
	m.visibility_range_end_margin = 4.0
	car.add_child(m)
	m.transform = Transform3D((car.global_basis.inverse() * socket.global_basis).orthonormalized(), car.to_local(socket.global_position))
	m.set_meta(&"uw_look", look)
	if looks != null:
		for i in mesh.get_surface_count():
			var base := mesh.surface_get_material(i) as StandardMaterial3D
			for suffix: String in look.get("tints", {}):
				if base != null and base.resource_name.ends_with("_" + suffix):
					m.set_surface_override_material(i, looks.tinted(base, look["tints"][suffix]))
	return m


static func of(car: Node, place := DRIVER) -> MeshInstance3D:
	return car.get_node_or_null(NodePath(place)) as MeshInstance3D


static func is_dead(car: Node) -> bool:
	var d := of(car)
	return d != null and d.has_meta(&"uw_dead")


## Everybody gets out. Returns what they looked like, driver first.
static func clear(car: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for place: StringName in SEATS:
		var m := of(car, place)
		if m != null:
			if not m.has_meta(&"uw_dead"):
				out.append(m.get_meta(&"uw_look"))
			car.remove_child(m)
			m.queue_free()
	return out


## The driver is dead: same person, slumped forward.
static func kill(car: Vehicle) -> bool:
	var m := of(car)
	if m == null or m.has_meta(&"uw_dead"):
		return false
	m.set_meta(&"uw_dead", true)
	var mesh := _mesh(car, String((m.get_meta(&"uw_look") as Dictionary).get("body", "")), DRIVER, true)
	if mesh != null:
		m.mesh = mesh
	return true


static func _mesh(where: Node, body: String, place: StringName, slumped: bool) -> ArrayMesh:
	var key := "%s|%s|%s" % [body, place, slumped]
	if not _baked.has(key):
		_baked[key] = _bake(where, body, SLOTS[place], slumped)
	return _baked[key]


static func _bake(where: Node, body: String, slot: String, slumped: bool) -> ArrayMesh:
	var path := "res://Assets/Characters/%s/%s.glb" % [body, body]
	if not ResourceLoader.exists(path) or not where.is_inside_tree():
		return null
	var stage := Node3D.new()
	where.get_tree().root.add_child(stage)
	stage.global_position = Vector3(0, -400, 0)
	var actor := CharacterVisual.new()
	actor.clip_prefix = CharacterVisual.SHARED_PREFIX
	stage.add_child(actor)
	actor.set_model(load(path) as PackedScene)
	var out: ArrayMesh = null
	var sk := actor.find_skeleton()
	if sk != null and actor.set_seated(slot, stage):
		actor.animation_player.seek(0.0, true)
		for mod in sk.get_children():
			if mod is SkeletonModifier3D:
				(mod as SkeletonModifier3D).active = false
		if slumped:
			for turn: Array in [["Spine", 24.0], ["Chest", 22.0], ["Neck", 26.0], ["Head", 18.0]]:
				var b := sk.find_bone(turn[0])
				if b >= 0:
					sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion(Vector3.RIGHT, deg_to_rad(turn[1])))
		sk.force_update_all_bone_transforms()
		out = _merge(actor, sk)
	stage.queue_free()
	return out


## One mesh out of the second level of detail (about 4,000 triangles): he sits behind glass, in motion.
static func _merge(actor: CharacterVisual, sk: Skeleton3D) -> ArrayMesh:
	var parts := sk.find_children("*", "MeshInstance3D", true, false)
	parts = parts.filter(func(p: Node) -> bool: return not UNSEEN.any(func(s: String) -> bool: return String(p.name).contains(s)))
	var wanted := parts.filter(func(p: Node) -> bool: return String(p.name).contains("LOD2"))
	if wanted.is_empty():
		wanted = parts.filter(func(p: Node) -> bool: return not String(p.name).contains("LOD"))
	var out := ArrayMesh.new()
	for part: MeshInstance3D in wanted:
		if part.mesh == null:
			continue
		var to_actor := actor.global_transform.affine_inverse() * sk.global_transform
		var pose: Array[Transform3D] = []
		if part.skin == null:
			continue
		for b in part.skin.get_bind_count():
			var bone := part.skin.get_bind_bone(b)
			if part.skin.get_bind_name(b) != &"":
				bone = sk.find_bone(part.skin.get_bind_name(b))
			pose.append(to_actor * sk.get_bone_global_pose(maxi(bone, 0)) * part.skin.get_bind_pose(b))
		for i in part.mesh.get_surface_count():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _posed(part.mesh.surface_get_arrays(i), pose))
			var material := part.get_active_material(i)
			out.surface_set_material(out.get_surface_count() - 1, material)
	return out if out.get_surface_count() > 0 else null


## The surface with every vertex where its bones hold it. (MeshInstance3D can bake a pose itself, but only with a
## real renderer behind it - not in the headless tests.)
static func _posed(from: Array, pose: Array[Transform3D]) -> Array:
	var at: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var normal: PackedVector3Array = from[Mesh.ARRAY_NORMAL]
	var tangent: Variant = from[Mesh.ARRAY_TANGENT]
	var bones: PackedInt32Array = from[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = from[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(at.size(), 1)
	for v in at.size():
		var p := Vector3.ZERO
		var n := Vector3.ZERO
		var t := Vector3.ZERO
		var along := Vector3(tangent[v * 4], tangent[v * 4 + 1], tangent[v * 4 + 2]) if tangent != null else Vector3.ZERO
		for k in per:
			var w := weights[v * per + k]
			if w < 0.01:
				continue
			var m := pose[bones[v * per + k]]
			p += (m * at[v]) * w
			n += (m.basis * normal[v]) * w
			t += (m.basis * along) * w
		at[v] = p
		normal[v] = n.normalized()
		if tangent != null:
			t = t.normalized()
			tangent[v * 4] = t.x
			tangent[v * 4 + 1] = t.y
			tangent[v * 4 + 2] = t.z
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = at
	out[Mesh.ARRAY_NORMAL] = normal
	out[Mesh.ARRAY_TANGENT] = tangent
	out[Mesh.ARRAY_TEX_UV] = from[Mesh.ARRAY_TEX_UV]
	out[Mesh.ARRAY_INDEX] = from[Mesh.ARRAY_INDEX]
	return out


## Poses everybody once while the city loads, so nobody does it in the middle of a drive.
static func prepare(where: Node, bodies: Array) -> void:
	if sabotage() != "empty":
		for body: String in bodies:
			for place: StringName in SEATS:
				_mesh(where, body, place, false)
