# UNDERWORLD - open-world sound director (T-AUD-02). Created by WorldRoot (like RespawnSystem), so
# the built world roots need no rebuild. It only decides WHAT plays; AudioDirector (autoload) plays:
#   street bed      city day / night by TimeOfDay darkness (crossfade), NY or LA by WorldLayout.city
#   rain layer      over the street bed while Weather rains, light or heavy by intensity
#   sirens          every police cruiser that is chasing (stars > 0): wail far, yelp inside 35 m;
#                   off when the chase ends, the car is wrecked or the player drives it
#   chase score     wanted level up -> "combat" score, the full orchestra from three stars; it rests 9 s after the last star is gone
#   score           tells AudioDirector the city and whether it is night (T-AUD-03)
#   UI cues         a new wanted star, cash gained, WASTED / BUSTED stinger
# Negative control: UW_WORLD_AUDIO_SABOTAGE=1 (debug builds) -> nothing is wired -> tests FAIL.
class_name WorldAudio
extends Node

const NIGHT_ON := 0.55          # TimeOfDay.darkness above this = night bed (with a little hysteresis)
const NIGHT_OFF := 0.45
const YELP_M := 35.0
var _world: WorldRoot
var _night := false
var _stars := 0
var _t := 0.0

static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_WORLD_AUDIO_SABOTAGE") == "1"

func _ready() -> void:
	_world = get_parent() as WorldRoot
	if _world == null or sabotage() or AudioDirector.instance == null:
		return
	await get_tree().process_frame
	var tod := _world.get_node_or_null("TimeOfDay") as TimeOfDay
	_night = tod != null and tod.darkness > NIGHT_ON
	AudioDirector.instance.score_place = WorldLayout.city
	AudioDirector.instance.score_night = _night
	AudioDirector.instance.start_ambience(_bed_key())
	var wanted := _world.get_node_or_null("Wanted") as WantedSystem
	if wanted != null:
		wanted.level_changed.connect(_on_wanted)
	var weather := _world.get_node_or_null("Weather") as Weather
	if weather != null:
		weather.rain_changed.connect(func(_r: bool): _update_rain())
	_update_rain()
	_world.cash_changed.connect(func(_c: int, d: int, _r: String):
		if d > 0:
			AudioDirector.instance.play_2d(String(AudioDirector.instance.bindings.get("ui", {}).get("cash", "UI_Cash"))))
	var rs := _world.get_node_or_null("Respawn") as RespawnSystem
	if rs != null:
		rs.wasted.connect(_stinger)
		rs.busted.connect(_stinger)

func _stinger() -> void:
	AudioDirector.instance.set_music("")
	AudioDirector.instance.play_2d(String(AudioDirector.instance.bindings.get("music", {}).get("failed", "MUS_Stinger_MissionFailed")))

func _exit_tree() -> void:
	if AudioDirector.instance != null and not sabotage():
		AudioDirector.instance.stop_ambience()
		AudioDirector.instance.score_place = ""
		AudioDirector.instance.mission_score = ""
		AudioDirector.instance.set_rain_bed(0.0)
		if AudioDirector.instance.music_state in ["combat", "talk", "explore"]:
			AudioDirector.instance.set_music("")

func _bed_key() -> String:
	return WorldLayout.city + ("_night" if _night else "")

func _on_wanted(stars: int, _reason: String) -> void:
	var a := AudioDirector.instance
	if stars > _stars:
		a.play_2d(String(a.bindings.get("ui", {}).get("wanted", "UI_Wanted")))
	_stars = stars
	if stars > 0:
		a.chase_music(true, stars)
	else:
		a.chase_music(false)
	_update_sirens()

func _update_rain() -> void:
	var weather := _world.get_node_or_null("Weather") as Weather
	var amount := weather.intensity if weather != null and weather.raining else 0.0
	AudioDirector.instance.set_rain_bed(amount)

func _update_sirens() -> void:
	var p := _world.player
	var focus := _world.focus_position()
	for car in get_tree().get_nodes_in_group(&"police_cars"):
		var v := car as Vehicle
		if v == null or not v.is_inside_tree():
			continue
		var on := _stars > 0 and not v.is_wrecked() and (p == null or p.vehicle != v)
		var mode := "Yelp" if v.global_position.distance_to(focus) < YELP_M else "Wail"
		var cur := v.get_node_or_null("UW_Siren")
		var cur_mode := String(cur.get_meta(&"mode", "")) if cur != null else ""
		if on and cur_mode != mode:
			AudioDirector.instance.set_siren(v, true, mode)
		elif not on and cur != null:
			AudioDirector.instance.set_siren(v, false)

func _process(delta: float) -> void:
	if _world == null or sabotage() or AudioDirector.instance == null:
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var tod := _world.get_node_or_null("TimeOfDay") as TimeOfDay
	if tod != null:
		var n := tod.darkness > (NIGHT_OFF if _night else NIGHT_ON)
		if n != _night:
			_night = n
			AudioDirector.instance.score_night = n
			AudioDirector.instance.start_ambience(_bed_key())
	_update_rain()
	_update_sirens()
