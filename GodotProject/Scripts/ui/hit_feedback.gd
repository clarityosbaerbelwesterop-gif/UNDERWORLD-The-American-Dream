# UNDERWORLD - what the player sees when he is hit (T-GP-06, live QA F-4-7). Child of the combat HUD, under everything else.
#   edge   a thick crescent with a tip near the edge of the picture, on the side the shot came from (top = ahead,
#          bottom = behind). It stays on the shooter while the camera turns, is larger after a hard hit, gone after LIFE.
#   frame  below LOW of his health the border of the picture darkens in a slow pulse until he is patched up or dead.
# Shape, place and brightness carry it, red is only on top. The middle of the picture is never covered, nothing flashes.
# UW_GUNFIGHT_SABOTAGE=nofeedback (nothing shows) | noend (it never goes away), debug builds only.
class_name HitFeedback
extends Control

const LIFE := 1.2            ## s
const FADE := 0.6            ## s of LIFE
const SAME := 20.0           ## degrees: a hit from there again renews the edge instead of adding one
const LOW := 0.3             ## share of the health
const PULSE := 0.8           ## 1/s, far below what can trouble anybody
const RIM := 130.0           ## px of the 1920 x 1080 canvas
const FREE := 0.6            ## share of the half picture round the crosshair that stays clear

var player: PlayerController
var marks: Array = []        ## [{from: Vector3, strength: 0..1, left: s}]
var low := 0.0               ## 0 = healthy, 1 = nearly dead
var _t := 0.0

func _init() -> void:
	name = "HitFeedback"
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func bind(p: PlayerController, health: DamageReceiver) -> void:
	player = p
	health.damaged.connect(_on_damaged)
	health.health_changed.connect(func(hp: float, full: float) -> void: _set_low(hp / maxf(full, 1.0)))
	_set_low(health.health / maxf(health.max_health, 1.0))

func _set_low(share: float) -> void:
	low = clampf(1.0 - share / LOW, 0.0, 1.0) * 0.6 + 0.4 if share > 0.0 and share < LOW else 0.0
	if FairFire.sabotage("nofeedback"):
		low = 0.0
	queue_redraw()

func _on_damaged(info: DamageInfo) -> void:
	if info.source == null or player == null or FairFire.sabotage("nofeedback"):
		return
	var way := Vector3(info.direction.x, 0, info.direction.z)
	var from := player.global_position - way.normalized() * maxf(info.distance, 4.0)
	if way.length() < 0.05:
		if not info.source is Node3D:
			return
		from = (info.source as Node3D).global_position
	var strength := clampf(info.amount / 30.0, 0.25, 1.0)
	for m: Dictionary in marks:
		if absf(wrapf(bearing(m["from"]) - bearing(from), -180.0, 180.0)) < SAME:
			m["from"] = from
			m["strength"] = maxf(strength, m["strength"] * 0.7)
			m["left"] = LIFE
			return
	marks.append({"from": from, "strength": strength, "left": LIFE})
	queue_redraw()

## Degrees from straight ahead of the camera, clockwise: 90 = right, 180 = behind.
func bearing(from: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null or player == null:
		return 0.0
	var ahead := -cam.global_basis.z
	var to := from - player.global_position
	return wrapf(rad_to_deg(atan2(ahead.z, ahead.x) - atan2(to.z, to.x)) * -1.0, -180.0, 180.0)

## The crescent of a mark on a canvas of this size: its middle on an ellipse near the edge, its tip towards the shooter.
func shape(m: Dictionary, on: Vector2) -> PackedVector2Array:
	var a := deg_to_rad(bearing(m["from"]))
	var out := Vector2(sin(a), -cos(a))
	var across := Vector2(-out.y, out.x)
	var middle := on * 0.5 + out * on * 0.5 * 0.82
	var wide := lerpf(90.0, 190.0, m["strength"])
	var thick := lerpf(14.0, 34.0, m["strength"])
	var inner := PackedVector2Array()
	var outer := PackedVector2Array()
	for i in 21:
		var u := i / 10.0 - 1.0
		var at := middle + across * u * wide - out * u * u * wide * 0.3
		inner.append(at)
		outer.append(at + out * (thick * (1.0 - u * u) + 2.0 + maxf(0.0, 1.0 - absf(u) * 5.0) * 26.0))
	outer.reverse()
	return inner + outer

func _process(delta: float) -> void:
	if marks.is_empty() and low <= 0.0:
		return
	_t += delta
	if not FairFire.sabotage("noend"):
		for m: Dictionary in marks:
			m["left"] -= delta
		marks = marks.filter(func(m: Dictionary) -> bool: return m["left"] > 0.0)
	queue_redraw()

func _draw() -> void:
	if low > 0.0:
		_draw_rim(low * (0.62 + 0.14 * sin(_t * TAU * PULSE)))
	for m: Dictionary in marks:
		var a := clampf(m["left"] / FADE, 0.0, 1.0) * lerpf(0.6, 0.9, m["strength"])
		var s := shape(m, size)
		draw_colored_polygon(s, Color(0.72, 0.05, 0.03, a))
		s.append(s[0])
		draw_polyline(s, Color(0, 0, 0, a * 0.8), 5.0, true)
		draw_polyline(s, Color(1, 0.93, 0.88, a), 2.0, true)

func _draw_rim(a: float) -> void:
	var o := [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	var n := [Vector2(RIM, RIM), Vector2(size.x - RIM, RIM), size - Vector2(RIM, RIM), Vector2(RIM, size.y - RIM)]
	var dark := Color(0.16, 0.0, 0.0, a)
	var none := Color(0.16, 0.0, 0.0, 0.0)
	for i in 4:
		var k := (i + 1) % 4
		draw_polygon(PackedVector2Array([o[i], o[k], n[k], n[i]]), PackedColorArray([dark, dark, none, none]))
