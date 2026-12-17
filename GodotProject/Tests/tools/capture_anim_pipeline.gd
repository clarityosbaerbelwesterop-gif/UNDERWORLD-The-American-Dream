extends SceneTree
## UNDERWORLD - T-ANIM-01 Teil 2: Animations-Pipeline Video-Capture.
## Rendert die sechs Abnahme-Videos als durchnummerierte PNG-Sequenz:
##   walk, run, sprint_stop, aim_run, reload, enter_exit
## Steuerung über Environment-Variablen:
##   UW_ANIM_MODE      walk|run|sprint_stop|aim_run|reload|enter_exit
##   UW_ANIM_FRAMES    Frames bei --fixed-fps 30 (Default 180 = 6 s)
##   UW_ANIM_OUT_DIR   Zielverzeichnis der Frames (Default /tmp/opencode/renders_anim/<mode>)
## Alles l\u00e4uft software-seitig (keine GPU; unter Xvfb f\u00e4llt der Renderer auf
## gl_compatibility/llvmpipe zur\u00fcck). UW_CAPTURE_RENDERER zeigt den Renderer
## (von Tools/godot_phase8_capture.sh gesetzt: fwdplus/lavapipe oder compat/llvmpipe).
## Jedes Video muss mit dem Renderer beschriftet werden; FPS werden bei Software-Render nicht zitiert.
const SUN := preload("res://Scripts/game/sun_preset.gd")
const HZ := 30.0

var _frame := 0
var _frames := 0
var _mode := ""
var _out_dir := ""
var _player: PlayerController
var _visual: CharacterVisual
var _car: Vehicle
var _cam: Camera3D
var _stage: Node3D
var _started := false
var _settle := 0
var _reloaded := false
var _hud: Label

## Ein-/Aussteigen-Zustandsautomat
var _ee_state := 0  # 0 = enter ausloesen, 1 = Fahrt, 2 = Exit ausloesen, 3 = fertig
var _ee_t := 0.0

func _initialize() -> void:
	_read_env()
	_build_stage()

func _read_env() -> void:
	_mode = OS.get_environment("UW_ANIM_MODE")
	var fs := OS.get_environment("UW_ANIM_FRAMES")
	_frames = int(fs) if fs != "" else 180
	_out_dir = OS.get_environment("UW_ANIM_OUT_DIR")
	if _out_dir == "":
		_out_dir = "/tmp/opencode/renders_anim/%s" % [_mode]
	DirAccess.make_dir_recursive_absolute(_out_dir)
	root.size = Vector2i(1280, 720)
	print("[ANIM_CAPTURE] mode=%s frames=%d out=%s renderer=%s size=1280x720" % [_mode, _frames, _out_dir, OS.get_environment("UW_CAPTURE_RENDERER")])

func _build_stage() -> void:
	var stage := Node3D.new()
	stage.name = "AnimStage"
	root.add_child(stage)
	_stage = stage

	# Midday-Look-Preset (wie capture_pistol.gd): statisches Environment mit festem
	# Exposure - die Helligkeit bleibt ueber die ganze Aufnahme stabil.
	_stage.add_child(SUN.make_sun("midday"))
	var we := WorldEnvironment.new()
	we.environment = (SUN.environment("midday") as Environment).duplicate()
	_stage.add_child(we)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80.0, 80.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.41, 0.39)
	gm.roughness = 0.9
	ground.material_override = gm
	ground.position = Vector3.DOWN * 0.05
	_stage.add_child(ground)

	var player_scene := load("res://Scenes/Player/Player.tscn") as PackedScene
	var player := player_scene.instantiate() as PlayerController
	player.position = Vector3(0.0, 0.0, 0.0)
	player.input_enabled = false
	_stage.add_child(player)
	_player = player
	# CharacterVisual wird ueber player.visual erst nach den ready-Frames verfuegbar.

	var cam := Camera3D.new()
	cam.name = "CaptureCam"
	cam.fov = 60.0
	_stage.add_child(cam)
	cam.make_current()
	_cam = cam
	_build_hud()

func _build_hud() -> void:
	# Die Angabe liegt in jedem Frame selbst, nicht nur im Dateinamen oder Handoff.
	# Dadurch bleibt der Software-Renderer auch in kopierten/geteilten Videos erkennbar.
	var renderer := OS.get_environment("UW_CAPTURE_RENDERER")
	var renderer_text := "Renderer nicht angegeben"
	match renderer:
		"compat": renderer_text = "gl_compatibility / OpenGL / llvmpipe (CPU)"
		"fwdplus": renderer_text = "Forward Plus / Vulkan / lavapipe (CPU)"
	var layer := CanvasLayer.new()
	layer.name = "CaptureHud"
	_stage.add_child(layer)
	var background := ColorRect.new()
	background.position = Vector2(16.0, 16.0)
	background.size = Vector2(700.0, 104.0)
	background.color = Color(0.025, 0.035, 0.05, 0.82)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(background)
	_hud = Label.new()
	_hud.position = Vector2(32.0, 24.0)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_theme_color_override("font_color", Color.WHITE)
	_hud.add_theme_font_size_override("font_size", 20)
	_hud.text = "T-ANIM-01  |  %s\n%s\nSoftware-Render - kein GPU-/Performance-Nachweis" % [_mode.to_upper(), renderer_text]
	layer.add_child(_hud)

func _process(_delta: float) -> bool:
	if not _started:
		_settle += 1
		if _settle >= 4:
			_visual = _player.visual as CharacterVisual
		if _visual != null and _visual.animation_player != null:
			_started = true
		return false
	_tick(_delta)
	_save_frame()
	if _frame >= _frames:
		print("[ANIM_CAPTURE] done mode=%s frames=%d" % [_mode, _frame])
		quit(0)
	return false

func _save_frame() -> void:
	var vp := root.get_viewport()
	var tex := vp.get_texture()
	var img := tex.get_image()
	img.save_png(_out_dir.path_join("frame_%04d.png" % [_frame]))
	_frame += 1

func _set_camera(offset: Vector3, look_offset: Vector3 = Vector3(0.0, 1.0, 0.0)) -> void:
	_cam.global_position = _player.global_position + offset
	_cam.look_at(_player.global_position + look_offset, Vector3.UP)

func _tick(delta: float) -> void:
	_cam.make_current()  # eigene Capture-Kamera bleibt aktiv
	match _mode:
		"walk": _tick_locomotion(1.4, false, Vector3(-3.5, 1.7, 0.0), delta)
		"run": _tick_locomotion(3.5, false, Vector3(-3.5, 1.7, 0.0), delta)
		"sprint_stop": _tick_sprint_stop(delta)
		"aim_run": _tick_locomotion(1.4, true, Vector3(-2.8, 1.8, -1.6), delta)
		"reload": _tick_reload(delta)
		"enter_exit": _tick_enter_exit(delta)

func _tick_locomotion(speed: float, aiming: bool, cam_offset: Vector3, delta: float) -> void:
	if aiming:
		_player._set_aiming(true)
		_visual.set_aiming(true)
	_player.velocity = Vector3(0.0, 0.0, speed)
	_player.global_position = _player.global_position + Vector3(0.0, 0.0, speed) * delta
	_visual.update_from_player(_player, delta)
	_set_camera(cam_offset)

func _tick_sprint_stop(delta: float) -> void:
	var t := _frame / HZ
	var speed := 6.0
	if t >= 3.0:
		speed = clamp(6.0 * (5.0 - t) / 2.0, 0.0, 6.0) if t < 5.0 else 0.0
	_player._set_aiming(false)
	_visual.set_aiming(false)
	_player.velocity = Vector3(0.0, 0.0, speed)
	_player.global_position = _player.global_position + Vector3(0.0, 0.0, speed) * delta
	_visual.update_from_player(_player, delta)
	_set_camera(Vector3(-3.5, 1.7, 0.0))

func _tick_reload(delta: float) -> void:
	var t := _frame / HZ
	if t >= 1.0 and not _reloaded:
		_reloaded = true
		_visual.play_one_shot("reload")
	_player.velocity = Vector3.ZERO
	_visual.update_from_player(_player, delta)
	_set_camera(Vector3(0.0, 1.8, -3.0), Vector3(0.0, 1.4, 0.0))

func _tick_enter_exit(delta: float) -> void:
	if _car == null:
		var car_scene := load("res://Scenes/Vehicles/VH_Sedan_01.tscn") as PackedScene
		_car = car_scene.instantiate() as Vehicle
		_car.position = Vector3(0.0, 0.0, 5.0)
		_stage.add_child(_car)
		return  # warten, bis _ready die Sockets gebaut hat
	if _ee_state == 0:
		var probe := _car.get_socket(&"SOCKET_Enter_Left")
		if probe != null:
			_player.global_position = probe.global_position + Vector3(0.3, 0.0, 0.0)
			_player.velocity = Vector3.ZERO
			var ok := _car.enter(_player)
			if ok:
				_ee_state = 1
				_ee_t = 0.0
	elif _ee_state == 1:
		_ee_t += delta
		if _car.state == Vehicle.State.DRIVING and _ee_t >= 1.2:
			var ok := _car.request_exit()
			if ok:
				_ee_state = 2
				_ee_t = 0.0
	elif _ee_state == 2 and _car.state == Vehicle.State.IDLE:
		_ee_state = 3
	_player.velocity = Vector3.ZERO
	_visual.update_from_player(_player, delta)
	# Absolute Kamera (nicht spielerrelativ): Ein-/Aussteigen am Auto bildfuellend.
	var focus := _car.global_position + Vector3(0.0, 0.9, 0.0)
	if _ee_state == 0:
		# noch nicht eingestiegen: Kamera an der Fahrertuer, Auto im Bild
		var door := _car.get_socket(&"SOCKET_Exit_Left")
		var base: Vector3 = door.global_position if door != null else _car.global_position
		_cam.global_position = base + Vector3(2.4, 1.7, 1.4)
		_cam.look_at(focus, Vector3.UP)
	else:
		# eingestiegen/ausgestiegen: 3/4-Ansicht auf Auto + Spieler
		_cam.global_position = _car.global_position + Vector3(3.4, 2.1, 2.6)
		_cam.look_at(focus, Vector3.UP)
