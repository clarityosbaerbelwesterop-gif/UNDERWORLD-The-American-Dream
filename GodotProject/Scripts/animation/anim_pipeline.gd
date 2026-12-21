# UNDERWORLD - Animation pipeline coordination (T-ANIM-01 Teil 2).
#
# Central coordination point for the animation pipeline. Validates that the
# shared animation library (A_Humanoid_Locomotion.glb) carries every clip the
# pipeline expects, and that CharacterVisual can resolve each slot.
#
# Called by the merge gate (run_all.sh) and by per-lane tests to verify
# clip completeness before a merge to main.
#
# Sources: CC0/CC-BY/CMU or keyframed - see Docs/ArtDirection/ANIMATION_SOURCES.md

class_name AnimPipeline
extends Node

## Path to the shared humanoid animation library.
const SHARED_LIBRARY := "res://Assets/Characters/Shared/A_Humanoid_Locomotion.glb"

## Every clip the shared library must contain (T-ANIM-01 Teil 2).
const REQUIRED_CLIPS := [
	"A_Humanoid_Idle",
	"A_Humanoid_Walk",
	"A_Humanoid_Run",
	"A_Humanoid_Sprint",
	"A_Humanoid_Crouch_Idle",
	"A_Humanoid_Crouch_Walk",
	"A_Humanoid_Jump_Start",
	"A_Humanoid_Jump_Air",
	"A_Humanoid_Land",
	"A_Humanoid_Aim_Pistol_Idle",
	"A_Humanoid_Aim_Pistol_Walk_F",
	"A_Humanoid_Aim_Pistol_Walk_B",
	"A_Humanoid_Aim_Pistol_Walk_L",
	"A_Humanoid_Aim_Pistol_Walk_R",
	"A_Humanoid_Shoot_Pistol",
	"A_Humanoid_Reload_Pistol",
	"A_Humanoid_Carry_Idle",
	"A_Humanoid_Carry_Walk",
	"A_Humanoid_Death",
	"A_Humanoid_Sit_Driver",
	"A_Humanoid_Sit_Passenger",
	"A_Humanoid_Car_Enter_L",
	"A_Humanoid_Car_Enter_R",
	"A_Humanoid_Car_Exit_L",
	"A_Humanoid_Car_Exit_R",
]

## Slots CharacterVisual must resolve (CLIP_NAMES keys).
const REQUIRED_SLOTS := [
	"idle", "walk", "run", "sprint",
	"crouch_idle", "crouch_walk",
	"jump_start", "jump_loop", "land",
	"aim_idle", "aim_walk_fwd", "aim_walk_back", "aim_walk_left", "aim_walk_right",
	"shoot", "reload",
	"carry_idle", "carry_walk",
	"death",
	"car_enter", "car_exit",
	"sit_driver", "sit_passenger",
	"car_enter_left", "car_exit_left", "car_enter_right", "car_exit_right",
]

## Result of a pipeline validation run.
var last_report: Dictionary = {}

## Validates the shared library exists and contains every REQUIRED_CLIPS clip.
## Returns [ok, report_dict]. Appends human-readable lines to `report`.
func validate_library() -> Array:
	var report := []
	var ok := true

	var ps := load(SHARED_LIBRARY) as PackedScene
	if ps == null:
		report.append("FAIL: shared library not loadable: %s" % SHARED_LIBRARY)
		last_report = {"ok": false, "clips": {}, "missing": REQUIRED_CLIPS.duplicate(), "report": report}
		return [false, last_report]

	var inst := ps.instantiate()
	var found_ap := inst.find_children("*", "AnimationPlayer", true, false)
	if found_ap.is_empty():
		report.append("FAIL: no AnimationPlayer in %s" % SHARED_LIBRARY)
		inst.free()
		last_report = {"ok": false, "clips": {}, "missing": REQUIRED_CLIPS.duplicate(), "report": report}
		return [false, last_report]

	var ap := found_ap[0] as AnimationPlayer
	var available := ap.get_animation_list()
	if OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE") == "library":
		available.erase("A_Humanoid_Car_Exit_R")
	var missing: PackedStringArray = []
	var clips: Dictionary = {}

	for clip in REQUIRED_CLIPS:
		var has := available.has(clip)
		clips[clip] = has
		if not has:
			missing.append(clip)
			ok = false
			report.append("FAIL: missing clip %s" % clip)
		else:
			var anim := ap.get_animation(clip)
			report.append("OK: %s (%.3f s, %d tracks)" % [clip, anim.length, anim.get_track_count()])

	if missing.is_empty():
		report.append("PASS: all %d required clips present in shared library" % REQUIRED_CLIPS.size())

	inst.free()
	last_report = {"ok": ok, "clips": clips, "missing": missing, "report": report}
	return [ok, last_report]

## Validates that a CharacterVisual instance resolves every REQUIRED_SLOTS
## slot to an animation that exists in its AnimationPlayer.
func validate_character_visual(vis: CharacterVisual) -> Array:
	var report := []
	var ok := true

	if vis.animation_player == null:
		report.append("FAIL: CharacterVisual has no AnimationPlayer")
		last_report = {"ok": false, "slots": {}, "missing": [], "report": report}
		return [false, last_report]

	var missing: PackedStringArray = []
	var slots: Dictionary = {}

	for slot in REQUIRED_SLOTS:
		var name := vis.resolve_clip(slot, vis.animation_player)
		var has := vis.animation_player.has_animation(name)
		slots[slot] = {"name": name, "has": has}
		if not has:
			missing.append(slot)
			ok = false
			report.append("FAIL: slot %s -> %s not in AnimationPlayer" % [slot, name])
		else:
			report.append("OK: slot %s -> %s" % [slot, name])

	if missing.is_empty():
		report.append("PASS: all %d slots resolvable" % REQUIRED_SLOTS.size())

	last_report = {"ok": ok, "slots": slots, "missing": missing, "report": report}
	return [ok, last_report]

## Full pipeline validation: library + a CharacterVisual (if provided).
func run(vis: CharacterVisual = null) -> Array:
	var report := []
	var all_ok := true

	var lib_result := validate_library()
	var visual_report := {}
	report.append("== Animation library: %s" % SHARED_LIBRARY)
	for line in lib_result[1]["report"] as Array:
		report.append("  " + line)
	if not lib_result[0]:
		all_ok = false

	if vis != null:
		report.append("== CharacterVisual: %s" % vis.get_path())
		var vis_result := validate_character_visual(vis)
		visual_report = vis_result[1]
		for line in vis_result[1]["report"] as Array:
			report.append("  " + line)
		if not vis_result[0]:
			all_ok = false

	last_report = {
		"ok": all_ok,
		"library": lib_result[1],
		"visual": visual_report,
		"report": report,
	}
	return [all_ok, last_report]

## Prints the last validation report to the console.
func print_report() -> void:
	for line in last_report["report"] as Array:
		print("[ANIM_PIPELINE] " + line)
