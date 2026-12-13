extends SceneTree
## C12 look check: the open world's shared street materials (M_World_Asphalt / M_World_Concrete) dry
## and wet at night under sodium street lamps, seen from the gameplay camera's height. Made for the
## "golden glitter on the wet road" defect of the GPU acceptance (shot 05); quick to render.
##   UW_CAPTURE_DIR=/abs/dir Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 \
##       --script res://Tests/tools/capture_wet_road.gd
## Writes wet_road_dry.png, wet_road_wet.png. Look only (lavapipe = CPU Vulkan).

const SHARED := "res://Scenes/World/LA/Shared/"

func _initialize() -> void:
	_run()

func _plane(size: Vector2, pos: Vector3, mat: Material, parent: Node) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = mat
	parent.add_child(mi)
	mi.global_position = pos

func _run() -> void:
	await process_frame
	var out := OS.get_environment("UW_CAPTURE_DIR")
	if out == "":
		out = "/tmp/uw_wet_road"
	DirAccess.make_dir_recursive_absolute(out)
	var stage := Node3D.new()
	root.add_child(stage)
	var we := WorldEnvironment.new()
	we.environment = SunPreset.graded_environment("night")
	stage.add_child(we)
	stage.add_child(SunPreset.make_sun("night"))
	var asphalt := load(SHARED + "M_World_Asphalt.tres") as StandardMaterial3D
	var concrete := load(SHARED + "M_World_Concrete.tres") as StandardMaterial3D
	_plane(Vector2(10, 120), Vector3(0, 0, -50), asphalt, stage)
	for side in [-1.0, 1.0]:
		_plane(Vector2(4, 120), Vector3(side * 7.0, 0.15, -50), concrete, stage)
	for i in 5:                                   # sodium lamps every 24 m, both sides
		for side in [-1.0, 1.0]:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.72, 0.42)
			l.light_energy = 2.5
			l.omni_range = 16.0
			stage.add_child(l)
			l.global_position = Vector3(side * 5.5, 6.5, -6.0 - i * 24.0 - (12.0 if side > 0 else 0.0))
	var cam := Camera3D.new()
	cam.fov = 70
	stage.add_child(cam)
	cam.global_position = Vector3(0.6, 2.2, 4.0)
	cam.look_at(Vector3(0.0, 1.0, -40.0), Vector3.UP)
	cam.make_current()
	for i in 20:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out.path_join("wet_road_dry.png"))
	MaterialPass.wet(asphalt, 1.0)
	MaterialPass.wet(concrete, 1.0)
	for i in 8:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out.path_join("wet_road_wet.png"))
	print("[WET_ROAD] asphalt roughness=%.2f normal=%.2f spec=%.2f -> %s" % [asphalt.roughness, asphalt.normal_scale, asphalt.metallic_specular, out])
	quit(0)
