extends SceneTree
## T-LOOK-04 (C12, GPU report item 6) - haze budget of the live game: the open-world fog must leave the
## city readable. Measured on the WorldEnvironment the player sees (TimeOfDay blends the ENV_*.tres
## presets at runtime and Weather multiplies the density), as meteorological visibility
## V = 3.912 / fog_density = the distance at which contrast drops to 2 % (Koschmieder).
##   LA midday, golden hour and the blends between them: V >= 2.5 km (golden hour was 1.4 km = the
##   orange "Mars" soup of the aerial shots).
##   LA golden-hour fog colour: HSV saturation <= 0.40 (was 0.57).
##   NY overcast: V >= 1.8 km (was 1.0 km = milky).
##   Rain still thickens the fog, but the street stays readable (V >= 0.9 km at full rain).
## Negative control: UW_HAZE_SABOTAGE=1 (debug builds) -> TimeOfDay multiplies the fog by 2.5 -> FAIL.
const HZ := 60.0
const LA_MIN_V := 2500.0
const NY_MIN_V := 1800.0
const RAIN_MIN_V := 900.0
const LA_FOG_MAX_SAT := 0.40
var failures: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func seconds(s: float) -> void:
	for i in int(s * HZ):
		await physics_frame

func _initialize() -> void:
	_run()

static func visibility_m(env: Environment) -> float:
	return 3.912 / maxf(env.fog_density, 0.000001) if env.fog_enabled else INF

func _city(scene: String) -> WorldRoot:
	var w := (load(scene) as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await seconds(1.0)
	return w

## Live environment at hour h with dry (weather_fog 1) or wet weather. Read in the same frame as
## set_hour(), so neither the clock nor the Weather node can move the values in between.
func _env_at(w: WorldRoot, h: float, weather_fog := 1.0) -> Environment:
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	tod.weather_fog = weather_fog
	tod.set_hour(h)
	return (w.get_node("Lighting/WorldEnvironment") as WorldEnvironment).environment

func _run() -> void:
	print("[GPTEST] == haze budget (T-LOOK-04)")
	var w := await _city("res://Scenes/World/LA_World.tscn")
	var tod := w.get_node("TimeOfDay") as TimeOfDay
	for h in [12.0, 17.3, 18.6, 6.8]:
		var env := _env_at(w, h)
		var v := visibility_m(env)
		check(v >= LA_MIN_V, "LA %s (%s/%s): visibility %.0f m >= %.0f m (fog density %.5f)" % [
			tod.clock_text(), tod.preset_a, tod.preset_b, v, LA_MIN_V, env.fog_density])
	var golden := _env_at(w, 18.6)
	check(tod.env_preset == "golden_hour", "18:36 shows the golden-hour preset (%s)" % tod.env_preset)
	var c := golden.fog_light_color
	check(c.s <= LA_FOG_MAX_SAT, "LA golden-hour fog is warm, not orange soup: saturation %.2f <= %.2f (%s)" % [c.s, LA_FOG_MAX_SAT, str(c)])
	var dry := visibility_m(_env_at(w, 12.0))
	var wet := visibility_m(_env_at(w, 12.0, 2.6))       # Weather: weather_fog = 1 + 1.6 * intensity
	check(wet < dry * 0.6 and wet >= RAIN_MIN_V, "rain thickens the fog but the street stays readable: %.0f m wet vs %.0f m dry" % [wet, dry])
	tod.weather_fog = 1.0
	w.queue_free()
	await seconds(0.5)
	var ny := await _city("res://Scenes/World/NY_World.tscn")
	var tny := ny.get_node("TimeOfDay") as TimeOfDay
	for h in [10.0, 13.0, 16.0]:
		var env := _env_at(ny, h)
		var v := visibility_m(env)
		check(v >= NY_MIN_V, "NY %s (%s): visibility %.0f m >= %.0f m (fog density %.5f)" % [tny.clock_text(), tny.env_preset, v, NY_MIN_V, env.fog_density])
	ny.queue_free()
	await seconds(0.5)
	WorldLayout.set_city("LA")
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)
