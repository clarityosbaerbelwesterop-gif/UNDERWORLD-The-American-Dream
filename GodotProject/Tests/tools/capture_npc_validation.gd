extends SceneTree
## T-ART-06 NPC motion-validation capture: one NPC per Movie Maker run.
## Three clips, two views, two seconds per view. The overlay identifies the
## model, clip, view, renderer and measured values from its anim_report.json.
##
##   UW_NPC_ID=SK_NPC_Marco UW_CAPTURE_DIR=/abs/out \
##     Tools/godot_phase8_capture.sh --renderer compat --res 960x540 \
##     --movie /tmp/l4_marco.avi --fps 30 --frames 400 \
##     --script res://Tests/tools/capture_npc_validation.gd
##
## Convert the temporary AVI to MP4 for LFS storage; do not commit the AVI.
## Look/motion review only: never infer or quote rendering performance.

const SUN := preload("res://Scripts/game/sun_preset.gd")
const CLIPS := ["A_Humanoid_Idle", "A_Humanoid_Walk", "A_Humanoid_Aim_Pistol_Idle"]
const VIEWS := ["front", "side"]
const NPC_IDS := [
	"SK_NPC_Marco",
	"SK_NPC_Cartel_A",
	"SK_NPC_Cartel_B",
	"SK_NPC_Civilian_Female",
	"SK_NPC_Civ_Kit",
	"SK_NPC_Civilian_C",
	"SK_NPC_Cop_LA",
	"SK_NPC_Sam",
]
const FRAMES_PER_VIEW := 60

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _renderer_label() -> String:
	match OS.get_environment("UW_CAPTURE_RENDERER"):
		"fwdplus":
			return "Forward Plus / Vulkan / lavapipe (CPU), not GPU performance"
		_:
			return "gl_compatibility / OpenGL / llvmpipe (CPU), not shipping renderer"

func _metrics(report: Dictionary, clip: String) -> String:
	var clips: Dictionary = report.get("clips", {})
	var values: Dictionary = clips.get(clip, {})
	match clip:
		"A_Humanoid_Walk":
			return "report: speed %.2f m/s | foot slide %.2f cm" % [
				float(values.get("speed", 0.0)),
				100.0 * float(values.get("foot_sliding_m", 0.0)),
			]
		"A_Humanoid_Aim_Pistol_Idle":
			return "report: aim reach clamp %.2f cm" % (
				100.0 * float(values.get("reach_clamp_m", 0.0))
			)
		_:
			return "report: in-place loop | shared 53-bone humanoid rig"

func _set_camera(cam: Camera3D, view: String) -> void:
	if view == "front":
		cam.position = Vector3(0.0, 1.15, -3.4)
	else:
		cam.position = Vector3(3.4, 1.15, 0.0)
	cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)

func _run() -> void:
	var npc_id := OS.get_environment("UW_NPC_ID")
	if npc_id.is_empty():
		npc_id = NPC_IDS[0]
	if not NPC_IDS.has(npc_id):
		push_error("Unknown UW_NPC_ID: %s" % npc_id)
		quit(2)
		return
	var out_dir := OS.get_environment("UW_CAPTURE_DIR")
	if out_dir.is_empty():
		out_dir = "/tmp/l4_npc_validation"
	DirAccess.make_dir_recursive_absolute(out_dir)

	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(SUN.make_sun("midday"))
	var world_environment := WorldEnvironment.new()
	world_environment.environment = (SUN.environment("midday") as Environment).duplicate()
	stage.add_child(world_environment)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30.0, 30.0)
	ground.mesh = plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.42, 0.41, 0.39)
	ground.material_override = ground_material
	stage.add_child(ground)

	var model_path := "res://Assets/Characters/%s/%s.glb" % [npc_id, npc_id]
	if not ResourceLoader.exists(model_path):
		push_error("Missing NPC asset: %s" % model_path)
		quit(3)
		return
	var npc := (load(model_path) as PackedScene).instantiate() as Node3D
	npc.rotation = Vector3(0.0, PI, 0.0) # Godot front +Z faces the front camera at -Z.
	stage.add_child(npc)
	var animation_player := _find_animation_player(npc)
	if animation_player == null:
		push_error("No AnimationPlayer in %s" % model_path)
		quit(4)
		return
	for clip in CLIPS:
		if not animation_player.has_animation(clip):
			push_error("Missing animation %s in %s" % [clip, model_path])
			quit(5)
			return

	var report_path := "res://Assets/Characters/%s/%s.anim_report.json" % [npc_id, npc_id]
	var report_value = JSON.parse_string(FileAccess.get_file_as_string(report_path))
	var report: Dictionary = report_value if report_value is Dictionary else {}

	var camera := Camera3D.new()
	camera.fov = 38.0
	stage.add_child(camera)
	camera.make_current()
	_set_camera(camera, "front")

	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	var label := Label.new()
	label.position = Vector2(14.0, 12.0)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	canvas.add_child(label)

	await frames(3)
	for clip in CLIPS:
		var animation := animation_player.get_animation(clip)
		animation.loop_mode = Animation.LOOP_LINEAR
		animation_player.play(clip, 0.0, 1.0)
		animation_player.seek(0.0, true)
		for view in VIEWS:
			_set_camera(camera, view)
			label.text = "T-ART-06 MOTION | %s\n%s | %s\n%s\n%s" % [
				npc_id,
				clip,
				view,
				_metrics(report, clip),
				_renderer_label(),
			]
			print("[NPC_MOTION] %s | %s | %s" % [npc_id, clip, view])
			await frames(FRAMES_PER_VIEW / 2)
			var still_path := out_dir.path_join("%s_%s_%s.png" % [npc_id, clip, view])
			var save_error := root.get_viewport().get_texture().get_image().save_png(still_path)
			if save_error != OK:
				push_error("Could not save %s (error %s)" % [still_path, save_error])
				quit(6)
				return
			await frames(FRAMES_PER_VIEW / 2)
	print("[NPC_MOTION] PASS capture %s: 3 clips x 2 views x 2 s" % npc_id)
	quit(0)
