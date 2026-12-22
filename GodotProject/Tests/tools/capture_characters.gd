extends SceneTree
## Character studio (T-LOOK-08 / T-CHAR-02): every character in the engine, in the shipped light
## (SunPreset + environment), posed with its own clips. One picture per view, for before/after sheets.
##
##   UW_CHARACTERS=SK_Jason,SK_NPC_Sam UW_VIEWS=front,quarter,back,face UW_CLIP=Idle \
##   UW_CAPTURE_DIR=/abs/out Tools/godot_phase8_capture.sh --renderer fwdplus --res 720x1080 \
##     --script res://Tests/tools/capture_characters.gd
## Optional: UW_LOOK=golden_hour|midday|overcast|night (default golden_hour), UW_CLIP_TIME=seconds,
## UW_SHOT_PREFIX=name. Look only, never performance.

const SUN := preload("res://Scripts/game/sun_preset.gd")
## view -> [camera direction in degrees around the figure (0 = from the front), height, distance, look-at height, fov]
const VIEWS := {
	"front": [0.0, 1.15, 4.3, 0.94, 27.0],
	"quarter": [35.0, 1.35, 4.3, 0.94, 27.0],
	"side": [90.0, 1.15, 4.3, 0.94, 27.0],
	"back": [180.0, 1.35, 4.3, 0.94, 27.0],
	"play": [160.0, 1.75, 2.9, 1.18, 45.0],
	"torso": [20.0, 1.45, 2.0, 1.22, 27.0],
	"torso_back": [200.0, 1.55, 2.0, 1.22, 27.0],
	"face": [14.0, 1.70, 0.95, 1.66, 24.0],
	"face_side": [75.0, 1.70, 0.95, 1.66, 24.0],
	"head_back": [165.0, 1.80, 1.1, 1.66, 24.0],
	"shoes": [30.0, 0.55, 1.6, 0.16, 24.0],
	"legs": [20.0, 0.70, 2.0, 0.42, 28.0],
}

func _initialize() -> void:
	_run()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _player_of(n: Node) -> AnimationPlayer:
	for p in n.find_children("*", "AnimationPlayer", true, false):
		return p as AnimationPlayer
	return null

func _run() -> void:
	var out := OS.get_environment("UW_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(out)
	var look := OS.get_environment("UW_LOOK") if OS.has_environment("UW_LOOK") else "golden_hour"
	var views := (OS.get_environment("UW_VIEWS") if OS.has_environment("UW_VIEWS") else "front,quarter,back,face").split(",", false)
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(SUN.make_sun(look))
	var we := WorldEnvironment.new()
	we.environment = (SUN.environment(look) as Environment).duplicate()
	stage.add_child(we)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.33, 0.32, 0.31)
	gm.roughness = 0.95
	ground.material_override = gm
	stage.add_child(ground)
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.make_current()
	await _frames(3)                          # the tree is live only after the first frame
	var sun := stage.get_child(0) as DirectionalLight3D
	var to_sun := sun.global_basis.z if sun != null else Vector3.BACK
	var sun_yaw := rad_to_deg(atan2(to_sun.x, to_sun.z)) + 35.0      # sun over the figure's shoulder line, on the face
	for id in OS.get_environment("UW_CHARACTERS").split(",", false):
		var path := "res://Assets/Characters/%s/%s.glb" % [id, id]
		var packed := load(path) as PackedScene
		if packed == null:
			push_error("cannot load %s" % path)
			continue
		var fig := packed.instantiate() as Node3D
		stage.add_child(fig)
		var pl := _player_of(fig)
		var want := OS.get_environment("UW_CLIP") if OS.has_environment("UW_CLIP") else "Idle"
		if pl != null and want != "T":
			var best := ""                      # "Idle" is A_Jason_Idle, not A_Jason_Aim_Pistol_Idle
			for a in pl.get_animation_list():
				if String(a).ends_with("_" + want) and (best == "" or String(a).length() < best.length()):
					best = String(a)
			if best != "":
				pl.play(best)
				pl.seek(float(OS.get_environment("UW_CLIP_TIME")) if OS.has_environment("UW_CLIP_TIME") else 0.4, true)
				pl.pause()
		for v in views:
			var d: Array = VIEWS[v]
			var a := deg_to_rad(float(d[0]) + sun_yaw)
			fig.rotation.y = deg_to_rad(sun_yaw)
			cam.fov = d[4]
			cam.position = Vector3(sin(a) * float(d[2]), d[1], cos(a) * float(d[2]))
			cam.look_at_from_position(cam.position, Vector3(0, d[3], 0), Vector3.UP)
			await _frames(10)
			await RenderingServer.frame_post_draw
			var img := root.get_viewport().get_texture().get_image()
			var f := out.path_join("%s%s_%s.png" % [OS.get_environment("UW_SHOT_PREFIX"), id, v])
			img.save_png(f)
			print("[SHOT] ", f)
		stage.remove_child(fig)
		fig.free()
	quit(0)
