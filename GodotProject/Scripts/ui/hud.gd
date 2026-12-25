# UNDERWORLD - HUD v0 (T-UI-01).
#
# CanvasLayer with a Control tree built in code, so it works headless (tests can assert on
# node state) and in-engine (Phase 8 capture shows real text). It only *reads* game state:
#   * health bar      -> Player/DamageReceiver.health_changed
#   * ammo counter    -> Weapon.ammo_changed / reload_started / reload_finished
#   * crosshair       -> Weapon bloom (spread) as a widening reticle
#   * objective text  -> MissionManager.objective_text_changed
#   * subtitles       -> MissionManager.subtitle
#   * GPS marker      -> projected world position of the current objective marker
#   * MISSION PASSED  -> MissionManager.mission_completed
# Fonts: Godot's built-in default font (no font asset needed).
# T-UI-02: "No HUD" hides `root_control` (cinema mode keeps using the layer's own visibility, so the
# two never fight); subtitle size / background / on-off follow UWSettings.
# T-UI-03: the tree lives on HudLayout's 1920x1080 reference canvas, scaled onto the window, so the
# HUD keeps its share of the screen at any resolution. Health sits under the world HUD's minimap,
# ammo above its area name; in the open world the subtitles go to the world HUD's bottom stack.
class_name HUD
extends CanvasLayer

const C_TEXT := Color(0.94, 0.93, 0.90)
const C_ACCENT := Color(0.92, 0.72, 0.30)
const C_DIM := Color(0.72, 0.71, 0.68)
const C_BAD := Color(0.80, 0.24, 0.20)

@export var player_path: NodePath
@export var mission_path: NodePath
## Camera used to project the GPS marker. Empty = the player's chase camera
## (CameraRig/Pitch/SpringArm3D/Camera3D - see CameraRig).
@export var camera_path: NodePath

var root_control: Control
var hit_feedback: HitFeedback     ## T-GP-06: where a hit came from, and the low-health border
var health_bar: ProgressBar
var health_label: Label
var ammo_label: Label
var weapon_label: Label
var objective_label: Label
var subtitle_label: Label
var crosshair: Control
var marker: Label
var center_label: Label
var fail_label: Label
var frame_label: Label
const ControlHints := preload("res://Scripts/ui/control_hints.gd")
var control_hints: ControlHints
var _last_us := 0
var _elapsed_us := 0
var _peak_us := 0
var _sample_count := 0
## 0..1 spread factor used to size the crosshair (set from the weapon's bloom).
var crosshair_spread := 0.0
## Cash shown on the PASSED card (from MissionData.reward_cash, M01 = 2500).
var passed_cash := 0
## Text of the objective currently shown, kept separately from the label so tests and the capture
## tool can read the state without parsing the UI.
var objective_name := ""


## Negative control (UW_HUD_SABOTAGE=1): the HUD stops following the game state - the ammo
## counter is frozen and the objective label keeps the first text it ever got. Real production
## code is corrupted, no self-referential check.
static var _sabotage_hud: int = -1


static func sabotage_hud() -> bool:
	if _sabotage_hud < 0:
		_sabotage_hud = 1 if OS.is_debug_build() and OS.get_environment("UW_HUD_SABOTAGE").strip_edges() == "1" else 0
	return _sabotage_hud == 1

var player: PlayerController
var weapon: Weapon
var health: DamageReceiver
var mission: MissionManager
var camera: Camera3D
var _marker_target: Node3D
var _guided := false
var _center_timer := 0.0
var _fail_timer := 0.0

func _ready() -> void:
	layer = 10
	_build()
	add_to_group(UWSettings.GROUP)
	add_to_group(UWSettings.LOCALE_GROUP)
	_on_settings_applied()
	# The HUD is the FIRST node of the level scene, so at this point the MissionManager has not
	# run _ready() yet (it joins its group there). Binding deferred - not per frame - keeps the
	# HUD a pure listener: no polling, no timers.
	_bind.call_deferred()

# --- construction -------------------------------------------------------------

func _build() -> void:
	# A stale widget tree saved into a scene file (B-UI-03) would sit under the live one.
	var stale := get_node_or_null("Root")
	if stale != null:
		remove_child(stale)
		stale.queue_free()
	root_control = Control.new()
	root_control.name = "Root"
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_control)
	# T-UI-03: the tree below is laid out on the 1920x1080 reference canvas, scaled onto the window.
	HudLayout.fit(root_control)
	if not get_viewport().size_changed.is_connected(_on_view_resized):
		get_viewport().size_changed.connect(_on_view_resized)

	hit_feedback = HitFeedback.new()
	hit_feedback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.add_child(hit_feedback)

	# Health (bottom-left, docked under the world HUD's minimap - HudLayout)
	var hp_box := VBoxContainer.new()
	hp_box.name = "HealthBox"
	hp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_box.alignment = BoxContainer.ALIGNMENT_END
	hp_box.add_theme_constant_override("separation", 2)
	HudLayout.dock_bottom(hp_box, false, HudLayout.MAP, HudLayout.HEALTH_H, HudLayout.MARGIN)
	root_control.add_child(hp_box)
	health_label = _label("HealthLabel", "100", 16, C_DIM)
	hp_box.add_child(health_label)
	health_bar = ProgressBar.new()
	health_bar.name = "HealthBar"
	health_bar.custom_minimum_size = Vector2(0, 14)
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	health_bar.show_percentage = false
	hp_box.add_child(health_bar)

	# Ammo (bottom-right, above the world HUD's area name - HudLayout)
	ammo_label = _label("AmmoLabel", "12 / 60", 30, C_TEXT)
	ammo_label.name = "AmmoLabel"
	HudLayout.dock_bottom(ammo_label, true, HudLayout.RIGHT_W, HudLayout.AMMO_H, HudLayout.AMMO_BOTTOM)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	root_control.add_child(ammo_label)
	# T-WPN-06: the held weapon's name above the rounds
	weapon_label = _label("WeaponLabel", "", 20, C_TEXT)
	HudLayout.dock_bottom(weapon_label, true, HudLayout.RIGHT_W, HudLayout.WEAPON_H,
		HudLayout.AMMO_BOTTOM + HudLayout.AMMO_H + 2.0)
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	root_control.add_child(weapon_label)

	# Objective (top-left)
	objective_label = _label("ObjectiveLabel", "", 24, C_TEXT)
	objective_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	objective_label.position = Vector2(44, 40)
	objective_label.custom_minimum_size = Vector2(760, 40)
	root_control.add_child(objective_label)
	frame_label = _label("FrameTimes", "", 18, C_TEXT)
	frame_label.position = Vector2(44, 8)
	root_control.add_child(frame_label)
	control_hints = ControlHints.new()
	root_control.add_child(control_hints)

	# Subtitles (bottom-centre stack; the band hugs the line - HudLayout / UWSettings.fit_subtitle)
	subtitle_label = _label("SubtitleLabel", "", 22, C_TEXT)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	HudLayout.bottom_centre(root_control).add_child(subtitle_label)
	UWSettings.set_subtitle(subtitle_label, "")

	# Crosshair (centre)
	crosshair = Control.new()
	crosshair.name = "Crosshair"
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.custom_minimum_size = Vector2.ZERO
	root_control.add_child(crosshair)
	for spec in [["Dot", Vector2(2, 2), Vector2(-1, -1)], ["L", Vector2(8, 1), Vector2(-22, 0)],
			["R", Vector2(8, 1), Vector2(14, 0)], ["T", Vector2(1, 8), Vector2(0, -22)],
			["B", Vector2(1, 8), Vector2(0, 14)]]:
		var r := ColorRect.new()
		r.name = spec[0]
		r.color = Color(1, 1, 1, 0.85)
		r.size = spec[1]
		r.position = spec[2]
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crosshair.add_child(r)

	# GPS marker (world-projected)
	marker = _label("Marker", "◆", 26, C_ACCENT)
	marker.name = "Marker"
	marker.custom_minimum_size = Vector2(40, 34)
	marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root_control.add_child(marker)

	# Centre cards (MISSION PASSED / failed)
	center_label = _label("CenterLabel", "", 54, C_ACCENT)
	center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center_label.position = Vector2(-600, -80)
	center_label.custom_minimum_size = Vector2(1200, 80)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root_control.add_child(center_label)
	fail_label = _label("FailLabel", "", 34, C_BAD)
	fail_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	fail_label.position = Vector2(-600, 20)
	fail_label.custom_minimum_size = Vector2(1200, 60)
	fail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root_control.add_child(fail_label)


func _label(name: String, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.name = name
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

# --- binding ------------------------------------------------------------------

func _bind() -> void:
	if not is_inside_tree():
		return
	player = _resolve(player_path, &"player") as PlayerController
	if player != null:
		control_hints.bind_player(player)
		health = player.get_node_or_null("Health") as DamageReceiver
		camera = _resolve(camera_path, &"__none__") as Camera3D
		if camera == null:
			camera = player.get_node_or_null("CameraRig/Pitch/SpringArm3D/Camera3D") as Camera3D
		if camera == null and player.camera_rig != null:
			camera = player.camera_rig.get_node_or_null("Pitch/SpringArm3D/Camera3D") as Camera3D
		var wc := player.get_node_or_null("WeaponController")
		if wc != null:
			weapon = wc.get("weapon") as Weapon
			if wc.has_signal("weapon_switched"):
				wc.connect("weapon_switched", func(_d): _on_ammo_changed(weapon.ammo, weapon.reserve))
	if health != null:
		health.health_changed.connect(_on_health_changed)
		if player != null:
			hit_feedback.bind(player, health)
		_on_health_changed(health.health, health.max_health)
	if weapon != null:
		weapon.ammo_changed.connect(_on_ammo_changed)
		weapon.reload_started.connect(_on_reload_started)
		weapon.reload_finished.connect(_on_reload_finished)
		_on_ammo_changed(weapon.ammo, weapon.reserve)
	mission = _resolve(mission_path, &"mission_manager") as MissionManager
	if mission != null:
		control_hints.bind_mission(mission)
		mission.objective_text_changed.connect(_on_objective_text)
		mission.subtitle.connect(_on_subtitle)
		mission.mission_completed.connect(_on_mission_completed)
		mission.mission_failed.connect(_on_mission_failed)
		mission.objective_started.connect(_on_objective_started)
		_on_objective_text(mission.objective_line())


func _resolve(path: NodePath, group: StringName) -> Node:
	if not path.is_empty():
		var n := get_node_or_null(path)
		if n != null:
			return n
	var nodes := get_tree().get_nodes_in_group(group)
	return nodes[0] if not nodes.is_empty() else null

# --- state updates ------------------------------------------------------------

func _on_health_changed(hp: float, max_hp: float) -> void:
	health_bar.max_value = max_hp
	health_bar.value = hp
	health_label.text = "%d" % int(round(hp))
	var f := hp / maxf(max_hp, 1.0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_BAD.lerp(C_TEXT, clampf(f, 0.0, 1.0)) if f < 0.35 else C_TEXT
	health_bar.add_theme_stylebox_override("fill", fill)


func _on_ammo_changed(mag: int, reserve: int) -> void:
	if sabotage_hud():
		return	# corrupted: the counter never moves again
	var d: WeaponData = weapon.data if weapon != null else null
	weapon_label.text = d.display_name.to_upper() if d != null else ""
	if d != null and d.is_melee():
		ammo_label.text = ""  # a knife or a bat has no rounds
	elif d != null and d.is_thrown():
		ammo_label.text = "x %d" % (mag + reserve)
	else:
		ammo_label.text = "%d / %d" % [mag, reserve]


func _on_reload_started(_d: float) -> void:
	ammo_label.text = "RELOADING"


func _on_reload_finished() -> void:
	if weapon != null:
		_on_ammo_changed(weapon.ammo, weapon.reserve)


func _on_objective_text(text: String) -> void:
	objective_name = text
	if sabotage_hud():
		return	# corrupted: the label keeps whatever it showed first
	objective_label.text = text
	if text == "":
		_marker_target = null


func _on_objective_started(_index: int, obj: ObjectiveData) -> void:
	fail_label.text = ""                   # the line of a failed try is over with the next one (T-MIS-10)
	var p := obj.marker_path if not obj.marker_path.is_empty() else obj.target_path
	_marker_target = null
	if not p.is_empty() and mission != null and mission.level != null:
		var n := mission.level.get_node_or_null(p)
		if n is Node3D:
			_marker_target = n as Node3D


func _on_subtitle(speaker: String, text: String) -> void:
	# T-UI-03: in the open world the world HUD owns the subtitle slot (its objective line stacks
	# above the band), so two subtitle bands can never be on screen at once.
	var wh := _world_hud()
	if wh != null:
		wh.show_subtitle(speaker, text)
		return
	if not UWSettings.subtitles_on():
		UWSettings.set_subtitle(subtitle_label, "")
		return
	UWSettings.set_subtitle(subtitle_label, ("%s: %s" % [speaker, text]) if speaker != "" else text)


func _world_hud() -> WorldHUD:
	return get_parent().get_node_or_null("WorldHUD") as WorldHUD if get_parent() != null else null


## T-UI-03: the window changed size - put the canvas back on it.
func _on_view_resized() -> void:
	HudLayout.fit(root_control)


## UWSettings listener (see WorldHUD._on_settings_applied).
func _on_settings_applied() -> void:
	root_control.visible = bool(UWSettings.values.get("hud", true))
	frame_label.visible = bool(UWSettings.values.get("frame_times", false)) and not HudLayout.sabotage("timing")
	_on_locale_changed()
	UWSettings.style_subtitle(subtitle_label)
	if not UWSettings.subtitles_on():
		UWSettings.set_subtitle(subtitle_label, "")

func _on_locale_changed() -> void:
	_reset_sample()
	frame_label.text = UWSettings.text("frame_unavailable") if frame_label.visible else ""

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		_reset_sample()

func _reset_sample() -> void:
	_last_us = 0
	_elapsed_us = 0
	_peak_us = 0
	_sample_count = 0

## Process-to-process wall time, independent of simulation speed. No renderer
## counters or scene traversal, and at most one text update per half second.
func _sample_frame(now: int) -> void:
	if _last_us > 0:
		var interval := now - _last_us
		_elapsed_us += interval
		_peak_us = maxi(_peak_us, interval)
		_sample_count += 1
		if _elapsed_us >= 500000:
			frame_label.text = UWSettings.text("frame_sample") % [_elapsed_us / (1000.0 * _sample_count), _peak_us / 1000.0]
			_reset_sample()
	_last_us = now


## HUD elements actually drawn (zero-HUD proof by count).
func drawn_elements() -> int:
	var n := 0
	for c in [health_bar, health_label, ammo_label, objective_label, subtitle_label, crosshair, marker, center_label, fail_label, frame_label, control_hints]:
		if c == null or not (c as CanvasItem).is_visible_in_tree():
			continue
		if c is Label and (c as Label).text.strip_edges() == "":
			continue
		n += 1
	return n


func _on_mission_completed(_mission: MissionData, cash: int) -> void:
	passed_cash = cash
	center_label.text = "MISSION PASSED"
	fail_label.text = "+$%d" % cash
	fail_label.add_theme_color_override("font_color", C_ACCENT)
	center_label.modulate.a = 1.0
	print("[HUD] MISSION PASSED +$%d" % cash)


func _on_mission_failed(reason: String) -> void:
	fail_label.text = "MISSION FAILED - %s" % reason
	fail_label.add_theme_color_override("font_color", C_BAD)
	_fail_timer = 0.0
	print("[HUD] MISSION FAILED: ", reason)

# --- per-frame ----------------------------------------------------------------

func _process(delta: float) -> void:
	if frame_label.is_visible_in_tree() and DisplayServer.get_name() != "headless":
		_sample_frame(Time.get_ticks_usec())
	elif _last_us != 0:
		_reset_sample()
	if weapon != null:
		crosshair_spread = clampf(weapon.bloom / maxf(weapon.data.bloom_max if weapon.data else 4.0, 0.001), 0.0, 1.0)
	_update_crosshair()
	_update_marker()
	if _center_timer > 0.0:
		_center_timer -= delta
		if _center_timer <= 0.0:
			center_label.text = ""


func _update_crosshair() -> void:
	if crosshair == null:
		return
	# Children are positioned relative to this Control, so it has to sit ON the screen centre
	# (T-UI-03: the centre of the reference canvas, which is scaled onto the window).
	crosshair.position = root_control.size * 0.5
	var gap := 6.0 + crosshair_spread * 18.0
	# Lines stay at least one screen pixel thick when the canvas is scaled below 1:1.
	var t := maxf(1.0, 1.0 / maxf(root_control.scale.x, 0.05))
	(crosshair.get_node("L") as ColorRect).size = Vector2(8, t)
	(crosshair.get_node("R") as ColorRect).size = Vector2(8, t)
	(crosshair.get_node("T") as ColorRect).size = Vector2(t, 8)
	(crosshair.get_node("B") as ColorRect).size = Vector2(t, 8)
	(crosshair.get_node("L") as ColorRect).position = Vector2(-gap - 8.0, 0)
	(crosshair.get_node("R") as ColorRect).position = Vector2(gap, 0)
	(crosshair.get_node("T") as ColorRect).position = Vector2(0, -gap - 8.0)
	(crosshair.get_node("B") as ColorRect).position = Vector2(0, gap)


func _update_marker() -> void:
	if marker == null:
		return
	if mission != null and mission.guide.step != MissionGuide.Step.NONE:
		_marker_target = mission.guide_target()      # T-MIS-09: the vehicle first, then the goal
		_guided = true
	elif _guided and mission != null:
		_guided = false
		_marker_target = mission.guide_target()
	if _marker_target == null or not is_instance_valid(_marker_target) or camera == null:
		marker.visible = false
		return
	var vp := get_viewport()
	if vp == null:
		return
	var world := _marker_target.global_position + Vector3(0, 2.0, 0)
	if camera.is_position_behind(world):
		marker.visible = false
		return
	var sp := camera.unproject_position(world)
	marker.visible = true
	# unproject_position() is in window pixels; the marker lives on the scaled reference canvas.
	marker.position = sp / maxf(root_control.scale.x, 0.05) - Vector2(20, 17)
