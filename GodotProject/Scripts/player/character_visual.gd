# UNDERWORLD - character visual + animation driver (T-GP-01).
#
# The PlayerController rotates this node (facing) and calls update_from_player()
# every physics frame. Player.tscn sets `model_scene` to SK_Jason v2 (T-GP-01c-Jason):
# the PT_ capsule is hidden, the model is instanced under this node, and an
# AnimationTree is built from the model's AnimationPlayer using CLIP_NAMES (contract:
# Docs/Handoffs/REQ_SK_Jason_Controller.md). Empty model_scene = PT capsule stand-in.
class_name CharacterVisual
extends Node3D

## Logical slot -> clip name inside the model's AnimationPlayer (default library "").
const CLIP_NAMES := {
	"idle": "A_Jason_Idle",
	"walk": "A_Jason_Walk",
	"run": "A_Jason_Run",
	"sprint": "A_Jason_Sprint",
	"crouch_idle": "A_Jason_Crouch_Idle",
	"crouch_walk": "A_Jason_Crouch_Walk",
	"jump_start": "A_Jason_Jump_Start",
	# Loop mode comes from the manifest, never from the name (no "_Loop" suffix, REQ-GP01-JASON).
	"jump_loop": "A_Jason_Jump_Air",
	"land": "A_Jason_Land",
	"aim_idle": "A_Jason_Aim_Pistol_Idle",
	"aim_walk_fwd": "A_Jason_Aim_Pistol_Walk_F",
	"aim_walk_back": "A_Jason_Aim_Pistol_Walk_B",
	"aim_walk_left": "A_Jason_Aim_Pistol_Walk_L",
	"aim_walk_right": "A_Jason_Aim_Pistol_Walk_R",
	# T-GP-04 one-shot / upper-body clips.
	"shoot": "A_Jason_Shoot_Pistol",
	"reload": "A_Jason_Reload_Pistol",
	"carry_idle": "A_Jason_Carry_Idle",
	"carry_walk": "A_Jason_Carry_Walk",
	"death": "A_Jason_Death",
	"car_enter": "A_Jason_Car_Enter_L",
	"car_exit": "A_Jason_Car_Exit_L",
	# B-011: seated loops. Their root is the seat socket (H-point), see set_seated().
	"sit_driver": "A_Jason_Sit_Driver",
	"sit_passenger": "A_Jason_Sit_Passenger",
	# Car enter/exit clips for both sides (root motion adapted to vehicle sockets).
	"car_enter_left": "A_Jason_Car_Enter_L",
	"car_exit_left": "A_Jason_Car_Exit_L",
	"car_enter_right": "A_Jason_Car_Enter_R",
	"car_exit_right": "A_Jason_Car_Exit_R",
}
## Speeds (m/s) at which the in-place clips were authored; must match the controller
## and the SK_Jason manifest "speed_mps" (checked in test_player_controller.gd).
const CLIP_SPEEDS := {"idle": 0.0, "walk": 1.4, "run": 3.5, "sprint": 6.0, "crouch_idle": 0.0, "crouch_walk": 1.2}
## T-GP-01b vault one-shot. Deliberately NOT in CLIP_NAMES: until the model ships it in
## SK_Jason.glb (REQ-GP01-JASON; the L12 export has it, the lane glb not yet) the slot would
## land in missing_clips and fail the model contract test; play_one_shot() no-ops cleanly
## for a clip the model does not have yet.
const VAULT_CLIP := "A_Jason_Vault"
## Right-door variants of the car enter/exit clips (the L12 export ships A_Jason_Car_Enter_R /
## A_Jason_Car_Exit_R next to the _L clips). Like VAULT_CLIP they are resolved on demand, NOT
## via CLIP_NAMES, so a model without them (old glb, humanoid library) keeps passing the
## contract and Vehicle falls back to the _L clip. See car_clip_name().
const CAR_ENTER_R_CLIP := "A_Jason_Car_Enter_R"
const CAR_EXIT_R_CLIP := "A_Jason_Car_Exit_R"

## Emitted before the current model is freed (attachments must leave it) and after a new one is in.
signal model_changing(old_model: Node3D)
signal model_changed(new_model: Node3D)

## Character model (e.g. res://Assets/Characters/SK_Jason/SK_Jason.glb). Empty = PT capsule.
@export var model_scene: PackedScene
## Clip prefix of this model. SK_Jason exports "A_Jason_*"; NPCs share the humanoid library
## "A_Humanoid_*" (A_Humanoid_Locomotion.glb). CLIP_NAMES below holds the *logical* names for
## Jason; when the prefix differs each slot is resolved by its suffix (idle -> *_Idle).
@export var clip_prefix := "A_Jason_"
## Optional: an AnimationTree authored by hand in the editor. If empty and a model
## with an AnimationPlayer is present, build_default_tree() creates one.
@export var animation_tree_path: NodePath
## Smoothing rate for blend parameters (1/s).
@export var blend_rate := 10.0

## Per-instance copy of CLIP_NAMES used to build the tree (tests / variants may override a slot).
var clip_names: Dictionary = CLIP_NAMES.duplicate()
var model: Node3D
var animation_player: AnimationPlayer
var animation_tree: AnimationTree
## Slots that were missing in the model (filled with idle); reported once.
var missing_clips: PackedStringArray = []
## True if animation_tree was built by build_default_tree() (rebuilt on model swap).
var _auto_tree := false

## Upper-body aim layer (T-GP-04). Created as a child of the Skeleton3D because
## SkeletonModifier3D only accepts its parent; it adds the spine twist on top of the tree.
var aim_modifier: AimSpineModifier
## Foot-IK for uneven terrain (T-ANIM-01 Teil 2). Child of Skeleton3D.
var foot_ik: FootIK
## Hand-IK for pistol support hand and steering wheel (T-ANIM-01 Teil 2). Child of Skeleton3D.
var hand_ik: HandIK
## Clip length of the one-shot currently playing (s), -1 while idle. Used by the vehicle so the
## enter/exit timer comes from the CLIP, not from a constant (T-GP-04).
var one_shot_left := -1.0
var one_shot_name := ""
## Last one-shot that was fired, with the frame it started (tests + debugging).
var shots_played := 0
var reloads_played := 0
## Carried package (M01): the two clips replace the locomotion slots while it is true.
var carrying := false
## Aim in the character's own space (radians, + up / + left). Fed by the player camera.
var aim_pitch := 0.0
var aim_yaw := 0.0
var _carry := 0.0
var _shot := 0.0
var _reload_anim := false
var _death := 0.0
var _car_pose := 0.0

var _crouch := 0.0
var _aim := 0.0
var _air := 0.0
var _was_air := false
var _jump_requested := false
var _player: PlayerController

func _ready() -> void:
	if animation_tree_path != NodePath():
		animation_tree = get_node_or_null(animation_tree_path) as AnimationTree
	if model_scene != null:
		set_model(model_scene)

## Swap the stand-in for a real model at runtime (also used by tests).
func set_model(scene: PackedScene) -> void:
	if model != null:
		model_changing.emit(model)
		model.queue_free()
		model = null
	if _auto_tree and animation_tree != null:
		animation_tree.queue_free()
		animation_tree = null
		_auto_tree = false
	missing_clips.clear()
	model = scene.instantiate() as Node3D
	model.name = "Model"
	add_child(model)
	MaterialPass.apply(model)  # T-LOOK-02: skin SSS, cloth sheen, wet eyes, hair anisotropy
	for c in get_children():
		if String(c.name).begins_with("PT_"):
			(c as Node3D).visible = false
	# NPC scenes (build_npc_scenes.gd) keep the PT_ capsule + front marker as SIBLINGS of this
	# node (Pose/Visual/PT_Capsule). Hide those stand-in meshes too - otherwise every enemy in
	# M01 rendered as a red capsule over its real model (T-CHAR-01). Only meshes: the sibling
	# PT_SOCKET_RightHand_Weapon carries the live weapon and must stay visible.
	if get_parent() != null and not _sabotage_capsule():
		for c in get_parent().get_children():
			if c != self and c is MeshInstance3D and String(c.name).begins_with("PT_"):
				(c as MeshInstance3D).visible = false
	animation_player = _find_animation_player(model)
	# The aim layer lives on the skeleton, because SkeletonModifier3D only accepts its parent.
	aim_modifier = null
	foot_ik = null
	hand_ik = null
	var sk := find_skeleton()
	if sk != null and not sabotage_anim():
		aim_modifier = AimSpineModifier.new()
		aim_modifier.name = "AimSpine"
		sk.add_child(aim_modifier)
		# Foot-IK (T-ANIM-01 Teil 2): adjusts feet on uneven terrain.
		foot_ik = FootIK.new()
		foot_ik.name = "FootIK"
		foot_ik.set_seated(is_seated())
		sk.add_child(foot_ik)
		# Hand-IK (T-ANIM-01 Teil 2): pistol support hand + steering wheel.
		hand_ik = HandIK.new()
		hand_ik.name = "HandIK"
		sk.add_child(hand_ik)
		hand_ik.grip_fingers = _grip_fingers(sk)
	if animation_player != null and animation_tree == null:
		animation_tree = build_default_tree(animation_player)
		_auto_tree = true
	# The tree only references locomotion/one-shot clips. The remaining slots (death, car enter/
	# exit, reload) are resolved on demand by play_one_shot(), so probe them here: a model that
	# cannot serve them must report it up front, not at the first death.
	if animation_player != null:
		for slot in clip_names:
			_clip(slot, animation_player)
	model_changed.emit(model)

func find_skeleton() -> Skeleton3D:
	if model == null:
		return null
	var found := model.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


## Negative control (UW_ANIM_SABOTAGE=1): the upper-body layer is not created and one-shot
## clips are mapped to the wrong slot, i.e. the pre-T-GP-04 behaviour. Tests must FAIL.
static var _sabotage_anim: int = -1


static func sabotage_anim() -> bool:
	if _sabotage_anim < 0:
		_sabotage_anim = 1 if OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE").strip_edges() == "1" else 0
	return _sabotage_anim == 1

static var _sabotage_carry: int = -1

## Negative control (UW_ANIM_SABOTAGE=carry): the carry slots are mapped to the idle clip.
## test_carry_clips.gd checks clip identity in the carry_loco blend, so this must turn
## the test red (rc=1); a normal run is unaffected.
static func sabotage_carry() -> bool:
	if _sabotage_carry < 0:
		_sabotage_carry = 1 if OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE").strip_edges() == "carry" else 0
	return _sabotage_carry == 1


static var _sabotage_noshared: int = -1

## Negative control (UW_ANIM_SABOTAGE=noshared): shared-library clips are unavailable.
## The sit slots are shared-library contracts even when a newer character model also
## bakes A_Jason_Sit_* clips, so those native clips are ignored in this mode too.
## This keeps the real set_seated() path red instead of letting a native clip mask
## the missing shared borrow.
static func sabotage_noshared() -> bool:
	if _sabotage_noshared < 0:
		_sabotage_noshared = 1 if OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE").strip_edges() == "noshared" else 0
	return _sabotage_noshared == 1


func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_animation_player(c)
		if r != null:
			return r
	return null

## Resolve a logical slot ("run") to a clip that exists in this model's AnimationPlayer.
func resolve_clip(slot: String, ap: AnimationPlayer) -> String:
	var logical: String = clip_names[slot] if clip_names.has(slot) else slot
	if ap.has_animation(logical):
		return logical
	if clip_prefix != "" and logical.begins_with("A_Jason_"):
		var shared := clip_prefix + logical.substr("A_Jason_".length())
		if ap.has_animation(shared):
			return shared
		return shared
	return logical


## True for the two sit-loop contracts owned by the shared humanoid library.
func _is_sit_slot(slot: String) -> bool:
	return slot == "sit_driver" or slot == "sit_passenger"


## True when the logical slot can currently be served by the model. The noshared
## negative control deliberately treats sit clips as unavailable even if a newer
## model bakes native A_Jason_Sit_* clips.
func _slot_clip_available(slot: String, ap: AnimationPlayer) -> bool:
	if sabotage_noshared() and _is_sit_slot(slot):
		return false
	return ap.has_animation(resolve_clip(slot, ap))


func _clip(slot: String, ap: AnimationPlayer) -> String:
	if sabotage_carry() and (slot == "carry_idle" or slot == "carry_walk"):
		return resolve_clip("idle", ap)
	var name := resolve_clip(slot, ap)
	if _slot_clip_available(slot, ap):
		return name
	if sabotage_noshared() and _is_sit_slot(slot):
		# Do not let a model-native sit clip mask the missing shared-library borrow.
		if not missing_clips.has(slot):
			missing_clips.append(slot)
		var idle := resolve_clip("idle", ap)
		return idle if ap.has_animation(idle) else name
	# T-ANIM-01: the clip is not baked into this model - take it from the shared humanoid
	# library (same 53-bone contract), re-addressed to this model's skeleton path.
	if _borrow_shared_clip(name, ap):
		return name
	if not missing_clips.has(slot):
		missing_clips.append(slot)
	var idle := resolve_clip("idle", ap)
	return idle if ap.has_animation(idle) else name

## Contract check of the current model: one "slot: problem" line per mapped clip that is
## missing from the AnimationPlayer or named with a loop suffix. Empty = OK.
func validate_clips() -> PackedStringArray:
	var errs: PackedStringArray = []
	if animation_player == null:
		errs.append("no AnimationPlayer in model")
		return errs
	for slot in clip_names:
		var n := resolve_clip(slot, animation_player)
		if not _slot_clip_available(slot, animation_player):
			errs.append("%s: clip %s not in model" % [slot, n])
		if n.ends_with("_Loop"):
			errs.append("%s: clip %s uses a _Loop suffix (loop mode comes from the manifest)" % [slot, n])
	return errs

## Builds the default locomotion graph:
##   loco (BlendSpace1D by speed) ─┐
##   crouch_loco (BlendSpace1D) ───┴ crouch (Blend2) ─┐
##   aim_loco (BlendSpace2D by local move dir) ───────┴ aim (Blend2) ─┐
##   oneshot (OneShot: shoot / reload / car) ─────────────────────────┴ oneshot ─┐
##   carry_loco (BlendSpace1D) ───────────────────────────────────────┴ carry (Blend2) ─┐
##   jump_loop ─────────────────────────────────────────────────────────────────────────┴ air
##     → jump (OneShot: jump_start) → land (OneShot: land) → output
##
## The spine twist on top of all of this is AimSpineModifier (upper-body layer, T-GP-04) - a
## SkeletonModifier3D, because a bone filter inside the tree would have to be maintained as a
## NodePath list that breaks on every re-export. The modifier only touches Spine/Chest/UpperChest,
## so the legs always keep the locomotion clip.
func build_default_tree(ap: AnimationPlayer) -> AnimationTree:
	var bt := AnimationNodeBlendTree.new()

	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = 6.0
	for slot in ["idle", "walk", "run", "sprint"]:
		loco.add_blend_point(_anim(slot, ap), CLIP_SPEEDS[slot], -1, slot)
	bt.add_node("loco", loco, Vector2(0, 0))

	var cloco := AnimationNodeBlendSpace1D.new()
	cloco.min_space = 0.0
	cloco.max_space = 2.0
	for slot in ["crouch_idle", "crouch_walk"]:
		cloco.add_blend_point(_anim(slot, ap), CLIP_SPEEDS[slot], -1, slot)
	bt.add_node("crouch_loco", cloco, Vector2(0, 200))

	var aloco := AnimationNodeBlendSpace2D.new()
	aloco.add_blend_point(_anim("aim_idle", ap), Vector2.ZERO, -1, "aim_idle")
	aloco.add_blend_point(_anim("aim_walk_fwd", ap), Vector2(0, 1), -1, "aim_walk_fwd")
	aloco.add_blend_point(_anim("aim_walk_back", ap), Vector2(0, -1), -1, "aim_walk_back")
	aloco.add_blend_point(_anim("aim_walk_left", ap), Vector2(-1, 0), -1, "aim_walk_left")
	aloco.add_blend_point(_anim("aim_walk_right", ap), Vector2(1, 0), -1, "aim_walk_right")
	bt.add_node("aim_loco", aloco, Vector2(0, 400))

	var cloco2 := AnimationNodeBlendSpace1D.new()
	cloco2.min_space = 0.0
	cloco2.max_space = 2.0
	cloco2.add_blend_point(_anim("carry_idle", ap), 0.0, -1, "carry_idle")
	cloco2.add_blend_point(_anim("carry_walk", ap), CLIP_SPEEDS["walk"], -1, "carry_walk")
	bt.add_node("carry_loco", cloco2, Vector2(0, 500))
	bt.add_node("carry_pace", AnimationNodeTimeScale.new(), Vector2(500, 500))     # T-MIS-09: faster steps, no sliding feet

	bt.add_node("jump_loop", _anim("jump_loop", ap), Vector2(0, 700))
	bt.add_node("crouch", AnimationNodeBlend2.new(), Vector2(300, 100))
	bt.add_node("aim", AnimationNodeBlend2.new(), Vector2(500, 200))
	bt.add_node("oneshot_clip", _anim("shoot", ap), Vector2(600, 450))
	var oneshot := AnimationNodeOneShot.new()
	oneshot.fadein_time = 0.04
	oneshot.fadeout_time = 0.12
	bt.add_node("oneshot", oneshot, Vector2(700, 250))
	bt.add_node("carry", AnimationNodeBlend2.new(), Vector2(900, 250))
	bt.add_node("air", AnimationNodeBlend2.new(), Vector2(1100, 300))
	var land := AnimationNodeOneShot.new()
	land.fadein_time = 0.05
	land.fadeout_time = 0.15
	bt.add_node("land", land, Vector2(1300, 300))
	bt.add_node("land_clip", _anim("land", ap), Vector2(1100, 550))
	var jump := AnimationNodeOneShot.new()
	jump.fadein_time = 0.05
	jump.fadeout_time = 0.2
	bt.add_node("jump", jump, Vector2(1200, 300))
	bt.add_node("jump_clip", _anim("jump_start", ap), Vector2(1000, 550))

	bt.connect_node("crouch", 0, "loco")
	bt.connect_node("crouch", 1, "crouch_loco")
	bt.connect_node("aim", 0, "crouch")
	bt.connect_node("aim", 1, "aim_loco")
	bt.connect_node("oneshot", 0, "aim")
	bt.connect_node("oneshot", 1, "oneshot_clip")
	bt.connect_node("carry", 0, "oneshot")
	bt.connect_node("carry_pace", 0, "carry_loco")
	bt.connect_node("carry", 1, "carry_pace")
	bt.connect_node("air", 0, "carry")
	bt.connect_node("air", 1, "jump_loop")
	bt.connect_node("jump", 0, "air")
	bt.connect_node("jump", 1, "jump_clip")
	bt.connect_node("land", 0, "jump")
	bt.connect_node("land", 1, "land_clip")
	bt.connect_node("output", 0, "land")

	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	tree.tree_root = bt
	add_child(tree)
	tree.anim_player = tree.get_path_to(ap)
	tree.active = true
	if not missing_clips.is_empty():
		push_warning("CharacterVisual: model is missing clips for %s (using idle)" % ", ".join(missing_clips))
	return tree

func _anim(slot: String, ap: AnimationPlayer) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = _clip(slot, ap)
	return a

func _on_player_jumped() -> void:
	_jump_requested = true

# --- T-GP-04: one-shot clips (shoot / reload / death / car) ----------------------

## Length of a slot's clip in seconds (0 if the model has none). This is what drives the
## vehicle's enter/exit timing, so animation and gameplay can never drift apart.
func clip_length(slot: String) -> float:
	if animation_player == null:
		return 0.0
	if not _slot_clip_available(slot, animation_player):
		return 0.0
	var name := resolve_clip(slot, animation_player)
	if not animation_player.has_animation(name):
		return 0.0
	return animation_player.get_animation(name).length

## Clip to play for a car enter/exit slot on the door side used (right_side = the door was
## SOCKET_Exit_Right): the _R variant when the model has it, otherwise the base (left) slot.
## Enter/exit durations are side-independent (manifest: both sides 1.5 s), so the vehicle's
## enter_duration()/exit_duration() keep reading the base slot.
func car_clip_name(slot: String, right_side: bool) -> String:
	if right_side and animation_player != null:
		var r := CAR_ENTER_R_CLIP if slot == "car_enter" else CAR_EXIT_R_CLIP
		if animation_player.has_animation(resolve_clip(r, animation_player)):
			return r
	return slot


func is_one_shot_playing() -> bool:
	return one_shot_left > 0.0


## Plays a one-shot slot on top of the locomotion graph (see build_default_tree: "oneshot").
## The reload clip is 1.6 s and the weapon's reload is 1.6 s, so the tree keeps the clip instead
## of stretching it; mismatch is visible in the tests.
func play_one_shot(slot: String) -> float:
	if animation_tree == null or animation_player == null:
		return 0.0
	var len := clip_length(slot)
	if len <= 0.0:
		return 0.0
	if sabotage_anim():
		slot = "idle"  # wrong mapping on purpose (negative control)
		len = clip_length("idle")
	var clip := resolve_clip(slot, animation_player)
	var anim_name := "oneshot_clip"
	if animation_tree.tree_root is AnimationNodeBlendTree:
		var bt := animation_tree.tree_root as AnimationNodeBlendTree
		# AnimationNodeBlendTree uses StringName keys (no NodePath lookup, no null-returning get).
		var n := bt.get_node(StringName(anim_name)) as AnimationNodeAnimation
		if n != null:
			n.animation = clip
	animation_tree.set("parameters/oneshot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	one_shot_left = len
	one_shot_name = clip
	match slot:
		"shoot":
			shots_played += 1
		"reload":
			reloads_played += 1
	one_shot_played.emit(clip)
	return len


signal one_shot_played(clip: String)


## Plays the car enter/exit clip for the given side ("left" or "right").
## Returns the clip length for the vehicle's timer.
func play_car_clip(enter: bool, side: String) -> float:
	var slot := "car_enter_" + side if enter else "car_exit_" + side
	return play_one_shot(slot)


func _tick_one_shots(delta: float) -> void:
	if one_shot_left > 0.0:
		one_shot_left = maxf(one_shot_left - delta, 0.0)


## --- generic (NPC) driver ---------------------------------------------------------
## PlayerController drives the player through update_from_player(); NPCs only have a speed and
## an FSM state, so they push these values and the visual smooths them the same way.
var speed := 0.0
var aiming := false
var crouching := false
var dead := false
## True once the death clip has been started (so it is not restarted every frame).
var _death_stopped := false

func set_speed(v: float) -> void:
	speed = v

func set_aiming(v: bool) -> void:
	aiming = v

func set_crouching(v: bool) -> void:
	crouching = v

func set_dead(v: bool) -> void:
	dead = v

## Called by NPCController every physics frame (there is no PlayerController to read from).
func update_generic(delta: float) -> void:
	var t := 1.0 - exp(-blend_rate * delta)
	_crouch = lerpf(_crouch, 1.0 if crouching else 0.0, t)
	_aim = lerpf(_aim, 1.0 if aiming else 0.0, t)
	_air = lerpf(_air, 0.0, t)
	_death = lerpf(_death, 1.0 if dead else 0.0, t)
	_sync_aim_modifier(t)
	_tick_one_shots(delta)
	if animation_tree == null:
		return
	if dead:
		# Death clip, then freeze the pose at its end (no locomotion, no aim lean).
		if _death_stopped:
			if one_shot_left <= 0.0 and animation_tree.active:
				animation_tree.active = false
			return
		animation_tree.set("parameters/loco/blend_position", 0.0)
		animation_tree.set("parameters/crouch_loco/blend_position", 0.0)
		animation_tree.set("parameters/crouch/blend_amount", 0.0)
		animation_tree.set("parameters/aim/blend_amount", 0.0)
		animation_tree.set("parameters/air/blend_amount", 0.0)
		return
	animation_tree.set("parameters/loco/blend_position", speed)
	animation_tree.set("parameters/crouch_loco/blend_position", speed)
	animation_tree.set("parameters/aim_loco/blend_position", Vector2.ZERO)
	animation_tree.set("parameters/crouch/blend_amount", _crouch)
	animation_tree.set("parameters/aim/blend_amount", _aim)
	animation_tree.set("parameters/air/blend_amount", _air)

func _shoot_blend(_t: float) -> void:
	pass


## Aim weight follows the aim state (0.35 s ramp, so the spine does not snap).
func _sync_aim_modifier(t: float) -> void:
	if aim_modifier != null:
		aim_modifier.aim_pitch = aim_pitch
		aim_modifier.aim_yaw = aim_yaw
		aim_modifier.weight = lerpf(aim_modifier.weight, _aim, minf(t * 2.0, 1.0))

## Finds the first Vehicle in the node's ancestor chain. Vehicle sockets are
## authored below the vehicle model, so the seat's direct parent is not the
## Vehicle itself. The walk starts at the socket and therefore also supports
## sockets parented directly below a Vehicle.
static func find_vehicle_ancestor(node: Node) -> Vehicle:
	var ancestor := node
	while ancestor != null:
		var vehicle := ancestor as Vehicle
		if vehicle != null:
			return vehicle
		ancestor = ancestor.get_parent()
	return null


## How the hands close around a grip: the fingers of the pistol clip, for every gun and every pose (T-ANIM-03).
func _grip_fingers(sk: Skeleton3D) -> Dictionary:
	var out := {}
	if animation_player == null:
		return out
	var clip := _clip("aim_idle", animation_player)
	if clip == "" or not animation_player.has_animation(clip):
		return out
	var anim := animation_player.get_animation(clip)
	for i in anim.get_track_count():
		if anim.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(anim.track_get_path(i).get_concatenated_subnames())
		for part in ["Thumb", "Index", "Middle", "Ring", "Little", "Pinky"]:
			if part in bone and sk.find_bone(bone) >= 0:
				out[sk.find_bone(bone)] = anim.rotation_track_interpolate(i, 0.0)
	return out

## The gun in the right hand, in the space of the hand's bone. Empty when it does not hang on a hand.
func _grip_in_hand(weapon: Weapon) -> Array:
	if weapon == null or weapon.grip == null:
		return []
	var socket := weapon.get_parent() as Node3D
	if socket == null or not socket.get_parent() is BoneAttachment3D:
		return []
	return [socket.transform * (socket.global_transform.affine_inverse() * weapon.grip.global_transform)]

## T-MIS-09: what he holds in front of him with both hands. CarriedItem puts itself here and takes itself away.
var cargo: CarriedItem

func hands_full() -> bool:
	return is_instance_valid(cargo)

## The player already belongs to the vehicle, but the man stands at its door until the crate is in.
var _stay_left := 0.0
var _stay_yaw := 0.0
var _stay_was := Transform3D.IDENTITY

func stay_behind(seconds: float, yaw: float) -> void:
	if _stay_left > 0.0 or is_seated() or not is_visible_in_tree():
		return
	_stay_left = seconds
	_stay_yaw = yaw
	_stay_was = transform
	var here := global_transform
	top_level = true
	global_transform = here

func is_staying() -> bool:
	return _stay_left > 0.0

func end_stay() -> void:
	if _stay_left <= 0.0:
		return
	_stay_left = 0.0
	top_level = false
	transform = _stay_was
	visible = false

func _tick_stay(delta: float) -> void:
	if _stay_left > delta:
		_stay_left -= delta
		global_rotation.y = lerp_angle(global_rotation.y, _stay_yaw, 1.0 - exp(-9.0 * delta))
		if animation_tree != null:
			animation_tree.set("parameters/carry_loco/blend_position", 0.0)
	else:
		end_stay()

var _raise := 0.0                    ## a two-handed gun is up: aiming, or a shot from the hip a moment ago
var _hold := 0.0
var _run := 0.0

## The recoil of a shot, in the arms: two-handed guns jump by themselves, everything else has a clip.
func shot_from(weapon: Weapon) -> void:
	if hand_ik != null and hand_ik.ik_mode == "long":
		hand_ik.kick()
		shots_played += 1
	elif weapon != null and weapon.data != null and not weapon.data.is_melee():
		play_one_shot("shoot")

## NPCs: the support hand comes up when he aims; before that the fingers of the right hand stay closed on the grip.
func hold_pistol(weapon: Weapon, direction: Vector3) -> void:
	var grip := _grip_in_hand(weapon)
	if grip.is_empty():
		hand_ik.clear_ik()
	elif _aim > 0.5 and weapon.data.id.begins_with("WPN_Pistol") and not weapon.is_reloading:
		hand_ik.set_pistol_mode(grip[0], direction, smoothstep(0.5, 0.97, _aim))
	else:
		hand_ik.set_carry_mode()

## Two hands on a gun that needs them. False = this gun is held some other way.
func hold_long_gun(weapon: Weapon, direction: Vector3, up: bool, planar_speed: float, delta: float) -> bool:
	if hand_ik == null or weapon == null or weapon.data == null or not LongGunHold.knows(weapon.data.id):
		_hold = 0.0
		return false
	var grip := _grip_in_hand(weapon)
	if grip.is_empty() or (OS.is_debug_build() and OS.get_environment("UW_GUN_SABOTAGE") == "onehand"):
		return false
	_raise = move_toward(_raise, 1.0 if up else 0.0, delta * (6.0 if up else 3.0))
	_hold = move_toward(_hold, 1.0 if weapon.visible else 0.0, delta * 6.0)
	_run = move_toward(_run, smoothstep(3.0, 4.6, planar_speed), delta * 4.0)
	var reload := -1.0
	if weapon.is_reloading and weapon.data.reload_time > 0.0:
		reload = 1.0 - weapon.reload_left / weapon.data.reload_time
	hand_ik.set_long_mode(weapon.data.id, grip[0], direction, smoothstep(0.0, 1.0, _raise), _run, reload, smoothstep(0.0, 1.0, _hold))
	return true

## Sync Hand-IK for pistol support hand (when aiming) or steering wheel (when driving).
func _sync_hand_ik(p: PlayerController) -> void:
	if hand_ik == null:
		return
	if hands_full() and not p.dying:
		hand_ik.set_crate_mode(cargo)
		return
	# Pistol support hand: active when aiming with pistol equipped.
	var wctrl := p.get_node_or_null("WeaponController") as PlayerWeaponController
	var weapon := wctrl.weapon if wctrl != null else null
	var weapon_data := weapon.data if weapon != null else null
	var is_pistol := weapon_data != null and weapon_data.id.begins_with("WPN_Pistol")
	if _aim > 0.5 and is_pistol and not weapon.is_reloading and not p.dying and not carrying \
			and p.vehicle == null and p.camera_rig != null and weapon.grip != null:
		# The attachment still has the preceding frame's world pose. Its child
		# socket is rigid; HandIK composes it with this frame's animated hand.
		var socket := weapon.get_parent() as Node3D
		if socket != null and socket.get_parent() is BoneAttachment3D:
			var grip_local := socket.transform * (socket.global_transform.affine_inverse() * weapon.grip.global_transform)
			hand_ik.set_pistol_mode(grip_local, p.camera_rig.get_aim_ray()[1], smoothstep(0.5, 0.97, _aim))
			return
	if p.vehicle == null and not p.dying and not carrying and seated_slot == "" and not (one_shot_left > 0.0 and one_shot_name.contains("Car_")) \
			and p.camera_rig != null and weapon != null:
		if hold_long_gun(weapon, p.camera_rig.get_aim_ray()[1], p.is_aiming or p.combat_face_time > 0.0, p.get_planar_speed(), get_process_delta_time()):
			return
	# Steering wheel: active when seated as driver. Vehicle sockets are authored
	# below the vehicle model, so walk up until the owning Vehicle is found.
	if seated_slot == "sit_driver" and _seat != null:
		var vehicle := find_vehicle_ancestor(_seat)
		if vehicle != null:
			var wheel_pose := vehicle.get_steering_wheel_pose()
			hand_ik.set_steering_mode(wheel_pose, vehicle.get_steering_rim_axis(), vehicle.steer_angle_deg)
			return
	# No IK active: at most the fingers on whatever he carries.
	if p.vehicle == null and not p.dying and not carrying and seated_slot == "" and weapon != null and weapon.visible \
			and not weapon.is_reloading and not (one_shot_left > 0.0 and one_shot_name.contains("Car_")):
		hand_ik.set_carry_mode()
	else:
		hand_ik.clear_ik()


func update_from_player(p: PlayerController, delta: float) -> void:
	if _player != p:
		_player = p
		p.jumped.connect(_on_player_jumped)
	# Death wins over locomotion: the same one-shot path the NPCs use (T-GP-04). It starts on the
	# FIRST frame after death (no ramp), because the death clip is not a blend - it is the event.
	if p.dying:
		dead = true
		aiming = false
		speed = 0.0
		if not _death_stopped and animation_tree != null:
			play_one_shot("death")
			_death_stopped = true
		update_generic(delta)
		return
	var t := 1.0 - exp(-blend_rate * delta)
	var in_air := p.move_state == PlayerController.MoveState.AIR and p.air_time > 0.1
	_crouch = lerpf(_crouch, 1.0 if p.is_crouching else 0.0, t)
	_aim = lerpf(_aim, 1.0 if p.is_aiming else 0.0, t)
	_air = lerpf(_air, 1.0 if in_air else 0.0, t)
	# T-GP-04: the upper-body layer only leans while aiming, and it leans towards the CAMERA -
	# not towards the body facing, which is why the camera rig owns the angles.
	if p.camera_rig != null:
		var fwd := p.camera_rig.get_flat_forward()
		# Both CameraRig and the upper body use positive pitch for looking up.
		aim_pitch = p.camera_rig.get_effective_pitch()
		# Signed angle from the body facing to the look direction (+ = looking left of the body).
		aim_yaw = wrapf(atan2(fwd.x, fwd.z) - p.facing_yaw, -PI, PI)
	_sync_aim_modifier(t)
	_carry = lerpf(_carry, 1.0 if carrying else 0.0, t)
	_tick_one_shots(delta)
	_shoot_blend(t)
	if animation_tree == null:
		_was_air = in_air
		_jump_requested = false
		return
	var speed := p.get_planar_speed()
	# Local move direction relative to facing (for aim strafing), normalised to aim speed.
	# Model faces +Z, so its right-hand side is -X: x = right, y = forward.
	var local := Vector3(p.velocity.x, 0.0, p.velocity.z).rotated(Vector3.UP, -p.facing_yaw)
	var strafe := Vector2(-local.x, local.z) / maxf(p.aim_move_speed, 0.01)
	animation_tree.set("parameters/loco/blend_position", speed)
	animation_tree.set("parameters/crouch_loco/blend_position", speed)
	animation_tree.set("parameters/aim_loco/blend_position", strafe.limit_length(1.0))
	animation_tree.set("parameters/crouch/blend_amount", _crouch)
	animation_tree.set("parameters/aim/blend_amount", _aim)
	animation_tree.set("parameters/air/blend_amount", _air)
	animation_tree.set("parameters/carry/blend_amount", _carry)
	animation_tree.set("parameters/carry_loco/blend_position", speed)
	animation_tree.set("parameters/carry_pace/scale", maxf(1.0, speed / float(CLIP_SPEEDS["walk"])))
	if _jump_requested:
		animation_tree.set("parameters/jump/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	if _was_air and not in_air:
		animation_tree.set("parameters/land/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_jump_requested = false
	_was_air = in_air


# --- seated in a vehicle (B-011) -------------------------------------------------

## Slot of the sit clip while seated ("sit_driver" / "sit_passenger"), "" on foot.
var seated_slot := ""
var _seat: Node3D
var _seat_scale := Vector3.ONE
var _saved_xform := Transform3D.IDENTITY
var _saved_top_level := false

## Seats the character: the AnimationTree pauses, the looping sit clip plays on the
## AnimationPlayer and this node is pinned to `seat` (SOCKET_Seat_*) - the clip's root IS the
## seat's H-point, so no per-car offset exists. `slot` "" stands the character up again (the
## transform and the tree come back). False if the model cannot serve the sit clip.
func set_seated(slot: String, seat: Node3D = null) -> bool:
	if slot == "":
		if seated_slot == "":
			return true
		seated_slot = ""
		_seat = null
		if foot_ik != null:
			foot_ik.set_seated(false)
		top_level = _saved_top_level
		transform = _saved_xform
		if animation_player != null:
			animation_player.stop()
		if animation_tree != null:
			animation_tree.active = true
		return true
	if animation_player == null or seat == null:
		return false
	end_stay()
	var clip := _clip(slot, animation_player)
	if missing_clips.has(slot) or not animation_player.has_animation(clip):
		return false
	if seated_slot == "":
		_saved_xform = transform
		_saved_top_level = top_level
		_seat_scale = global_basis.get_scale()
	seated_slot = slot
	_seat = seat
	if foot_ik != null:
		foot_ik.set_seated(true)
	if animation_tree != null:
		animation_tree.active = false
	if aim_modifier != null:
		aim_modifier.weight = 0.0
	var anim := animation_player.get_animation(clip)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR
	animation_player.play(clip)
	top_level = true
	_pin_to_seat()
	return true


func is_seated() -> bool:
	return seated_slot != ""


## World position of a skeleton bone of the current model (Vector3.INF without one). Used by the
## seat checks (head under the roof, pelvis on the seat) and handy for attachments.
func bone_global_position(bone: String) -> Vector3:
	var sk := find_skeleton()
	if sk == null:
		return Vector3.INF
	var i := sk.find_bone(bone)
	if i < 0:
		return Vector3.INF
	return (sk.global_transform * sk.get_bone_global_pose(i)).origin


func _pin_to_seat() -> void:
	if _seat != null and is_instance_valid(_seat) and _seat.is_inside_tree():
		global_transform = Transform3D(_seat.global_basis.orthonormalized() * Basis.from_scale(_seat_scale), _seat.global_position)


func _process(delta: float) -> void:
	if _stay_left > 0.0:
		_tick_stay(delta)
	if seated_slot != "":
		_pin_to_seat()
	# Feed the current camera (including recoil) once per rendered frame.
	# Skeleton3D runs the modifier after the animation and the spine layer.
	if hand_ik != null and _player != null:
		_sync_hand_ik(_player)


# --- shared animation library (T-ANIM-01) -----------------------------------------

## Every character shares the 53-bone SkeletonProfileHumanoid contract, so a clip authored once in
## Assets/Characters/Shared/A_Humanoid_Locomotion.glb can drive any of them. NPC models used to
## bake only 16 of the 21 library clips (no Carry_*), hence the "missing clips" warnings.
const SHARED_LIBRARY := "res://Assets/Characters/Shared/A_Humanoid_Locomotion.glb"
const SHARED_PREFIX := "A_Humanoid_"
## Returns a duplicate of `clip` from the shared library and the library's scene-root name, or
## [null, ""]. The PackedScene is cached by ResourceLoader; the instance is freed right away (a
## static node cache leaked 22 resources at exit).
static func _shared_clip(clip: String) -> Array:
	if not ResourceLoader.exists(SHARED_LIBRARY):
		return [null, ""]
	var ps := load(SHARED_LIBRARY) as PackedScene
	if ps == null:
		return [null, ""]
	var inst := ps.instantiate()
	var out: Array = [null, String(inst.name)]
	var found := inst.find_children("*", "AnimationPlayer", true, false)
	if not found.is_empty() and (found[0] as AnimationPlayer).has_animation(clip):
		out[0] = ((found[0] as AnimationPlayer).get_animation(clip) as Animation).duplicate(true)
	inst.free()
	return out

## Copies `clip` (e.g. "A_Humanoid_Carry_Walk") from the shared library into `ap`, rewriting the
## first track-path component (the source scene root) to this model's root. False if unavailable.
func _borrow_shared_clip(clip: String, ap: AnimationPlayer) -> bool:
	if OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE").strip_edges() == "noshared":
		return false
	if model == null:
		return false
	var got := CharacterVisual._shared_clip(clip)
	# A model with its own prefix (SK_Jason: A_Jason_*) borrows a clip it does not bake (e.g.
	# A_Jason_Sit_Driver) from the library by suffix (A_Humanoid_Sit_Driver), under its own name.
	if got[0] == null and clip_prefix != "" and clip.begins_with(clip_prefix) and clip_prefix != SHARED_PREFIX:
		got = CharacterVisual._shared_clip(SHARED_PREFIX + clip.substr(clip_prefix.length()))
	var anim := got[0] as Animation
	if anim == null:
		return false
	var model_root := String(model.get_child(0).name) if model.get_child_count() > 0 and model.get_child(0) is Node3D else ""
	# Track paths look like "<SceneRoot>/Armature/Skeleton3D:Hips". Find this model's own prefix
	# from one of its baked clips, so the copy addresses the same skeleton node.
	var own_prefix := ""
	for n in ap.get_animation_list():
		var a := ap.get_animation(n)
		if a.get_track_count() > 0:
			var tp := String(a.track_get_path(0))
			own_prefix = tp.substr(0, tp.find("/"))
			break
	if own_prefix == "":
		own_prefix = model_root
	for t in anim.get_track_count():
		var path := String(anim.track_get_path(t))
		var slash := path.find("/")
		if slash > 0 and own_prefix != "":
			anim.track_set_path(t, NodePath(own_prefix + path.substr(slash)))
	var lib := ap.get_animation_library("") if ap.has_animation_library("") else null
	if lib == null:
		lib = AnimationLibrary.new()
		ap.add_animation_library("", lib)
	lib.add_animation(clip, anim)
	return true

## Negative control for the capsule fix: UW_ANIM_SABOTAGE=capsule keeps the stand-in visible.
static func _sabotage_capsule() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_ANIM_SABOTAGE").strip_edges() == "capsule"
