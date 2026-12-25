# UNDERWORLD - Wasted / Busted (T-OW-09, M3 open-world core loop).
# Outside story missions the open world needs its own answer to death and arrest. In a story mission a death is the
# mission's own business, and an arrest fails it (T-OW-25): "Busted" on the failure screen, on from the checkpoint.
#   WASTED: Jason dies (on foot or in a car) -> slow motion, the picture drains of colour, big title,
#           fade to black -> he walks out of the hospital, healed; hospital bill, wanted level cleared.
#   BUSTED: 1-2 stars, slow (< 2.5 m/s, on foot or in a car) and an officer within 2.2 m (at the car: of its doors)
#           for 1.6 s -> hands up, same sequence -> he leaves the police station; bail, wanted level cleared.
#           While he gets into a car the clock does not run: it starts at the wheel.
# The ladder (T-OW-25): at 1-2 stars officers order and arrest. They fire only at a threat: he shot in the last 5 s,
# hurt an officer, aims at one, or runs with a gun in his hand. From 3 stars on they fire at sight.
# A side job in progress fails (SideJobManager fails it on death itself; busted fails it here).
# Negative control (manual): UW_RESPAWN_SABOTAGE=1 -> nothing happens, Jason stays dead -> FAIL.
class_name RespawnSystem
extends Node

signal wasted
signal busted
signal respawned(kind: String, at: Vector3, fee: int)

const HOSPITAL_BILL := 100
const BAIL := 250
const ARREST_RADIUS := 2.2
const ARREST_TIME := 1.6
const ARREST_MAX_STARS := 2
const ARREST_MAX_SPEED := 2.5
const SLOWMO := 0.45            # x 3.4 s real = the 1.5 s death clip plays out in slow motion
## Unscaled engine seconds, like the HUD fades. A capture can release its hold early.
var _slowmo_timer: SceneTreeTimer
var slowmo_seconds := 3.4:
	set(value):
		slowmo_seconds = value
		if _slowmo_timer != null:
			_slowmo_timer.time_left = minf(_slowmo_timer.time_left, value)
var fade_seconds := 0.6

var busy := false
var arrest_time := 0.0
var last_kind := ""
var _world: WorldRoot
var _saved_sat := 1.0
var _saved_adj := false

static func sabotage() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_RESPAWN_SABOTAGE").strip_edges() == "1"

## Hospital and police station exits: mid-block sidewalk in front of the anchor blocks (T-OW-01
## anchors sit on the block corner, inside the building line - the player has to stand on the walk).
static func hospital_pos() -> Vector3:
	return WorldLayout.node_pos(2, 5) + Vector3(WorldLayout.ROAD_HALF + 2.0, 0.2, 20.0)

static func police_pos() -> Vector3:
	return WorldLayout.node_pos(5, 3) + Vector3(WorldLayout.ROAD_HALF + 2.0, 0.2, 20.0)

const THREAT_SHOT := 5.0        # s after a shot or a hurt officer
const THREAT_AIM := 2.0         # s after he aimed at one or ran with a gun
const THREAT_REACH := 40.0      # m
const THREAT_CONE := 0.92       # cos of the angle between his sights and the officer
const THREAT_RUN := 3.0         # m/s
var threat_left := 0.0
var _by_story := false          # an arrest failed the mission; its answer is still open

func _ready() -> void:
	_world = WorldRoot.of(self)
	await get_tree().process_frame
	if _world != null and _world.player != null:
		var wc := _world.player.get_node_or_null("WeaponController")
		if wc != null and wc.has_signal("shot_fired"):
			wc.shot_fired.connect(func(_s): threat_left = THREAT_SHOT)
		var wanted := _world.get_node_or_null("Wanted") as WantedSystem
		if wanted != null:
			wanted.cop_hurt.connect(func(): threat_left = THREAT_SHOT)

## Somebody they have to stop with a bullet?
func _threat(wanted: WantedSystem, delta: float) -> bool:
	threat_left -= delta
	var p := _world.player
	var wc := p.get_node_or_null("WeaponController") as PlayerWeaponController
	if p.vehicle == null and wc != null:
		var now := p.get_planar_speed() > THREAT_RUN and wc.is_drawn()
		if p.is_aiming and not now:
			var sights := -p.camera_rig.camera.global_basis.z
			for c in wanted.officers():
				var to: Vector3 = (c as NPCController).get_eye_pos() - p.camera_rig.camera.global_position
				now = now or to.length() < THREAT_REACH and sights.dot(to.normalized()) > THREAT_CONE
		if now:
			threat_left = maxf(threat_left, THREAT_AIM)
	return threat_left > 0.0

func _set_arrest_mode(wanted: WantedSystem, on: bool) -> void:
	for c in wanted.officers():
		(c as NPCController).arrest_mode = on

## Officers reach him: beside him on foot, at a door when he sits in a car.
func _in_reach(wanted: WantedSystem) -> bool:
	var p := _world.player
	for c: NPCController in wanted.officers():
		var d := c.global_position.distance_to(p.global_position)
		if p.vehicle is Vehicle:
			for side: StringName in Vehicle.EXIT_DOORS:
				var door := (p.vehicle as Vehicle).get_socket(side)
				if door != null:
					d = minf(d, c.global_position.distance_to(door.global_position))
		if d < ARREST_RADIUS:
			return true
	return false

func _story_active() -> bool:
	var st := _world.get_node_or_null("Story") as StoryMissions
	return st != null and st.is_active()

func _physics_process(delta: float) -> void:
	if busy or sabotage() or _world == null or _world.player == null:
		return
	var p := _world.player
	var wanted := _world.get_node_or_null("Wanted") as WantedSystem
	var story := _world.get_node_or_null("Story") as StoryMissions if _story_active() else null
	if _by_story and (story == null or story.manager == null or story.manager.state != MissionManager.State.FAILED):
		_by_story = false                     # answered: behind the black the officers are gone
		if wanted != null:
			wanted.recall()
	if p.is_dead() and story == null:
		_run("wasted")
		return
	if wanted == null or p.is_dead():
		arrest_time = 0.0
		return
	var mode := WantedSystem.sabotage_mode()
	var low := wanted.stars >= 1 and wanted.stars <= ARREST_MAX_STARS and mode != "shoot" and not (mode == "no_story" and story != null)
	var threat := _threat(wanted, delta) and mode != "passive"
	var arrest := low and not threat
	_set_arrest_mode(wanted, arrest)
	if story != null and (story.manager == null or story.manager.state != MissionManager.State.RUNNING) or WorldMarker.quiet:
		arrest_time = 0.0                     # nobody is arrested in the middle of a filmed talk
		return
	var speed := p.get_planar_speed() if p.vehicle == null else WantedSystem.speed_of(p.vehicle)
	# Getting in takes longer than an arrest and he cannot steer meanwhile: the clock starts at the wheel, so that he can
	# still drive off (their own car, taken from under their noses, was over before he had the pedals).
	var boards := p.vehicle is Vehicle and (p.vehicle as Vehicle).state == Vehicle.State.ENTERING and mode != "grab"
	var gives_up := arrest and speed <= ARREST_MAX_SPEED and not boards and not (mode == "no_car" and p.vehicle != null)
	arrest_time = arrest_time + delta if gives_up and _in_reach(wanted) else maxf(arrest_time - delta * 2.0, 0.0)
	if arrest_time < ARREST_TIME:
		return
	if story == null:
		_run("busted")
		return
	arrest_time = 0.0
	_by_story = true
	p.velocity = Vector3.ZERO
	story.manager.fail("Busted")
	wanted.set_level(0, "busted")

func _run(kind: String) -> void:
	busy = true
	last_kind = kind
	arrest_time = 0.0
	if VoiceOver.instance != null:
		VoiceOver.instance.hush()              # whoever was speaking: the title has the word (T-AUD-04)
	InputGate.seal(get_tree())                # what he holds down now must not act at the hospital door (T-MIS-10)
	var p := _world.player
	InputGate.stop_car(p)
	var hud := _world.get_node_or_null("WorldHUD") as WorldHUD
	var wanted := _world.get_node_or_null("Wanted") as WantedSystem
	if kind == "busted":
		p.input_enabled = false
		p.velocity = Vector3.ZERO
		if wanted != null:
			wanted.set_level(0, "busted")     # the officers stand down: no more shots at a man with his hands up
		busted.emit()
	else:
		wasted.emit()
	if hud != null:
		hud.show_title("WASTED" if kind == "wasted" else "BUSTED",
			Color(0.78, 0.12, 0.10) if kind == "wasted" else Color(0.92, 0.92, 0.95), UWSettings.text(kind + "_why"))
	_drain_colour(true)
	Engine.time_scale = SLOWMO
	# A wall clock can run ahead of the death clip during stalls or behind it at fixed FPS.
	var scaled := OS.is_debug_build() and OS.get_environment("UW_RESPAWN_SABOTAGE") == "scaled"
	_slowmo_timer = get_tree().create_timer(slowmo_seconds, true, false, not scaled)
	await _slowmo_timer.timeout
	_slowmo_timer = null
	if hud != null:
		hud.fade_to(1.0, fade_seconds)
	await get_tree().create_timer(fade_seconds, true, false, true).timeout
	Engine.time_scale = 1.0
	_drain_colour(false)
	# --- behind the black: move, heal, settle the bill -------------------------------------------
	var v := p.vehicle
	if v != null and v.has_method("eject_driver"):
		v.eject_driver()
		await get_tree().physics_frame
		await get_tree().physics_frame
		await get_tree().physics_frame
	var jobs := _world.get_node_or_null("SideJobs") as SideJobManager
	if jobs != null and jobs.is_active():
		jobs.fail("Busted." if kind == "busted" else "You died.")
	var at := hospital_pos() if kind == "wasted" else police_pos()
	p.global_position = at
	p.velocity = Vector3.ZERO
	var hp := p.get_node_or_null("Health") as DamageReceiver
	if hp != null:
		hp.reset()
	p.revive()
	if wanted != null:
		wanted.set_level(0, kind)
	var fee := mini(_world.cash, HOSPITAL_BILL if kind == "wasted" else BAIL)
	if fee > 0:
		_world.add_cash(-fee, "Hospital bill" if kind == "wasted" else "Bail")
	else:
		_world.save()
	for i in 3:
		await get_tree().physics_frame
	if hud != null:
		hud.hide_title()
		hud.fade_to(0.0, fade_seconds)
		hud.show_notice(("Hospital bill: $%d" if kind == "wasted" else "Bail: $%d") % fee, 3.0)
	InputGate.release()
	busy = false
	respawned.emit(kind, at, fee)

func _exit_tree() -> void:
	if busy:                                  # the world is left in the middle of it
		Engine.time_scale = 1.0
		InputGate.release()

## The picture drains of colour while the title is up (Environment adjustments; LUT kept).
func _drain_colour(on: bool) -> void:
	var we := _world.get_node_or_null("Lighting/WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	var env := we.environment
	if on:
		_saved_adj = env.adjustment_enabled
		_saved_sat = env.adjustment_saturation
		env.adjustment_enabled = true
		env.adjustment_saturation = 0.15
	else:
		env.adjustment_saturation = _saved_sat
		env.adjustment_enabled = _saved_adj
