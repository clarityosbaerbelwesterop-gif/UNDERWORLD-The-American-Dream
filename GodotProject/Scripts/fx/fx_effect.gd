# UNDERWORLD - one visual effect instance (P6, T-FX-01). Root of every Scenes/FX/FX_*.tscn.
#
# On ready it restarts all GPUParticles3D children and fades its OmniLight3D flash. Since T-FX-02 the
# layers draw flipbook sheets (Assets/FX/Textures) with Scripts/fx/spatial_fx_particle_*.gdshader. One-shot effects
# free themselves after `lifetime`; looping ones (smoke, fire, rain, steam) live until removed.
class_name FXEffect
extends Node3D

@export var lifetime := 1.0
@export var one_shot := true
@export var light_energy := 0.0
@export var light_fade := 0.1

var _age := 0.0
var _light: OmniLight3D

func _ready() -> void:
	var notex := sabotage_mode() == "notex"
	for c in find_children("*", "GPUParticles3D", true, false):
		var p := c as GPUParticles3D
		if notex and p.draw_pass_1 != null and p.draw_pass_1.surface_get_material(0) is ShaderMaterial:
			p.draw_pass_1 = QuadMesh.new()          # negative control: the T-FX-02 sheets never draw
		p.emitting = true
		if p.one_shot:
			p.restart()
	_light = get_node_or_null("Flash") as OmniLight3D
	if _light != null:
		_light.light_energy = light_energy

func _process(delta: float) -> void:
	_age += delta
	if _light != null and light_fade > 0.0:
		_light.light_energy = light_energy * clampf(1.0 - _age / light_fade, 0.0, 1.0)
	if one_shot and _age >= lifetime:
		queue_free()

## Debug builds only: UW_FX_SABOTAGE=notex drops the flipbook materials (test_fx_textures must FAIL).
## "1" stays test_fx's own negative control (every surface -> concrete).
static func sabotage_mode() -> String:
	return OS.get_environment("UW_FX_SABOTAGE") if OS.is_debug_build() else ""

## Spawns Scenes/FX/<id>.tscn at `xform` under `parent` (top level). Returns the effect or null.
static func spawn(id: String, parent: Node, xform: Transform3D, scale_mul := 1.0) -> FXEffect:
	var path := "res://Scenes/FX/%s.tscn" % id
	if parent == null or not parent.is_inside_tree() or not ResourceLoader.exists(path):
		return null
	var fx := (load(path) as PackedScene).instantiate() as FXEffect
	fx.top_level = true
	parent.add_child(fx)
	fx.global_transform = xform.scaled_local(Vector3.ONE * scale_mul)
	return fx

## Impact effect for what a shot hit: flesh (Hitbox), metal (vehicles), glass/wood by group,
## concrete otherwise.
static func impact_id_for(collider: Object) -> String:
	if collider is Hitbox:
		return "FX_Blood"
	if collider is VehicleBody3D or (collider is Node and (collider as Node).is_in_group(&"surface_metal")):
		return "FX_Impact_Metal"
	if collider is Node and (collider as Node).is_in_group(&"surface_glass"):
		return "FX_Impact_Glass"
	if collider is Node and (collider as Node).is_in_group(&"surface_wood"):
		return "FX_Impact_Wood"
	return "FX_Impact_Concrete"
