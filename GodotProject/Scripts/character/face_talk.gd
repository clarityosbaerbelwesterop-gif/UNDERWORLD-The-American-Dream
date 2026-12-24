## T-MIS-07 - a person who talks: mouth shapes from the words, eyelids, brows, the head turning to the
## other one, a nod on the stress and now and then a hand. One node per skeleton, added when somebody
## speaks and gone when the scene is over, so people on the street cost nothing.
## Characters without mouth shapes still turn, nod and gesture.
## UW_TALK_SABOTAGE=mute keeps the face still, =stiff the body.
class_name FaceTalk
extends SkeletonModifier3D

const SHAPES := {
	"aa": {"viseme_aa": 0.42, "jawOpen": 0.20},
	"ee": {"viseme_E": 0.62, "jawOpen": 0.09},
	"oh": {"viseme_O": 0.72, "jawOpen": 0.10},
	"mm": {"viseme_PP": 0.75},
	"ff": {"viseme_FF": 0.65, "jawOpen": 0.03},
	"cc": {"viseme_E": 0.26, "jawOpen": 0.07},
	"": {},
}
const LETTERS := {
	"a": "aa", "i": "ee", "e": "ee", "y": "ee", "o": "oh", "u": "oh", "w": "oh",
	"m": "mm", "b": "mm", "p": "mm", "f": "ff", "v": "ff",
}
const HEAD_LIMIT := 0.75           # rad: further round the body has to turn

var mood := 0.0                    # -1 frown .. 1 smile
var look_target := Vector3.INF
var speaking := false
var loudness := 0.0                # 0..1, how much the speaker is into it right now
var _track: Array[Vector2] = []    # x = end time, y = index into _keys
var _keys: PackedStringArray = []
var _clock := 0.0
var _length := 0.0
var _meshes: Array = []            # [MeshInstance3D, {shape: index}]
var _now := {}
var _blink_in := 1.6
var _blink := 0.0
var _turn := Vector2.ZERO
var _hand := 0.0
var _hand_goal := 0.0
var _hand_side := 1.0
var _hand_in := 0.6
var _rng := RandomNumberGenerator.new()
var _leaving := false

static func sabotage(mode: String) -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_TALK_SABOTAGE") == mode

## The talker of a character (player, NPC or plain model). Null when it has no skeleton.
static func of(who: Node) -> FaceTalk:
	if who == null or not is_instance_valid(who):
		return null
	var skeletons := who.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return null
	for child in skeletons[0].get_children():
		if child is FaceTalk and not child.is_queued_for_deletion():
			child._leaving = false
			return child
	var talk := FaceTalk.new()
	talk.name = "FaceTalk"
	skeletons[0].add_child(talk)
	return talk

func _ready() -> void:
	_rng.seed = hash(get_skeleton().get_path())
	for node in get_skeleton().get_parent().find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh      # a phone or a glass in the hand is a plain primitive
		if mesh == null or mesh.get_blend_shape_count() == 0:
			continue
		var index := {}
		for i in mesh.get_blend_shape_count():
			index[String(mesh.get_blend_shape_name(i))] = i
		_meshes.append([node, index])

func has_face() -> bool:
	return not _meshes.is_empty()

## `spoken` = length of the voice clip (T-AUD-04): the mouth closes with the last word. 0 = estimated from the letters.
func speak(text: String, seconds: float, spoken := 0.0) -> void:
	_track.clear()
	_keys.clear()
	var units := 0.0
	for sound: Array in sounds(text):
		units += sound[1]
	if units <= 0.0:
		hush()
		return
	# people talk at their own pace: about fifteen letters a second, faster only if the line is short
	_length = minf(maxf(0.3, seconds * 0.92), units / 13.0) if spoken <= 0.0 else spoken
	var at := 0.0
	for sound: Array in sounds(text):
		at += float(sound[1]) / units * _length
		_track.append(Vector2(at, _keys.size()))
		_keys.append(sound[0])
	_clock = 0.0
	speaking = true
	_leaving = false
	mood = 0.12 if text.contains("!") else (0.25 if text.length() < 24 else 0.0)

func hush() -> void:
	speaking = false
	_track.clear()

## Let go of the face softly, then remove the node.
func leave() -> void:
	hush()
	look_target = Vector3.INF
	mood = 0.0
	_leaving = true

## [[shape, weight in letters], ...] - pauses at commas and full stops
static func sounds(text: String) -> Array:
	var out := []
	var last := ""
	for c in text.to_lower():
		var key := "cc"
		var weight := 1.0
		if c in [".", "!", "?", ":", ";", "-", "\u2026"]:
			key = ""
			weight = 3.5
		elif c in [" ", ",", "'", "\""]:
			key = "" if c == "," else "cc"
			weight = 2.2 if c == "," else 0.5
		elif LETTERS.has(c):
			key = LETTERS[c]
			weight = 1.5 if key != "mm" else 1.1
		if key == last and not out.is_empty():
			out[-1][1] += weight * 0.6
		else:
			out.append([key, weight])
		last = key
	return out

func _process_modification_with_delta(delta: float) -> void:
	delta = minf(delta, 0.1)
	var key := ""
	if speaking:
		_clock += delta
		while not _track.is_empty() and _clock > _track[0].x:
			_track.remove_at(0)
		if _track.is_empty():
			speaking = false
		else:
			key = _keys[int(_track[0].y)]
	loudness = move_toward(loudness, 1.0 if key != "" else 0.0, delta * (7.0 if key != "" else 3.0))
	_face(delta, key)
	if not sabotage("stiff"):
		_body(delta)
	if _leaving and _turn.length() < 0.01 and _hand < 0.02 and loudness <= 0.0:
		_rest()
		queue_free()

func _face(delta: float, key: String) -> void:
	_blink_in -= delta
	if _blink_in <= 0.0:
		_blink_in = _rng.randf_range(1.8, 5.0)
		_blink = 1.0
	_blink = move_toward(_blink, 0.0, delta * 6.5)
	var want: Dictionary = (SHAPES[key] as Dictionary).duplicate()
	var lids := sin(_blink * PI)
	want["eyeBlinkLeft"] = lids
	want["eyeBlinkRight"] = lids
	want["browInnerUp"] = 0.32 * loudness * (0.5 + 0.5 * sin(_clock * 2.1))
	var smile := maxf(mood, 0.0) * 0.8
	want["mouthSmileLeft"] = smile
	want["mouthSmileRight"] = smile * 0.85
	want["browDownLeft"] = maxf(-mood, 0.0) * 0.6
	want["browDownRight"] = maxf(-mood, 0.0) * 0.6
	for name: String in want:
		if not _now.has(name):
			_now[name] = 0.0
	for name: String in _now:
		var speed := 60.0 if name.begins_with("eyeBlink") else (15.0 if name.begins_with("viseme") or name == "jawOpen" else 4.0)
		_now[name] = lerpf(_now[name], float(want.get(name, 0.0)), 1.0 - exp(-speed * delta))
	if sabotage("mute"):
		return
	for entry: Array in _meshes:
		var node: MeshInstance3D = entry[0]
		if not is_instance_valid(node):
			continue
		for name: String in _now:
			if entry[1].has(name):
				node.set_blend_shape_value(entry[1][name], _now[name])

func _rest() -> void:
	for entry: Array in _meshes:
		if is_instance_valid(entry[0]):
			for name: String in _now:
				if entry[1].has(name):
					(entry[0] as MeshInstance3D).set_blend_shape_value(entry[1][name], 0.0)

func _body(delta: float) -> void:
	var sk := get_skeleton()
	var head := sk.find_bone("Head")
	if head < 0:
		return
	var goal := Vector2.ZERO
	if look_target.is_finite():
		var at := sk.global_transform.affine_inverse() * look_target - sk.get_bone_global_pose(head).origin
		var side := atan2(at.x, at.z)                       # the models look along +Z
		if absf(side) < 1.9:
			goal = Vector2(clampf(side, -HEAD_LIMIT, HEAD_LIMIT), clampf(-atan2(at.y, Vector2(at.x, at.z).length()), -0.35, 0.35))
	_turn = _turn.lerp(goal, 1.0 - exp(-5.0 * delta))
	var nod := loudness * (0.045 * sin(_clock * 5.3) + 0.03 * sin(_clock * 2.3 + 1.0))
	_spin(sk, "Neck", Basis(Vector3.UP, _turn.x * 0.4) * Basis(Vector3.RIGHT, _turn.y * 0.4 + nod * 0.5))
	_spin(sk, "Head", Basis(Vector3.UP, _turn.x * 0.6 + loudness * 0.05 * sin(_clock * 1.7)) * Basis(Vector3.RIGHT, _turn.y * 0.6 + nod)
		* Basis(Vector3.BACK, loudness * 0.05 * sin(_clock * 1.1)))
	_hand_in -= delta
	if _hand_in <= 0.0:
		_hand_goal = _rng.randf_range(0.55, 1.0) if speaking and _hand_goal == 0.0 and _length - _clock > 0.8 else 0.0
		if _hand_goal > 0.0 and _hand < 0.05:
			_hand_side = 1.0 if _rng.randf() < 0.65 else -1.0
		_hand_in = _rng.randf_range(0.7, 1.5)
	_hand = lerpf(_hand, _hand_goal if speaking else 0.0, 1.0 - exp(-4.5 * delta))
	if _hand > 0.01:
		var arm := "Right" if _hand_side > 0.0 else "Left"
		var beat := 0.10 * sin(_clock * 6.0) * loudness
		_spin(sk, arm + "UpperArm", Basis(Vector3.RIGHT, -0.22 * _hand))
		_spin(sk, arm + "LowerArm", Basis(Vector3.UP, _hand_side * 0.25 * _hand) * Basis(Vector3.RIGHT, -(1.05 + beat) * _hand))

## Turn a bone about axes of the body, whatever its own axes are.
func _spin(sk: Skeleton3D, bone: String, by: Basis) -> void:
	var i := sk.find_bone(bone)
	if i < 0:
		return
	var pose := sk.get_bone_global_pose(i)
	pose.basis = by * pose.basis
	sk.set_bone_global_pose(i, pose)
