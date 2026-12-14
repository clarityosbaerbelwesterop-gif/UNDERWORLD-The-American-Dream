# UNDERWORLD - data-driven character definition (T-ART-01b).
# One .tres per character under res://Data/Characters/. Values come from the spec JSON
# (Config/Characters/*.json) and are used by the pipeline and runtime.
class_name CharacterData
extends Resource

## Unique identifier (matches asset_name in spec JSON, e.g. "SK_Jason").
@export var character_id := "SK_Jason"

## Human-readable name.
@export var display_name := "Character"

## Path to the character spec JSON (Config/Characters/*.json).
@export var spec_path: String

## Path to the exported GLB asset.
@export var model_path: PackedScene

## Clip prefix used in the AnimationPlayer (e.g. "A_Jason_", "A_Humanoid_").
@export var clip_prefix := "A_Jason_"

## Character height in metres (from spec).
@export var height_m := 1.82

## Boot sole extra height in metres.
@export var boot_sole_extra_m := 0.024

## Concept art references.
@export var concept_turnaround: String
@export var concept_head: String

## Budget key for asset budgets (Config/asset_budgets.json).
@export var budget_key := "Characters/SK_Jason"

## Skeleton profile (must be SkeletonProfileHumanoid for shared animations).
@export var skeleton_profile := "SkeletonProfileHumanoid"

## Required deform bone count.
@export var deform_bone_count := 53

## Material count limit.
@export var material_limit := 10

## LOD0 triangle budget.
@export var lod0_tri_budget := 40000

## Whether this character uses the shared humanoid animation library.
@export var uses_shared_anims := false

## List of required animation clips (logical names without prefix).
@export var required_clips: Array[String] = [
	"idle", "walk", "run", "sprint",
	"crouch_idle", "crouch_walk",
	"jump_start", "jump_loop", "land",
	"aim_idle", "aim_walk_fwd", "aim_walk_back", "aim_walk_left", "aim_walk_right",
	"shoot", "reload",
	"carry_idle", "carry_walk",
	"death",
	"car_enter", "car_exit",
	"sit_driver", "sit_passenger",
	"vault"
]

## Clip speeds in m/s (for locomotion clips).
@export var clip_speeds: Dictionary = {
	"idle": 0.0, "walk": 1.4, "run": 3.5, "sprint": 6.0,
	"crouch_idle": 0.0, "crouch_walk": 1.2
}

## Socket names that must be present in the skeleton.
@export var required_sockets: Array[String] = ["SOCKET_RightHand_Weapon"]