# UNDERWORLD - ambient dialogue and reactions ("barks", T-OW-01). People in the world react with
# a voice: scared lines when they flee, relief when it is over, small talk when the player walks
# by, officers shouting, and Jason's own dry remarks on wanted levels and jobs. Lines live in
# Data/World/barks.json (original writing, owner/writer review). The speaker's mouth moves, and what is
# said within `subtitle_range` is a subtitle and a voice (VoiceOver.remark, T-AUD-04). No letters float in the air (T-MIS-08), and
# while a scene is filmed the street keeps quiet.
class_name BarkSystem
extends Node

signal line(speaker: String, text: String)

@export var subtitle_range := 14.0
@export var chatter_interval := Vector2(5.0, 9.0)
const DATA := "res://Data/World/barks.json"

var lines: Dictionary = {}
var spoken := 0
var rng := RandomNumberGenerator.new()
var _world: WorldRoot
var _chatter := 6.0
var _talking := 0

func _ready() -> void:
	rng.seed = 31337
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if parsed is Dictionary:
		lines = parsed
	_world = WorldRoot.of(self)
	if _world == null:
		return
	await get_tree().process_frame
	var peds := _world.get_node_or_null("Pedestrians") as PedestrianSystem
	if peds != null:
		peds.npc_spawned.connect(_hook_npc)
	var wanted := _world.get_node_or_null("Wanted") as WantedSystem
	if wanted != null:
		wanted.level_changed.connect(func(s: int, why: String):
			if s > 0 and why != "evaded":
				say_line("Jason", "wanted"))
		wanted.evaded.connect(func(): say_line("Jason", "evaded"))
	var jobs := _world.get_node_or_null("SideJobs") as SideJobManager
	if jobs != null:
		jobs.job_completed.connect(func(_j, _r): say_line("Jason", "job_done"))
		jobs.job_failed.connect(func(_j, _r): say_line("Jason", "job_failed"))

## From 17:00 to 05:00 a greeting may name the evening; by day nobody says "Evening." (live play F-4-1:
## "Evening." and "Nice night for it." at 13:52). UW_BARK_SABOTAGE=evening: they say it at any hour.
const EVENING_FROM := 17.0
const EVENING_TO := 5.0

func is_evening() -> bool:
	if OS.is_debug_build() and OS.get_environment("UW_BARK_SABOTAGE") == "evening":
		return true
	var tod := _world.get_node_or_null("TimeOfDay") as TimeOfDay if _world != null else null
	return tod != null and (tod.hour >= EVENING_FROM or tod.hour < EVENING_TO)

func pick(context: String) -> String:
	var arr: Array = lines.get(context, [])
	if context == "greet" and is_evening():
		arr = arr + (lines.get("greet_evening", []) as Array)
	return String(arr[rng.randi() % arr.size()]) if not arr.is_empty() else ""

func _hook_npc(npc: NPCController) -> void:
	npc.state_changed.connect(func(from: String, to: String, _ev: String):
		if to == "flee" and rng.randf() < 0.45:
			say(npc, "scared")
		elif from == "flee" and to == "idle" and rng.randf() < 0.35:
			say(npc, "calm_down"))

## `speaker` says something (2.8 s, or as long as the voice). Returns the text ("" if none / too many talking / a scene is running).
func say(speaker: Node3D, context: String) -> String:
	if speaker == null or not is_instance_valid(speaker) or _talking >= 3 or WorldMarker.quiet or TalkStage.filming() or _over():
		return ""
	var text := pick(context)
	if text == "":
		return ""
	_talking += 1
	spoken += 1
	var near := _world != null and speaker.global_position.distance_to(_world.focus_position()) < subtitle_range
	var face := FaceTalk.of(speaker) if near else null
	var clip := VoiceOver.instance.remark(speaker, VoiceOver.voice_of(speaker), text) if near and VoiceOver.instance != null else 0.0
	if face != null:
		face.speak(text, 2.4, clip)
	# bind the instance id, never the node: the speaker may be freed first
	get_tree().create_timer(maxf(2.8, clip + 0.4)).timeout.connect(_said.bind(face.get_instance_id() if face != null else 0))
	if near:
		line.emit("", text)
	return text

## WASTED or BUSTED: a dead man has no remark on the failed job, and nobody else talks under the title (T-AUD-04).
func _over() -> bool:
	if _world == null or _world.player == null or VoiceOver.sabotage("stay"):
		return false
	var respawn := _world.get_node_or_null("Respawn") as RespawnSystem
	return _world.player.is_dead() or (respawn != null and respawn.busy)

func _said(face: int) -> void:
	_talking = maxi(0, _talking - 1)
	var o := instance_from_id(face) as FaceTalk if face != 0 else null
	if o != null and is_instance_valid(o):
		o.leave()

## Jason / named speaker: subtitle, and his voice where he is.
func say_line(speaker: String, context: String) -> String:
	if _over() or TalkStage.filming():
		return ""
	var text := pick(speaker + ":" + context)
	if text != "":
		spoken += 1
		if VoiceOver.instance != null and _world != null and _world.player != null:
			var p := _world.player
			VoiceOver.instance.remark(p.vehicle if p.vehicle != null else p, speaker, text)
		line.emit(speaker, text)
	return text

func _process(delta: float) -> void:
	if _world == null or _world.player == null:
		return
	_chatter -= delta
	if _chatter > 0.0:
		return
	_chatter = rng.randf_range(chatter_interval.x, chatter_interval.y)
	var focus := _world.focus_position()
	var best: NPCController = null
	var bd := 10.0
	for n in get_tree().get_nodes_in_group(&"pedestrians"):
		var npc := n as NPCController
		if npc == null or npc.is_dead() or npc.get_state() != "idle":
			continue
		var d := npc.global_position.distance_to(focus)
		if d < bd:
			bd = d
			best = npc
	if best != null:
		say(best, "greet" if bd < 3.5 else "chatter")
