extends SceneTree
## T-AUD-04 - spoken lines.
##   * every line of the 16 stations, the jobs and the street has a clip that loads, of a length that fits its text
##   * the voice starts with the subtitle, on the VO bus; the subtitle outlives it; lines never overlap; the clock of
##     a timed objective waits; music is ducked; pause holds the speech; the settings have a volume for it
##   * skipping a line starts the next voice, leaving the scene (real keys, LA world) is silent at once
##   * remarks on the street are 3D, stay with the speaker and never talk into a line of the story
##   * without a file the dialogue runs exactly on the clock of the data
##   * voice and subtitle end with their reason: owner gone, job failed, WASTED, scene change, title; and a retry
##     speaks the talk once, on its own clock
## Negative controls: UW_VO_SABOTAGE = mute | overlap | deaf | short | lost | stay | leftover
const HZ := 60
const SLOWEST := 4.0                   ## letters a second: below = silence inside, above = cut off
const FASTEST := 24.0

var failures: PackedStringArray = []
var vo: VoiceOver
var director: AudioDirector

func check(cond: bool, msg: String) -> void:
	print("[GPTEST][PASS] " if cond else "[GPTEST][FAIL] ", msg)
	if not cond:
		failures.append(msg)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	print("[GPTEST] == spoken lines (T-AUD-04)")
	await ticks(3)
	director = AudioDirector.instance
	vo = VoiceOver.instance
	check(director != null and vo != null, "the director has a voice")
	if vo == null:
		quit(1)
		return
	_clips()
	_mix()
	await _conversation()
	await _failed_and_gone()
	await _silent_lines()
	await _street()
	await _scene()
	print("[GPTEST] RESULT: %s" % ("PASS" if failures.is_empty() else "FAIL (%d)" % failures.size()))
	quit(0 if failures.is_empty() else 1)

# --- the clips ---------------------------------------------------------------------

func _judge(what: String, lines: Array) -> void:
	var missing := []
	var odd := []
	var shortest := 99.0
	var longest := 0.0
	for l: Array in lines:
		var e := VoiceOver.clip(l[0], l[1])
		var stream := load(e.path) as AudioStream if not e.is_empty() else null
		if stream == null:
			missing.append("%s: %s" % l)
			continue
		var s := stream.get_length()
		var pace := String(l[1]).length() / s
		shortest = minf(shortest, s)
		longest = maxf(longest, s)
		# one or two words are said slowly; the pace says something from a dozen letters on
		if s < 0.3 or absf(s - float(e.seconds)) > 0.1 or pace > FASTEST or (pace < SLOWEST and String(l[1]).length() > 12) or s > 14.0:
			odd.append("%s %.2f s (%.1f letters/s)" % [l[1], s, pace])
	check(not lines.is_empty() and missing.is_empty(), "%s: %d of %d lines have a clip %s" % [what, lines.size() - missing.size(), lines.size(), str(missing.slice(0, 5))])
	check(odd.is_empty() and shortest < 90.0, "%s: %.2f to %.2f s, each fits its text %s" % [what, shortest, longest, str(odd)])

func _story(city: String) -> Array:
	var out := []
	for m: Dictionary in StoryMissions.load_chain(city):
		if String(m.get("type", "")) == "level":
			for o: ObjectiveData in (load("res://Data/Missions/M01_DeadDrop.tres") as MissionData).objectives:
				for l: Dictionary in o.subtitles:
					out.append([l.speaker, l.text])
		for o: Dictionary in m.get("objectives", []):
			for l: Array in o.get("subtitles", []):
				out.append([l[1], l[2]])
	return out

func _clips() -> void:
	print("[GPTEST] == clips")
	var la := _story("LA")
	var ny := _story("NY")
	check(la.size() >= 18 and ny.size() >= 55, "the stations speak %d + %d lines" % [la.size(), ny.size()])
	_judge("Los Angeles", la)
	_judge("New York", ny)
	var jobs := [["Runner", "Over here! Get them away from me!"]]
	var offers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SideJobManager.NEIGHBORHOOD))
	# who says what: rosa_job.gd, garage_job.gd, dealer_job.gd, SideJobManager.complete()
	var opens := {"garage": "Mechanic", "recover": "Dealer", "rescue": "Dealer", "consignment": "Dealer"}
	var ends := {"rescue": "Runner", "garage": "Mechanic", "defend": "Tía Rosa", "tail": "Jason"}
	var said := {"half": "Tía Rosa", "spotted": "Jason", "drop": "Jason", "found": "Jason", "gift": "Tía Rosa", "sold": "Marco"}
	for city: String in ["LA", "NY"]:
		for j: Dictionary in offers[city]:
			if j.has("line"):
				jobs.append([opens.get(j.type, "Tía Rosa"), j.line])
			if j.has("finish"):
				jobs.append([ends.get(j.type, "Dealer"), j.finish])
			for key: String in said:
				if j.has(key):
					jobs.append([said[key], j[key]])
	_judge("jobs", jobs)
	var street := []
	var barks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BarkSystem.DATA))
	var voices := {}
	for body: String in VoiceOver._bodies:
		voices[VoiceOver._bodies[body]] = true
	for context: String in barks:
		if not barks[context] is Array:
			continue
		for text: String in barks[context]:
			for who: String in ([context.get_slice(":", 0)] if context.contains(":") else voices.keys()):
				street.append([who, text])
	_judge("street", street)
	var dumb := []
	for body: String in (JSON.parse_string(FileAccess.get_file_as_string("res://Data/World/ped_looks.json")) as Dictionary).bodies:
		if not VoiceOver._bodies.has(body):
			dumb.append(body)
	check(dumb.is_empty() and voices.size() >= 2, "every passer-by has one of %d street voices %s" % [voices.size(), str(dumb)])

func _mix() -> void:
	print("[GPTEST] == mix")
	var music := AudioServer.get_bus_index("Music")
	var ducks := 0
	for i in AudioServer.get_bus_effect_count(music):
		var fx := AudioServer.get_bus_effect(music, i) as AudioEffectCompressor
		ducks += int(fx != null and fx.sidechain == &"VO" and fx.threshold <= -24.0 and fx.ratio >= 3.0)
	check(ducks == 1, "speech pushes the music down, once (%d)" % ducks)
	var bus := AudioServer.get_bus_index("VO")
	var was: float = UWSettings.values.voice
	UWSettings.values.voice = 50.0
	UWSettings.apply(self)
	check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.5)) < 0.1, "the voice slider moves the VO bus (%.1f dB)" % AudioServer.get_bus_volume_db(bus))
	UWSettings.values.voice = was
	UWSettings.apply(self)

# --- a mission speaks --------------------------------------------------------------

func _mission(objectives: Array, m: MissionManager = null) -> MissionManager:
	var level := Node3D.new()
	root.add_child(level)
	var data := MissionData.new()
	data.id = "VO_Test"
	var list: Array[ObjectiveData] = []
	for o: Array in objectives:
		var obj := ObjectiveData.new()
		obj.auto_seconds = o[0]
		var lines: Array[Dictionary] = []
		for l: Array in o[1]:
			lines.append({"seconds": l[0], "speaker": l[1], "text": l[2]})
		obj.subtitles = lines
		list.append(obj)
	data.objectives = list
	if m == null:
		m = MissionManager.new()
	m.mission = data
	m.save_slot = ""
	level.add_child(m)
	return m

const TALK := [[3.5, "Buyer", "Sam's new guy. On time, even. Here - count it if you want."],
	[3.0, "Jason", "I trust Sam. Sam trusts you. That's the arrangement."]]
const LONG := [[1.0, "Sam", "Here it's just hot. The car's yours. Your place is in East Hollow. Rest up - work starts tomorrow."]]
const END := [600.0, []]

func _conversation() -> void:
	print("[GPTEST] == voice and subtitle")
	var hud := WorldHUD.new()
	root.add_child(hud)
	await ticks(2)
	var m := _mission([[4.0, TALK], [1.0, LONG], END])
	var shown := []                       # [text, first tick, ticks on screen, ticks spoken, voice there in the same tick]
	var at := [0]
	m.subtitle.connect(func(_s: String, text: String) -> void:
		if text != "":
			shown.append([text, at[0], 0, 0, vo.speaking()]))
	m.subtitle.connect(hud.show_subtitle)
	var most := 0
	vo.overlaps = 0
	m.start()
	check(vo.speaking() and vo._voices[0].player is AudioStreamPlayer and vo._voices[0].player.bus == &"VO", "the first line has its voice in the frame it appears, 2D, on the VO bus")
	var blank := 0
	for i in 40 * HZ:
		at[0] = i
		await physics_frame
		most = maxi(most, vo._voices.size())
		if m.current_index >= 2 and m._subtitle_left <= 0.0:
			break
		if m._subtitle_left > 0.0 and not shown.is_empty():
			shown[-1][2] += 1
			shown[-1][3] += int(vo.speaking())
			blank += int(hud._sub_t <= 0.0)
	check(shown.size() == 3 and shown.all(func(s): return s[4]), "three lines, each starts with its voice")
	var cut := []
	for s: Array in shown:
		var who: String = {TALK[0][2]: "Buyer", TALK[1][2]: "Jason"}.get(s[0], "Sam")
		var clip := float((VoiceOver._table.get(who + "|" + s[0], {}) as Dictionary).get("seconds", 0.0))
		if float(s[2]) / HZ < clip + VoiceOver.PAD - 0.1 or float(s[3]) / HZ < clip - 0.1:
			cut.append("%s: %.2f s shown, %.2f s spoken of %.2f" % [s[0].left(20), float(s[2]) / HZ, float(s[3]) / HZ, clip])
	check(cut.is_empty(), "every subtitle outlives its voice %s" % str(cut))
	# both clocks count the same seconds, so at the end of the pad one may be a tick ahead
	check(blank <= shown.size(), "the world HUD shows the line as long as it is spoken (%d ticks without)" % blank)
	check(most == 1 and vo.overlaps == 0, "one voice at a time (%d at once, %d overlaps)" % [most, vo.overlaps])
	check(not vo.speaking(), "and silence afterwards")
	m.get_parent().free()

	print("[GPTEST] == skipping")
	m = _mission([[7.0, TALK], END])
	m.start()
	await ticks(20)
	var first := vo.now
	m.skip_lines()
	check(first != "" and vo.now != first and vo._voices.size() == 1, "on to the next line: the old voice is gone, the next speaks (%s, then %s)" % [first, vo.now])
	await ticks(10)
	m.skip_lines(true)
	check(not vo.speaking() and first != "", "leaving the conversation: silent in the same frame")
	m.get_parent().free()

	print("[GPTEST] == pause")
	vo.line("Sam", LONG[0][2])
	await ticks(5)
	var left := vo.time_left()
	paused = true
	await ticks(60)
	check(left > 1.0 and is_equal_approx(vo.time_left(), left) and not vo.can_process() and not vo._voices[0].player.can_process(), "the pause menu holds the speech (%.2f s left, then %.2f)" % [left, vo.time_left()])
	paused = false
	await ticks(30)
	check(vo.time_left() < left - 0.4, "and it goes on afterwards")
	vo.stop(true)
	hud.queue_free()

func _failed_and_gone() -> void:
	print("[GPTEST] == a mission that ends")
	var m := _mission([[9.0, LONG], END])
	m.start()
	await ticks(10)
	var spoke := vo.speaking()
	m.fail("test")
	check(spoke and not vo.speaking(), "a failed mission stops talking")
	m.get_parent().free()
	m = _mission([[9.0, LONG], END])
	m.start()
	await ticks(10)
	spoke = vo.speaking()
	m.get_parent().free()
	check(spoke and not vo.speaking(), "a mission that is taken away takes its voice along")
	var owner := Node.new()
	root.add_child(owner)
	vo.line("Sam", LONG[0][2], owner)
	spoke = vo.speaking()
	owner.free()
	check(spoke and not vo.speaking(), "so does everybody else who speaks and leaves the tree")
	vo.stop(true)
	for ny: bool in [false, true]:
		await _retry(ny)

## The failed try leaves nothing behind: after Retry the talk runs once, as long as the first time.
func _retry(ny: bool) -> void:
	var who := "New York" if ny else "Dead Drop"
	var m := _mission([[7.0, TALK], END], (load("res://Scripts/mission/ny_story_manager.gd") as GDScript).new() if ny else null)
	var jason := Node3D.new()              # the New York manager keeps his place and his ride
	jason.add_to_group(MissionManager.PLAYER_GROUP)
	m.get_parent().add_child(jason)
	var said := []
	m.subtitle.connect(func(_s: String, t: String) -> void: said.append(t))
	m.ask_after_fail = true
	m.start()
	var clock := m._auto_left
	await ticks(20)
	m.fail("test")
	check(said.back() == "" and m._subtitle_queue.is_empty() and m._subtitle_left <= 0.0 and m._auto_left <= 0.0, "%s: the failure takes subtitle, open lines and clock away" % who)
	for again: String in ["Retry", "a restart in the middle of the talk"]:
		await ticks(30)
		said.clear()
		m.restart_from_checkpoint()
		var restarted := m._auto_left
		var n := 0
		while m.current_index == 0 and n < 60 * HZ:
			if again == "Retry" and n == 40:
				break
			n += 1
			await physics_frame
		var lines := said.filter(func(t): return t != "")
		var all: Array = [TALK[0][2]] if again == "Retry" else [TALK[0][2], TALK[1][2]]
		check(absf(restarted - clock) < 0.01 and lines == all, "%s, %s: the talk from its start, %.2f s like the first time (%.2f) %s" % [who, again, restarted, clock, str(lines.map(func(t): return t.left(14)))])
		if again != "Retry":
			check(absf(float(n) / HZ - clock) < 0.1, "%s: and the step ends on that clock (%.2f s)" % [who, float(n) / HZ])
	m.get_parent().free()

func _silent_lines() -> void:
	print("[GPTEST] == a line nobody has spoken yet")
	var m := _mission([[2.0, [[1.0, "Jason", "This line is not in the game."], [1.0, "Nobody", "Neither is this one."]]], END])
	var texts := []
	m.subtitle.connect(func(_s: String, t: String) -> void: texts.append(t))
	m.start()
	check(not vo.speaking() and VoiceOver.hold("Jason", "This line is not in the game.") == 0.0, "no clip, no voice, no wait")
	var n := 0
	while m.current_index == 0 and n < 10 * HZ:
		n += 1
		await physics_frame
	check(texts.size() >= 2 and absi(n - 2 * HZ) <= 3, "both lines shown on the clock of the data (%.2f s of 2.00)" % (float(n) / HZ))
	m.get_parent().free()
	# in the table, but the file is not on this disk
	var gone := {"id": "gone", "speaker": "Jason", "text": "gone", "file": "x", "path": "res://Assets/Audio/VO/none.ogg", "seconds": 9.0}
	VoiceOver._table["Jason|gone"] = gone
	check(VoiceOver.hold("Jason", "gone") == 0.0 and vo.line("Jason", "gone") == 0.0, "a file that is missing blocks nothing")
	VoiceOver._table.erase("Jason|gone")

func _street() -> void:
	print("[GPTEST] == remarks")
	vo.stop(true)
	var who := (load("res://Assets/Characters/SK_NPC_Civ_Sweater_F/SK_NPC_Civ_Sweater_F.glb") as PackedScene).instantiate() as Node3D
	root.add_child(who)
	who.global_position = Vector3(4, 0, 0)
	check(VoiceOver.voice_of(who) == "street_f", "a woman has a woman's voice (%s)" % VoiceOver.voice_of(who))
	var s := vo.remark(who, VoiceOver.voice_of(who), "Rent went up again. Again.")
	var player: Node = vo._voices[0].player if vo.speaking() else null
	check(s > 0.3 and player is AudioStreamPlayer3D and player.bus == &"VO", "a remark is 3D, on the VO bus (%.2f s)" % s)
	who.global_position = Vector3(9, 0, 0)
	await ticks(2)
	check(player != null and player.global_position.distance_to(Vector3(9, VoiceOver.MOUTH, 0)) < 0.01, "and stays with the speaker")
	check(vo.remark(who, "street_f", "Hey.") == 0.0, "nobody talks into it")
	vo.line("Sam", "Go look. Quietly.")
	check(vo._voices.size() == 1 and vo.story, "a line of the story takes the word")
	check(vo.remark(who, "street_f", "Hey.") == 0.0, "the street keeps quiet meanwhile")
	await ticks(4 * HZ)
	check(vo.remark(who, "street_f", "Hey.") > 0.0, "afterwards the street talks again")
	who.free()
	await ticks(2)
	check(vo.speaking(), "a speaker who is gone breaks nothing")
	vo.stop(true)

# --- the first conversation of the game, with the keys of the player ---------------

func _scene() -> void:
	print("[GPTEST] == Sam at the hangar")
	var w := (load("res://Scenes/World/LA_World.tscn") as PackedScene).instantiate() as WorldRoot
	w.save_slot = ""
	root.add_child(w)
	await ticks(10)
	var st := w.get_node("Story") as StoryMissions
	await _over(w)
	w.player.global_position = st.marker.global_position + Vector3(0, 0.3, 0)
	for i in 400:
		await physics_frame
		if st.manager != null and st.manager.state == MissionManager.State.RUNNING:
			break
	w.player.global_position = (st.set_root.get_node("Sam") as Node3D).global_position + Vector3(1.8, 0.3, 0.6)
	for i in 600:
		await physics_frame
		if is_instance_valid(st.director):
			break
	check(is_instance_valid(st.director) and vo.now == "M00_Arrival.1.0", "Sam says hello (%s)" % vo.now)
	await ticks(HZ)
	Input.action_press("interact")
	await ticks(4)
	Input.action_release("interact")
	await ticks(3)
	check(vo.now == "M00_Arrival.1.1" and vo._voices.size() == 1, "a tap: Jason answers (%s)" % vo.now)
	var talk := FaceTalk.of(w.player)
	check(talk != null and absf(talk._length - VoiceOver.seconds("Jason", "Hot. Loud. Paid.")) < 0.01, "his mouth moves as long as he speaks")
	Input.action_press("interact")
	var quiet := -1
	for i in 2 * HZ:
		await physics_frame
		if st.manager.current_index > 1:
			quiet = int(not vo.speaking())
			break
	Input.action_release("interact")
	check(quiet == 1, "holding the key leaves the scene and the voice stops with it")
	print("[GPTEST] == jobs and barks in the city")
	var jobs := w.get_node("SideJobs") as SideJobManager
	var barks := w.get_node("Barks") as BarkSystem
	jobs.subtitle("Tía Rosa", "They want half the register, every Friday. I told them no. Today is Friday.")
	check(vo.now == "rosa_01.line" and (w.get_node("WorldHUD") as WorldHUD).subtitle_label.text.begins_with("Tía Rosa: They want"), "a job line is shown and spoken (%s)" % vo.now)
	barks.say_line("Jason", "rain")
	check(vo.now == "rosa_01.line", "Jason does not talk into it")
	vo.stop(true)
	barks.say_line("Jason", "rain")
	check(vo.now.begins_with("bark.Jason.rain.") and vo._voices[0].player is AudioStreamPlayer3D, "then his own remark comes from where he stands (%s)" % vo.now)
	vo.stop(true)
	var sam := st.set_root.get_node_or_null("Sam") as Node3D if is_instance_valid(st.set_root) else null
	if sam != null:
		w.player.global_position = sam.global_position + Vector3(2, 0.3, 0)
		await ticks(2)
		vo.stop(true)
		WorldMarker.quiet = false
		barks.say(sam, "greet")
		check(vo.now.begins_with("bark.greet.") and vo.now.ends_with("street_m"), "a man on the street speaks with a man's voice (%s)" % vo.now)
	print("[GPTEST] == the world goes")
	vo.stop(true)
	barks.say_line("Jason", "rain")
	var spoke := vo.speaking()
	w.queue_free()
	await ticks(3)
	check(spoke and not vo.speaking(), "a remark on the street does not outlive the world")
	vo.stop(true)
	vo.line("Sam", LONG[0][2])
	spoke = vo.speaking()
	check(LoadingScreen.travel(self, CampaignSlots.M01_SCENE, "") == OK and spoke and not vo.speaking(), "the way to the title or to another scene is silent from its first frame")
	await ticks(5)
	vo.stop(true)

const ROSA := "They want half the register, every Friday. I told them no. Today is Friday."

## A side job that fails, and Jason's death, in the running city.
func _over(w: WorldRoot) -> void:
	print("[GPTEST] == a job that fails, and WASTED")
	var jobs := w.get_node("SideJobs") as SideJobManager
	var hud := w.get_node("WorldHUD") as WorldHUD
	var respawn := w.get_node("Respawn") as RespawnSystem
	var errand := {"id": "vo_errand", "title": "Errand", "cooldown": 0.0}
	check(jobs.accept_encounter(errand, 60.0, w.player.global_position + Vector3(40, 0, 0), "Go."), "an errand is running")
	jobs.subtitle("Tía Rosa", ROSA)
	var spoke := vo.now == "rosa_01.line" and hud.subtitle_label.text.contains(ROSA)
	jobs.fail("test")
	check(spoke and vo.now != "rosa_01.line" and not hud.subtitle_label.text.contains(ROSA), "a failed job stops talking, on screen too (%s, %s)" % [vo.now, hud.subtitle_label.text])
	vo.stop(true)
	hud.show_subtitle("", "")
	jobs.cooldown.clear()
	check(jobs.accept_encounter(errand, 60.0, w.player.global_position + Vector3(40, 0, 0), "Go."), "the errand again")
	jobs.subtitle("Tía Rosa", ROSA)
	await ticks(20)
	spoke = vo.speaking()
	var hit := DamageInfo.new()
	hit.amount = 9999.0
	hit.base_damage = 9999.0
	w.player.health.apply_damage(hit)
	for i in 10:
		await physics_frame
		if respawn.busy:
			break
	await physics_frame
	var loud := 0
	var written := 0
	var n := 0
	while respawn.busy and n < 20 * HZ:
		n += 1
		loud += int(vo.speaking())
		written += int(hud.subtitle_label.text != "")
		await physics_frame
	check(spoke and n > HZ and loud == 0 and written == 0 and not jobs.is_active(), "WASTED: nobody talks over it and no line stands under it (%d ticks, %d spoken, %d written)" % [n, loud, written])
	check(not w.player.is_dead() and not respawn.busy, "and he is back on his feet")
	vo.stop(true)
	jobs.cooldown.clear()
