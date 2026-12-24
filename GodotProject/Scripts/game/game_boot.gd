# UNDERWORLD - game entry point (Bot 1 review of PR #17).
#
# The project's main scene used to be the pipeline smoke scene (PT crate), and nothing ever
# called MissionManager.start() outside the tests - so the exported Linux build booted into a
# test crate and M01 could not be played. GameBoot owns the title screen and the
# standalone mission. Campaign handoffs bypass the title screen.
class_name GameBoot
extends Node

# Audio autoload compiles this script before the first asset import. Resolve the default on instantiation.
@export var level_scene: PackedScene
## Frames to wait before starting, so physics bodies, the HUD binding and the AI are ready.
@export var start_delay_frames := 3
## T-SAVE-01: checkpoint slot. MissionManager writes it at every checkpoint; on the next boot the
## game continues from it. "" = no saving. Start with `-- --new-game` to discard it.
@export var save_slot := "autosave"

## T-OW-02: set by StoryMissions when the open world hands over to this level ("" = normal boot).
## On MISSION PASSED the world save gets `return_flag` in its story list and the game goes back.
static var return_scene := ""
static var return_flag := ""
const CAMPAIGN_SLOT := CampaignSlots.M01

var level: Node
var mission: MissionManager
## True when this boot continued from a checkpoint on disk instead of starting M01 fresh.
var resumed := false
var _stands := false
var _opened := true          # the title screen is what there is to see

## T-UI-06: the level can be looked at (a title screen always can).
func stands() -> bool:
	return _stands or (_opened and has_node("MainMenu"))

static func sabotage() -> bool:
	# Negative control for Tests/test_boot.gd, never active in a release export.
	return OS.is_debug_build() and OS.get_environment("UW_BOOT_SABOTAGE").strip_edges() == "1"

func _ready() -> void:
	if PerfBench.requested():
		# T-PERF-01: `-- --uw-bench` runs the frame-rate benchmark instead of M01 (and quits)
		print("UNDERWORLD: GameBoot -> benchmark (--uw-bench)")
		add_child(PerfBench.new())
		return
	if return_scene.is_empty() and not OS.get_cmdline_user_args().has("--new-game"):
		var menu := (load("res://Scenes/UI/MainMenu.tscn") as PackedScene).instantiate() as MainMenu
		add_child(menu)
		print("UNDERWORLD: GameBoot -> Main Menu")
		await menu.standalone_selected
		_opened = false
		if LoadingScreen.cover(get_tree(), "LA"):
			await LoadingScreen.current.dark
		menu.queue_free()
		await get_tree().process_frame
	print("UNDERWORLD: GameBoot -> M01 Dead Drop")
	if level_scene == null:
		level_scene = load("res://Scenes/Levels/LA_CallowayAve.tscn") as PackedScene
	if level_scene == null:
		push_error("GameBoot: no level_scene")
		return
	level = level_scene.instantiate()
	add_child(level)
	var pause := PauseMenu.new()
	pause.name = "PauseMenu"
	add_child(pause)
	pause.main_box.get_node("Save").visible = false # This level autosaves at checkpoints only.
	mission = level.get_node_or_null("MissionManager") as MissionManager
	if mission == null:
		push_error("GameBoot: level has no MissionManager")
		return
	# A world handoff belongs to exactly one boot. Keep the destination with this
	# instance even if the player leaves the level before passing the mission.
	var campaign := return_scene != ""
	if campaign:
		var profile := CampaignSlots.active
		mission.save_result = _save_reward.bind(return_flag, profile)
		mission.completion_save_failed.connect(pause.show_save_retry.bind(mission.retry_completion))
		mission.mission_completed.connect(_back_to_world.bind(return_scene), CONNECT_ONE_SHOT)
		return_scene = ""
		return_flag = ""
		var mix_slots := OS.is_debug_build() and OS.get_environment("UW_CAMPAIGN_SABOTAGE") == "mixed"
		if save_slot != "" and not mix_slots:
			save_slot = CampaignSlots.key(profile, CAMPAIGN_SLOT)
	mission.save_slot = save_slot
	mission.ask_after_fail = true
	mission.mission_failed.connect(_ask.bind(campaign))
	# T-LVL-04: the city around the block. Tests without a picture do not wait for it.
	var around := LevelSurroundings.around(level)
	if DisplayServer.get_name() != "headless":
		await around.behind_curtain()
	for i in start_delay_frames:
		await get_tree().physics_frame
	_stands = true
	while LoadingScreen.covers():
		await get_tree().process_frame              # the first shot belongs to the player, not to the curtain
	if sabotage():
		return
	if not campaign and save_slot != "" and SaveGame.consume_new_game():
		SaveGame.delete(save_slot)
	var data := SaveGame.read(save_slot) if save_slot != "" else {}
	if not data.is_empty() and mission.resume_from_save(data):
		resumed = true
		print("UNDERWORLD: continue M01 from checkpoint %d (%s)" % [mission.checkpoint_index, SaveGame.path(save_slot)])
		return
	if not mission.start():
		push_error("GameBoot: MissionManager.start() failed")
		return
	MissionOpening.dead_drop(mission)


## T-MIS-10: the same failure screen as in the open world.
func _ask(reason: String, campaign: bool) -> void:
	InputGate.seal(get_tree())
	InputGate.stop_car(mission.player as PlayerController)
	FailScreen.raise(level, reason, mission.restart_from_checkpoint, _give_up.bind(campaign, CampaignSlots.active))

## "Quit mission": back on the street of the story, a few steps beside the marker, Dead Drop still to be done. The
## single mission goes back to the title and keeps its checkpoint there.
func _give_up(campaign: bool, profile: int) -> void:
	if not campaign:
		LoadingScreen.travel(get_tree(), CampaignSlots.M01_SCENE, "")
		return
	var slot := CampaignSlots.key(profile, WorldRoot.SAVE_SLOT)
	var d := SaveGame.read(slot)
	if CampaignSlots.valid_world(d, CampaignSlots.LA):
		for m: Dictionary in StoryMissions.load_chain("LA"):
			if m.id == mission.mission.id:
				d.player = SaveGame.vec3_to_json(WorldLayout.v3(m.start) + StoryMissions.LEAVE_AT)
		if SaveGame.write(slot, d) == OK:
			SaveGame.delete(save_slot)
	LoadingScreen.travel(get_tree(), CampaignSlots.LA_SCENE)

func _save_reward(md: MissionData, flag: String, profile: int) -> bool:
	if CampaignSlots.active != profile or md.id != flag:
		return false
	var slot := CampaignSlots.key(profile, WorldRoot.SAVE_SLOT)
	# The world always saves before entering M01. A missing file may mean the drive
	# is unavailable; never replace the campaign with an empty city on retry.
	var d := SaveGame.read(slot)
	if not CampaignSlots.valid_world(d, CampaignSlots.LA):
		return false
	var story: Array = d.get("story", [])
	if story.has(flag) and not (OS.is_debug_build() and OS.get_environment("UW_CAMPAIGN_SABOTAGE") == "repay"):
		return true # Interrupted after committing the world, before deleting the checkpoint.
	if not story.has("M02_TheRoute") or d.get("cash", 0) > 2147483647 - md.reward_cash:
		return false
	story.append(flag)
	d["cash"] = int(d.get("cash", 0)) + md.reward_cash
	var result := SaveGame.write(slot, d)
	if result != OK and OS.is_debug_build() and OS.get_environment("UW_CAMPAIGN_SABOTAGE") == "early":
		return true
	return result == OK

func _back_to_world(_m: MissionData, _cash: int, back: String) -> void:
	await get_tree().create_timer(6.0, false).timeout
	LoadingScreen.travel(get_tree(), back)
