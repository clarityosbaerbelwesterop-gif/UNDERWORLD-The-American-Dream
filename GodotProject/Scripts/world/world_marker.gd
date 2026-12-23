## T-MIS-08 - the ring of light on the ground that says "here": story, side jobs, deliveries. One look for all
## of them, soft on every edge, with its name only for whoever stands close enough to read it. Goes dark
## while a conversation is filmed (WorldMarker.quiet), so no scene is played in front of a yellow wall.
## Negative control: UW_MARKER_SABOTAGE=1 (debug builds) keeps them lit in every scene.
class_name WorldMarker
extends Node3D

const READ_FROM := 16.0                ## metres at which the name is fully there
const READ_FADE := 8.0
const SHADER := preload("res://Scripts/world/world_marker.gdshader")
static var quiet := false

var label: Label3D
var _look: Node3D

static func make(tint: Color, radius: float, height: float, text := "", label_y := 2.2) -> WorldMarker:
	var m := WorldMarker.new()
	m.add_to_group(&"world_markers")
	m._look = Node3D.new()
	m._look.name = "Look"
	m.add_child(m._look)
	var disc := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	plane.material = _paint(tint, true)
	disc.mesh = plane
	disc.position.y = 0.05
	m._add(disc)
	if height > 0.1:
		var wall := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = radius * 0.93
		tube.bottom_radius = radius * 0.93
		tube.height = height
		tube.cap_top = false
		tube.cap_bottom = false
		tube.rings = 1
		tube.radial_segments = 40
		tube.material = _paint(tint, false)
		wall.mesh = tube
		wall.position.y = height * 0.5
		m._add(wall)
	if text != "":
		m.label = Label3D.new()
		m.label.name = "Label"
		m.label.text = text
		m.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		m.label.font_size = 40
		m.label.pixel_size = 0.0045
		m.label.outline_size = 9
		m.label.outline_modulate = Color(0, 0, 0, 0.75)
		m.label.modulate = tint.lightened(0.55)
		m.label.position.y = label_y
		m.label.visible = false
		m._look.add_child(m.label)
	return m

static func _paint(tint: Color, ground: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	mat.set_shader_parameter("ground", ground)
	return mat

func _add(mi: MeshInstance3D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 130.0
	_look.add_child(mi)

static func _sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_MARKER_SABOTAGE") == "1"

func is_lit() -> bool:
	return is_visible_in_tree() and _look.visible

func _process(_delta: float) -> void:
	_look.visible = not quiet or _sabotage()
	if label == null or not _look.visible or not is_visible_in_tree():
		return
	var cam := get_viewport().get_camera_3d()
	var away := cam.global_position.distance_to(global_position) if cam != null else INF
	var ink := 1.0 - clampf((away - READ_FROM) / READ_FADE, 0.0, 1.0)
	label.visible = ink > 0.02
	if label.visible:
		label.modulate.a = ink
		label.outline_modulate.a = ink * 0.75
