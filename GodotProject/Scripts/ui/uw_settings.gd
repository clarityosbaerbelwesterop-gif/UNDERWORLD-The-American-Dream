# UNDERWORLD - player settings (T-OW-01 / M7 P0, T-UI-02 accessibility pass).
# Stored in settings.cfg next to the saves (user://, or UW_SAVE_DIR in tests), applied on boot and
# on every change, live:
#   audio      master / music / effects / ambience / voice (0-100 %, per mixer bus)
#   camera     mouse sensitivity, pad look sensitivity 1-10 (4 = 3 rad/s = 172 deg/s), invert Y, FOV
#   controls   hold or toggle for aim and sprint; every gameplay action rebindable for keyboard/mouse
#              and pad separately - a binding taken from another action SWAPS (never two on one key)
#   display    show HUD (off = nothing drawn, also no subtitles / notices; key H), minimap,
#              subtitles on/off, size, background; graphics quality and independent 3D resolution
# Negative control: UW_SETTINGS_SABOTAGE=1 (debug builds) -> nothing is applied.
# T-PERF-05: UW_RENDER_SCALE_SABOTAGE=native ignores reduced 3D resolution in debug builds.
class_name UWSettings
extends RefCounted

const FILE := "settings.cfg"
const GROUP := "uw_settings_listeners"      ## nodes with _on_settings_applied() re-read the values
const LOCALE_GROUP := "uw_locale_listeners"  ## menu nodes re-read translated labels on language changes
const PANELS := "uw_settings_panels"
const LANGUAGES := ["en", "de"]
const DEFAULTS := {
	"master": 100.0, "music": 80.0, "effects": 100.0, "ambience": 85.0, "voice": 100.0,
	"mouse_sens": 1.0, "pad_sens": 4.0, "invert_y": false, "aim_help": 1, "hit_kick": true, "fov": 70.0, "quality": 2, "render_scale": 100,
	"language": "en",
	"frame_times": false,
	"aim_toggle": false, "sprint_toggle": false,
	"hud": true, "minimap": true, "minimap_rotate": true, "subtitles": true, "subtitle_size": 1, "subtitle_bg": 60.0,
}
const SUBTITLE_PX := [22, 30, 40]
const RENDER_SCALES := {100: "scale_native", 85: "scale_85", 75: "scale_75", 67: "scale_67"}
const BUS_GROUPS := {"master": ["Master"], "music": ["Music"], "effects": ["SFX", "Weapons", "Vehicles", "Foley", "UI"],
	"ambience": ["Ambience"], "voice": ["VO"]}
## UI strings for the currently scoped menu/options pass. Gameplay story text is not covered here.
const TEXT_EN := {
	"fail_title": "MISSION FAILED", "fail_retry": "Retry from checkpoint", "fail_quit": "Quit mission",
	"fail_hint_keys": "[Arrow keys] Select   •   [Enter] Confirm", "fail_hint_pad": "[D-pad] Select   •   [A] Confirm",
	"fail_jason_died": "You died.", "fail_sedan_destroyed": "The car you need is wrecked.", "fail_mission_vehicle_wrecked": "The car you need is wrecked.",
	"fail_package_destroyed": "The load was destroyed.", "fail_package_left_behind": "You left the load behind.", "fail_cargo_left_behind": "You left the load behind.",
	"fail_cargo_vehicle_lost": "The car with the load is wrecked.", "fail_car_rolled_over": "The car you need has rolled over.", "fail_cargo_car_rolled_over": "The car with the load has rolled over.", "fail_take_the_cash_in_the_getaway_car": "The cash has to leave in the getaway car.",
	"fail_plane_destroyed": "The plane is wrecked.", "fail_progress_could_not_be_saved_check_storage": "Your progress could not be saved. Check your storage.",
	"fail_gone": "%s is gone.", "who_buyer": "The buyer", "who_contact": "The contact", "who_landlord": "The landlord", "who_lieutenant": "The lieutenant",
	"who_crew_a": "Your crew", "who_patron": "The boss", "who_partner": "Your partner",
	"mission_left": "Mission left. Go back to its red sign to try again.",
	"wasted_why": "You died. The hospital patches you up.", "busted_why": "You were arrested. Bail gets you out.",
	"fail_busted": "You were arrested.", "police_order": "Police: stand still, or they come after you.",
	"menu_story": "Story", "menu_dead_drop": "Dead Drop  ·  Single mission", "menu_settings": "Settings", "menu_quit": "Quit",
	"menu_credits": "Credits", "intro_presents": "PRESENTS", "credits_wardrobe": "Clothes and hair of the characters", "credits_changed": "All of it recoloured, simplified and refitted for this game.",
	"credits_music": "Orchestra recordings in the score", "credits_free": "Made with", "credits_libraries": "Libraries inside the engine",
	"menu_back": "Back", "slot_unreadable": "Unreadable save  ·  File protected", "slot_new_story": "New story  ·  Arrival",
	"slot_continue": "Continue  ·  %s  ·  $%d", "slot_dead_drop": "Dead Drop  ·  Checkpoint", "city_new_york": "New York", "city_los_angeles": "Los Angeles",
	"open_save_error": "Could not open this save. %s", "pause_title": "PAUSED", "pause_resume": "Resume", "pause_save": "Save",
	"pause_settings": "Settings", "pause_main_menu": "Main Menu", "pause_quit": "Quit", "save_ok": "Game saved.",
	"save_failed": "Save failed. Your previous file was kept.",
	"retry_save": "Retry save", "reward_pending": "Could not save the reward.\nCheck your storage and try again before leaving.",
	"section_display": "Display", "section_audio": "Audio", "section_camera": "Camera", "section_controls": "Controls",
	"show_hud": "Show HUD (off = nothing on screen, key H)", "minimap": "Minimap", "minimap_rotate": "Minimap turns with the camera (off = north up)",
	"subtitles": "Subtitles", "subtitle_size": "Subtitle size", "subtitle_small": "Small", "subtitle_medium": "Medium", "subtitle_large": "Large",
	"subtitle_background": "Subtitle background (%)", "fov": "Field of view", "graphics": "Graphics", "render_scale": "3D resolution",
	"scale_native": "Native (100%)", "scale_85": "85%", "scale_75": "75%", "scale_67": "67%",
	"performance_note": "Lowering 3D resolution can reduce GPU load. Menus and the HUD stay at full resolution.",
	"frame_times": "Show frame times on HUD (average / peak)",
	"frame_sample": "Frame: %.1f ms   ·   Peak: %.1f ms",
	"frame_unavailable": "Frame times unavailable",
	"audio_master": "Master (%)", "audio_music": "Music (%)", "audio_effects": "Effects (%)", "audio_ambience": "Ambience (%)", "audio_voice": "Voice (%)",
	"mouse_sensitivity": "Mouse sensitivity", "pad_sensitivity": "Pad look sensitivity (1-10)", "invert_y": "Invert look Y",
	"aim_help": "Aim help (controller only)", "aim_help_off": "Off", "aim_help_standard": "Standard", "hit_kick": "Camera moves when you are hit",
	"aim_toggle": "Aim: toggle instead of hold", "sprint_toggle": "Sprint: toggle instead of hold",
	"language": "Language", "language_english": "English", "language_german": "Deutsch",
	"binding_action": "Action", "binding_keyboard": "Keyboard / mouse", "binding_pad": "Controller",
	"restore_defaults": "Restore default settings and bindings",
	"action_move_forward": "Move forward", "action_move_back": "Move back", "action_move_left": "Move left", "action_move_right": "Move right",
	"action_sprint": "Sprint", "action_walk": "Walk", "action_crouch": "Crouch", "action_jump": "Jump", "action_aim": "Aim", "action_fire": "Fire",
	"action_reload": "Reload", "action_interact": "Interact", "action_enter_vehicle": "Enter / exit vehicle", "action_shoulder_swap": "Swap shoulder",
	"action_weapon_next": "Next weapon", "action_weapon_prev": "Previous weapon", "action_weapon_slot_1": "Weapon slot 1 (melee)",
	"action_weapon_slot_2": "Weapon slot 2 (pistol)", "action_weapon_slot_3": "Weapon slot 3 (SMG)", "action_weapon_slot_4": "Weapon slot 4 (shotgun)",
	"action_weapon_slot_5": "Weapon slot 5 (rifle)", "action_weapon_slot_6": "Weapon slot 6 (sniper)", "action_weapon_slot_7": "Weapon slot 7 (thrown)",
	"action_vehicle_accelerate": "Accelerate", "action_vehicle_brake": "Brake / reverse", "action_vehicle_handbrake": "Handbrake",
	"action_radio_next": "Next radio station", "action_radio_prev": "Previous radio station", "action_city_map": "City map",
	"radio_off": "Radio off", "map_title": "CITY MAP", "map_set": "Set route", "map_clear": "Clear route", "map_close": "Close", "map_zoom": "Zoom",
	"map_you": "You", "map_goal": "Objective", "map_way": "Your route", "map_story": "Story", "map_job": "Job", "map_shop": "Open shop",
	"map_hospital": "Hospital", "map_police": "Police", "map_safe": "Your car", "map_centre": "Back to me", "map_move": "Move",
	"map_arrived": "You have arrived.", "story_over_job": "Starts the mission, drops the job", "story_get_out": "Get out to start the mission",
	"story_next": "Next: %s  •  red sign on the map  [%s]",
	"cargo_crate": "the crate", "cargo_gold": "the gold", "cargo_bag": "the bag",
	"guide_find": "Carry %s to the marked vehicle.", "guide_none": "Find a vehicle for %s.",
	"guide_load": "Load %s and get in.  [%s]", "guide_on_foot": "This has to arrive in a vehicle. Bring %s to the marked one.",
	"guide_board": "Get back in. %s is loaded.",
	"action_toggle_hud": "Show / hide HUD",
	"quality_low": "Low", "quality_medium": "Medium", "quality_high": "High",
	"pad_a": "A", "pad_b": "B", "pad_x": "X", "pad_y": "Y", "pad_back": "Back", "pad_start": "Start",
	"pad_l3": "L3", "pad_r3": "R3", "pad_lb": "LB", "pad_rb": "RB", "pad_up": "D-pad up", "pad_down": "D-pad down",
	"pad_left": "D-pad left", "pad_right": "D-pad right", "pad_button": "Button %d", "pad_left_stick": "Left stick",
	"pad_right_stick": "Right stick", "pad_lt": "LT", "pad_rt": "RT",
	"mouse_left": "Mouse left", "mouse_right": "Mouse right", "mouse_middle": "Mouse middle", "wheel_up": "Wheel up", "wheel_down": "Wheel down",
	"direction_up": "up", "direction_down": "down", "direction_left": "left", "direction_right": "right",
	"mouse_button": "Mouse %d", "bind_pad": "Press button (Start cancels)", "bind_key": "Press key (Esc cancels)",
}
const TEXT_DE := {
	"fail_title": "MISSION GESCHEITERT", "fail_retry": "Ab Kontrollpunkt weiter", "fail_quit": "Mission abbrechen",
	"fail_hint_keys": "[Pfeiltasten] Auswählen   •   [Eingabe] Bestätigen", "fail_hint_pad": "[Steuerkreuz] Auswählen   •   [A] Bestätigen",
	"fail_jason_died": "Du bist gestorben.", "fail_sedan_destroyed": "Das Auto, das du brauchst, ist Schrott.", "fail_mission_vehicle_wrecked": "Das Auto, das du brauchst, ist Schrott.",
	"fail_package_destroyed": "Die Ladung wurde zerstört.", "fail_package_left_behind": "Du hast die Ladung zurückgelassen.", "fail_cargo_left_behind": "Du hast die Ladung zurückgelassen.",
	"fail_cargo_vehicle_lost": "Das Auto mit der Ladung ist Schrott.", "fail_car_rolled_over": "Das Auto, das du brauchst, hat sich überschlagen.", "fail_cargo_car_rolled_over": "Das Auto mit der Ladung hat sich überschlagen.", "fail_take_the_cash_in_the_getaway_car": "Das Geld muss im Fluchtwagen weg.",
	"fail_plane_destroyed": "Das Flugzeug ist Schrott.", "fail_progress_could_not_be_saved_check_storage": "Dein Fortschritt konnte nicht gespeichert werden. Prüfe den Speicher.",
	"fail_gone": "%s ist weg.", "who_buyer": "Der Käufer", "who_contact": "Der Kontaktmann", "who_landlord": "Der Vermieter", "who_lieutenant": "Der Leutnant",
	"who_crew_a": "Deine Crew", "who_patron": "Der Boss", "who_partner": "Deine Partnerin",
	"mission_left": "Mission abgebrochen. Geh zum roten Zeichen zurück, um es noch einmal zu versuchen.",
	"wasted_why": "Du bist gestorben. Das Krankenhaus flickt dich zusammen.", "busted_why": "Du wurdest verhaftet. Die Kaution holt dich raus.",
	"fail_busted": "Du wurdest verhaftet.", "police_order": "Polizei: Bleib stehen, sonst jagen sie dich.",
	"menu_story": "Geschichte", "menu_dead_drop": "Dead Drop  ·  Einzeleinsatz", "menu_settings": "Einstellungen", "menu_quit": "Beenden",
	"menu_credits": "Mitwirkende", "intro_presents": "PRÄSENTIERT", "credits_wardrobe": "Kleidung und Haare der Figuren", "credits_changed": "Alles für dieses Spiel umgefärbt, vereinfacht und angepasst.",
	"credits_music": "Orchesteraufnahmen in der Filmmusik", "credits_free": "Entstanden mit", "credits_libraries": "Bibliotheken in der Engine",
	"menu_back": "Zurück", "slot_unreadable": "Spielstand unlesbar  ·  Datei geschützt", "slot_new_story": "Neue Geschichte  ·  Ankunft",
	"slot_continue": "Fortsetzen  ·  %s  ·  $%d", "slot_dead_drop": "Dead Drop  ·  Kontrollpunkt", "city_new_york": "New York", "city_los_angeles": "Los Angeles",
	"open_save_error": "Spielstand konnte nicht geöffnet werden. %s", "pause_title": "PAUSE", "pause_resume": "Fortsetzen", "pause_save": "Speichern",
	"pause_settings": "Einstellungen", "pause_main_menu": "Hauptmenü", "pause_quit": "Beenden", "save_ok": "Spiel gespeichert.",
	"save_failed": "Speichern fehlgeschlagen. Der vorige Spielstand blieb erhalten.",
	"retry_save": "Erneut speichern", "reward_pending": "Belohnung konnte nicht gespeichert werden.\nPrüfe den Speicher und versuche es vor dem Verlassen erneut.",
	"section_display": "Anzeige", "section_audio": "Audio", "section_camera": "Kamera", "section_controls": "Steuerung",
	"show_hud": "HUD anzeigen (aus = keine Anzeige, Taste H)", "minimap": "Minikarte", "minimap_rotate": "Minikarte dreht mit der Kamera (aus = Norden oben)",
	"subtitles": "Untertitel", "subtitle_size": "Untertitelgröße", "subtitle_small": "Klein", "subtitle_medium": "Mittel", "subtitle_large": "Groß",
	"subtitle_background": "Untertitelhintergrund (%)", "fov": "Sichtfeld", "graphics": "Grafik", "render_scale": "3D-Auflösung",
	"scale_native": "Nativ (100%)", "scale_85": "85%", "scale_75": "75%", "scale_67": "67%",
	"performance_note": "Eine niedrigere 3D-Auflösung kann die Grafikkarte entlasten. Menüs und HUD bleiben in voller Auflösung.",
	"frame_times": "Bildzeiten im HUD anzeigen (Mittelwert / Spitze)",
	"frame_sample": "Bild: %.1f ms   ·   Spitze: %.1f ms",
	"frame_unavailable": "Bildzeiten nicht verfügbar",
	"audio_master": "Gesamtlautstärke (%)", "audio_music": "Musik (%)", "audio_effects": "Effekte (%)", "audio_ambience": "Umgebung (%)", "audio_voice": "Stimmen (%)",
	"mouse_sensitivity": "Mausempfindlichkeit", "pad_sensitivity": "Kameraempfindlichkeit (Controller, 1–10)", "invert_y": "Kamerasteuerung Y umkehren",
	"aim_help": "Zielhilfe (nur Controller)", "aim_help_off": "Aus", "aim_help_standard": "Standard", "hit_kick": "Kamera bewegt sich, wenn du getroffen wirst",
	"aim_toggle": "Zielen: umschalten statt halten", "sprint_toggle": "Sprint: umschalten statt halten",
	"language": "Sprache", "language_english": "English", "language_german": "Deutsch",
	"binding_action": "Aktion", "binding_keyboard": "Tastatur / Maus", "binding_pad": "Controller",
	"restore_defaults": "Standardeinstellungen und Tastenbelegung wiederherstellen",
	"action_move_forward": "Vorwärts gehen", "action_move_back": "Rückwärts gehen", "action_move_left": "Nach links gehen", "action_move_right": "Nach rechts gehen",
	"action_sprint": "Sprinten", "action_walk": "Gehen", "action_crouch": "Ducken", "action_jump": "Springen", "action_aim": "Zielen", "action_fire": "Feuern",
	"action_reload": "Nachladen", "action_interact": "Interagieren", "action_enter_vehicle": "Ein- / Aussteigen", "action_shoulder_swap": "Schulter wechseln",
	"action_weapon_next": "Nächste Waffe", "action_weapon_prev": "Vorherige Waffe", "action_weapon_slot_1": "Waffenplatz 1 (Nahkampf)",
	"action_weapon_slot_2": "Waffenplatz 2 (Pistole)", "action_weapon_slot_3": "Waffenplatz 3 (MP)", "action_weapon_slot_4": "Waffenplatz 4 (Schrotflinte)",
	"action_weapon_slot_5": "Waffenplatz 5 (Gewehr)", "action_weapon_slot_6": "Waffenplatz 6 (Präzisionsgewehr)", "action_weapon_slot_7": "Waffenplatz 7 (Wurfwaffe)",
	"action_vehicle_accelerate": "Beschleunigen", "action_vehicle_brake": "Bremsen / rückwärts", "action_vehicle_handbrake": "Handbremse",
	"action_radio_next": "Nächster Radiosender", "action_radio_prev": "Voriger Radiosender", "action_city_map": "Stadtkarte",
	"radio_off": "Radio aus", "map_title": "STADTKARTE", "map_set": "Route setzen", "map_clear": "Route löschen", "map_close": "Schließen", "map_zoom": "Zoom",
	"map_you": "Du", "map_goal": "Ziel", "map_way": "Deine Route", "map_story": "Geschichte", "map_job": "Auftrag", "map_shop": "Offener Laden",
	"map_hospital": "Krankenhaus", "map_police": "Polizei", "map_safe": "Dein Auto", "map_centre": "Zu mir", "map_move": "Bewegen",
	"map_arrived": "Du bist am Ziel.", "story_over_job": "Startet die Mission, bricht den Auftrag ab", "story_get_out": "Steig aus, um die Mission zu starten",
	"story_next": "Als Nächstes: %s  •  rotes Zeichen auf der Karte  [%s]",
	"cargo_crate": "die Kiste", "cargo_gold": "das Gold", "cargo_bag": "die Tasche",
	"guide_find": "Trag %s zum markierten Fahrzeug.", "guide_none": "Such ein Fahrzeug für %s.",
	"guide_load": "Lade %s ein und steig ein.  [%s]", "guide_on_foot": "Das muss mit einem Fahrzeug ankommen. Bring %s zum markierten.",
	"guide_board": "Steig wieder ein. %s ist geladen.",
	"action_toggle_hud": "HUD anzeigen / ausblenden",
	"quality_low": "Niedrig", "quality_medium": "Mittel", "quality_high": "Hoch",
	"pad_a": "A", "pad_b": "B", "pad_x": "X", "pad_y": "Y", "pad_back": "Zurück", "pad_start": "Start",
	"pad_l3": "L3", "pad_r3": "R3", "pad_lb": "LB", "pad_rb": "RB", "pad_up": "Steuerkreuz hoch", "pad_down": "Steuerkreuz runter",
	"pad_left": "Steuerkreuz links", "pad_right": "Steuerkreuz rechts", "pad_button": "Taste %d", "pad_left_stick": "Linker Stick",
	"pad_right_stick": "Rechter Stick", "pad_lt": "LT", "pad_rt": "RT",
	"mouse_left": "Maustaste links", "mouse_right": "Maustaste rechts", "mouse_middle": "Maustaste Mitte", "wheel_up": "Mausrad hoch", "wheel_down": "Mausrad runter",
	"direction_up": "hoch", "direction_down": "runter", "direction_left": "links", "direction_right": "rechts",
	"mouse_button": "Maustaste %d", "bind_pad": "Taste drücken (Start bricht ab)", "bind_key": "Taste drücken (Esc bricht ab)",
}
## Rebindable actions: [action, label, context]. Conflicts (and swaps) only inside one context;
## "any" conflicts with everything. pause stays fixed (Esc / P / Start always pause).
const ACTIONS := [
	["move_forward", "Move forward", "foot"], ["move_back", "Move back", "foot"],
	["move_left", "Move left", "foot"], ["move_right", "Move right", "foot"],
	["sprint", "Sprint", "foot"], ["walk", "Walk", "foot"], ["crouch", "Crouch", "foot"],
	["jump", "Jump", "foot"], ["aim", "Aim", "foot"], ["fire", "Fire", "foot"], ["reload", "Reload", "foot"],
	["interact", "Interact", "foot"], ["enter_vehicle", "Enter / exit vehicle", "foot"],
	["shoulder_swap", "Swap shoulder", "foot"],
	["weapon_next", "Next weapon", "foot"], ["weapon_prev", "Previous weapon", "foot"],
	["weapon_slot_1", "Weapon slot 1 (melee)", "foot"], ["weapon_slot_2", "Weapon slot 2 (pistol)", "foot"],
	["weapon_slot_3", "Weapon slot 3 (SMG)", "foot"], ["weapon_slot_4", "Weapon slot 4 (shotgun)", "foot"],
	["weapon_slot_5", "Weapon slot 5 (rifle)", "foot"], ["weapon_slot_6", "Weapon slot 6 (sniper)", "foot"],
	["weapon_slot_7", "Weapon slot 7 (thrown)", "foot"],
	["vehicle_accelerate", "Accelerate", "vehicle"], ["vehicle_brake", "Brake / reverse", "vehicle"],
	["vehicle_handbrake", "Handbrake", "vehicle"], ["radio_next", "Next radio station", "vehicle"],
	["radio_prev", "Previous radio station", "vehicle"], ["city_map", "City map", "any"], ["toggle_hud", "Show / hide HUD", "any"],
]
## Pairs that share one button on purpose (TD-010: pad Y = interact AND enter vehicle).
const SHARED := [["interact", "enter_vehicle"]]

static var values := DEFAULTS.duplicate(true)
static var bind_kb := {}     ## action -> serialised event (keyboard / mouse), only overrides
static var bind_pad := {}    ## action -> serialised event (pad button / axis), only overrides
static var _defaults_kb := {}
static var _defaults_pad := {}

static func path() -> String:
	return SaveGame.save_dir().path_join(FILE)

static func sabotaged() -> bool:
	return OS.is_debug_build() and OS.get_environment("UW_SETTINGS_SABOTAGE") == "1"

# ------------------------------------------------------------------ load / save
static func load_and_apply(tree: SceneTree) -> void:
	var previous_language := language()
	_capture_defaults()
	values = DEFAULTS.duplicate(true)
	bind_kb = {}
	bind_pad = {}
	var cf := ConfigFile.new()
	if cf.load(path()) == OK:
		for k in values:
			values[k] = cf.get_value("settings", k, values[k])
		if not RENDER_SCALES.has(values["render_scale"]):
			values["render_scale"] = DEFAULTS["render_scale"]
		if not LANGUAGES.has(values["language"]):
			values["language"] = DEFAULTS["language"]
		if not values["frame_times"] is bool:
			values["frame_times"] = false
		# pre-T-UI-02 files stored one master volume in dB
		if not cf.has_section_key("settings", "master") and cf.has_section_key("settings", "volume_db"):
			values["master"] = clampf(db_to_linear(float(cf.get_value("settings", "volume_db"))) * 100.0, 0.0, 100.0)
		bind_kb = cf.get_value("bindings", "kb", {})
		bind_pad = cf.get_value("bindings", "pad", {})
	apply(tree)
	if previous_language != language():
		apply_locale(tree)
	if tree != null and tree.current_scene == null and not tree.process_frame.is_connected(_apply_late):
		tree.process_frame.connect(_apply_late.bind(tree), CONNECT_ONE_SHOT)   # boot: the scene comes after the autoload

static func _apply_late(tree: SceneTree) -> void:
	apply(tree)

static func save() -> void:
	var cf := ConfigFile.new()
	for k in values:
		cf.set_value("settings", k, values[k])
	cf.set_value("bindings", "kb", bind_kb)
	cf.set_value("bindings", "pad", bind_pad)
	DirAccess.make_dir_recursive_absolute(path().get_base_dir())
	cf.save(path())

static func reset_to_defaults(tree: SceneTree) -> void:
	var previous_language := language()
	values = DEFAULTS.duplicate(true)
	bind_kb = {}
	bind_pad = {}
	apply(tree)
	if previous_language != language():
		apply_locale(tree)
	save()

# ------------------------------------------------------------------ apply (live)
static func apply(tree: SceneTree) -> void:
	if sabotaged():
		return
	apply_audio()
	apply_bindings()
	if tree == null:
		return
	for rig in tree.root.find_children("*", "CameraRig", true, false):
		apply_to_rig(rig as CameraRig)
	var q := _quality()
	tree.root.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	tree.root.use_taa = q >= 2
	_apply_render_scale(tree.root)
	for we in tree.root.find_children("*", "WorldEnvironment", true, false):
		apply_environment((we as WorldEnvironment).environment)
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][q], true)
	tree.call_group(GROUP, "_on_settings_applied")

## Only menu text follows this preference. The debug control leaves the German UI in English.
static func language() -> String:
	if OS.is_debug_build() and OS.get_environment("UW_UI_LOCALE_SABOTAGE") == "english":
		return "en"
	return "de" if values.get("language", "en") == "de" else "en"

static func text(key: String) -> String:
	var english: String = TEXT_EN.get(key, key)
	return str((TEXT_DE if language() == "de" else TEXT_EN).get(key, english))

static func set_language(code: String, tree: SceneTree = null) -> void:
	if code not in LANGUAGES or code == values["language"]:
		return
	values["language"] = code
	apply_locale(tree)
	save()

static func apply_locale(tree: SceneTree) -> void:
	if tree == null:
		return
	tree.call_group(LOCALE_GROUP, "_on_locale_changed")
	for panel in tree.get_nodes_in_group(PANELS):
		(panel.get_node("Back") as Button).text = text("menu_back")
		refresh(panel.get_node("Scroll/List"))

## Scale the 3D pass only. Spatial FSR keeps the preset's own AA and the HUD's full-size canvas.
static func _apply_render_scale(view: Viewport) -> void:
	var percent: int = values["render_scale"]
	if OS.is_debug_build() and OS.get_environment("UW_RENDER_SCALE_SABOTAGE") == "native":
		percent = 100
	var fsr := percent < 100 and RenderingServer.get_current_rendering_method() != "gl_compatibility"
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if fsr else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = percent / 100.0

static func _quality() -> int:
	# T-LOOK-05 negative control: ignore the menu and force the most expensive tier.
	if OS.is_debug_build() and OS.get_environment("UW_QUALITY_SABOTAGE") == "high":
		return 2
	return clampi(int(values["quality"]), 0, 2)    # Low, Medium, High

## Also called when a level loads or TimeOfDay switches to a new or cached preset.
static func apply_environment(env: Environment) -> void:
	if env == null or sabotaged():
		return
	var q := _quality()
	env.ssao_enabled = q >= 1
	env.ssil_enabled = q >= 2
	env.ssr_enabled = q >= 2
	if not env.has_meta(&"uw_sdfgi"):
		env.set_meta(&"uw_sdfgi", env.sdfgi_enabled)     # the scene's choice, so High brings it back
	env.sdfgi_enabled = bool(env.get_meta(&"uw_sdfgi")) and q >= 2
	env.glow_enabled = q >= 1

static func apply_audio() -> void:
	if sabotaged():
		return
	for k in BUS_GROUPS:
		var db := linear_to_db(maxf(float(values[k]) / 100.0, 0.0001))
		for b in BUS_GROUPS[k]:
			var i := AudioServer.get_bus_index(b)
			if i != -1:
				AudioServer.set_bus_volume_db(i, db)
				AudioServer.set_bus_mute(i, float(values[k]) <= 0.0)

## The rig owns its camera's FOV (it blends explore <-> aim every frame), so the setting goes to the
## rig, never straight to Camera3D.fov - that was overwritten on the next frame (the slider did nothing).
static func apply_to_rig(rig: CameraRig) -> void:
	if rig == null or sabotaged():
		return
	rig.mouse_sensitivity = 0.0025 * float(values["mouse_sens"])
	rig.stick_look_speed = 0.75 * float(values["pad_sens"])
	rig.invert_y = bool(values["invert_y"])
	rig.aim_help.on = int(values["aim_help"]) > 0
	rig.hit_kick = bool(values["hit_kick"])
	rig.fov = float(values["fov"])
	rig.aim_fov = maxf(float(values["fov"]) - 15.0, 35.0)

## Vehicle chase cameras keep their tuned FOV curve and shift it by the player's FOV choice.
static func fov_offset() -> float:
	return 0.0 if sabotaged() else float(values.get("fov", 70.0)) - 70.0

# ------------------------------------------------------------------ subtitles (both HUDs)
static func subtitles_on() -> bool:
	return bool(values.get("hud", true)) and bool(values.get("subtitles", true))

## Reading time: 1.2 s + 14 characters a second, at least 2.5 s, at most 8 s.
static func subtitle_seconds(text: String) -> float:
	return clampf(1.2 + text.length() / 14.0, 2.5, 8.0)

## Writes a subtitle line; an empty line hides the label so its dark band is not drawn on its own.
static func set_subtitle(l: Label, text: String) -> void:
	if l == null:
		return
	l.text = text
	l.visible = text != ""
	fit_subtitle(l)

## T-UI-03: the dark band hugs its line (text + margins + outline), at most HudLayout.SUB_MAX_W
## wide; a longer line wraps inside that width. The label sits in a container with
## SIZE_SHRINK_CENTER, so its minimum width is its width.
static func fit_subtitle(l: Label) -> void:
	if l == null or l.text == "":
		return
	if HudLayout.sabotage("scale"):
		l.custom_minimum_size.x = HudLayout.SUB_MAX_W
		return
	var font := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	var w := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else HudLayout.SUB_MAX_W
	var sb := l.get_theme_stylebox("normal")
	if sb != null:
		w += sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)
	w += 2.0 * l.get_theme_constant("outline_size") + 4.0       # outline both sides + rounding slack
	l.custom_minimum_size.x = minf(ceilf(w), HudLayout.sub_w)

## Size (Small / Medium / Large) and a dark band behind the line (0-100 % opacity).
static func style_subtitle(l: Label) -> void:
	if l == null:
		return
	l.add_theme_font_size_override("font_size", SUBTITLE_PX[clampi(int(values.get("subtitle_size", 1)), 0, 2)])
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, clampf(float(values.get("subtitle_bg", 60.0)) / 100.0, 0.0, 1.0))
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	l.add_theme_stylebox_override("normal", sb)
	fit_subtitle(l)          # a new size changes the band's width

# ------------------------------------------------------------------ bindings
static func _is_pad(e: InputEvent) -> bool:
	return e is InputEventJoypadButton or e is InputEventJoypadMotion

static func _capture_defaults() -> void:
	if not _defaults_kb.is_empty() or not _defaults_pad.is_empty():
		return
	for a in ACTIONS:
		var act: String = a[0]
		if not InputMap.has_action(act):
			continue
		for e in InputMap.action_get_events(act):
			if _is_pad(e):
				if not _defaults_pad.has(act):
					_defaults_pad[act] = to_dict(e)
			elif not _defaults_kb.has(act):
				_defaults_kb[act] = to_dict(e)

static func current(action: String, pad: bool) -> Dictionary:
	_capture_defaults()
	var over := bind_pad if pad else bind_kb
	var defs := _defaults_pad if pad else _defaults_kb
	return over.get(action, defs.get(action, {}))

static func apply_bindings() -> void:
	_capture_defaults()
	for a in ACTIONS:
		var act: String = a[0]
		if not InputMap.has_action(act):
			continue
		for pad in [false, true]:
			var want := current(act, pad)
			for e in InputMap.action_get_events(act):
				if _is_pad(e) == pad:
					InputMap.action_erase_event(act, e)
			if not want.is_empty():
				InputMap.action_add_event(act, from_dict(want))

static func _context(action: String) -> String:
	for a in ACTIONS:
		if a[0] == action:
			return a[2]
	return ""

static func _shares(a: String, b: String) -> bool:
	for p in SHARED:
		if (p[0] == a and p[1] == b) or (p[0] == b and p[1] == a):
			return true
	return false

## Binds `action` to `ev` (keyboard/mouse or pad by the event's type). Every other action of the same
## context that held `ev` gets `action`'s previous binding - a swap, never an unbound action.
## Returns the actions that were swapped.
static func rebind(action: String, ev: InputEvent, tree: SceneTree = null) -> Array:
	var pad := _is_pad(ev)
	var want := to_dict(ev)
	var old := current(action, pad)
	var over := bind_pad if pad else bind_kb
	var swapped: Array = []
	var ctx := _context(action)
	for a in ACTIONS:
		var other: String = a[0]
		if other == action or (pad and _shares(other, action)):
			continue
		if ctx != "any" and a[2] != "any" and a[2] != ctx:
			continue
		if same(current(other, pad), want):
			over[other] = old
			swapped.append(other)
	over[action] = want
	if pad: # TD-010: only the pad shares a use button. Keyboard E and F are independent.
		for p in SHARED:
			if p.has(action):
				over[p[1] if p[0] == action else p[0]] = want
	if not sabotaged():
		apply_bindings()
	save()
	if tree != null:
		tree.call_group(GROUP, "_on_settings_applied")
	return swapped

static func same(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or a.get("t") != b.get("t"):
		return false
	if str(a["t"]) == "axis":
		return int(a["axis"]) == int(b["axis"]) and signf(float(a["v"])) == signf(float(b["v"]))
	return int(a["c"]) == int(b["c"])

static func to_dict(e: InputEvent) -> Dictionary:
	if e is InputEventKey:
		var k := e as InputEventKey
		return {"t": "key", "c": int(k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode)}
	if e is InputEventMouseButton:
		return {"t": "mouse", "c": int((e as InputEventMouseButton).button_index)}
	if e is InputEventJoypadButton:
		return {"t": "btn", "c": int((e as InputEventJoypadButton).button_index)}
	if e is InputEventJoypadMotion:
		var m := e as InputEventJoypadMotion
		return {"t": "axis", "axis": int(m.axis), "v": 1.0 if m.axis_value > 0.0 else -1.0}
	return {}

static func from_dict(d: Dictionary) -> InputEvent:
	match str(d.get("t", "")):
		"key":
			var k := InputEventKey.new()
			k.device = -1
			k.physical_keycode = int(d["c"]) as Key
			return k
		"mouse":
			var m := InputEventMouseButton.new()
			m.device = -1
			m.button_index = int(d["c"]) as MouseButton
			return m
		"btn":
			var b := InputEventJoypadButton.new()
			b.device = -1
			b.button_index = int(d["c"]) as JoyButton
			return b
		"axis":
			var j := InputEventJoypadMotion.new()
			j.device = -1
			j.axis = int(d["axis"]) as JoyAxis
			j.axis_value = float(d["v"])
			return j
	return null

const PAD_NAMES := {0: "pad_a", 1: "pad_b", 2: "pad_x", 3: "pad_y", 4: "pad_back", 6: "pad_start", 7: "pad_l3", 8: "pad_r3",
	9: "pad_lb", 10: "pad_rb", 11: "pad_up", 12: "pad_down", 13: "pad_left", 14: "pad_right"}
const MOUSE_NAMES := {1: "mouse_left", 2: "mouse_right", 3: "mouse_middle", 4: "wheel_up", 5: "wheel_down"}
static func label_of(d: Dictionary) -> String:
	match str(d.get("t", "")):
		"key":
			return OS.get_keycode_string(int(d["c"]) as Key)
		"mouse":
			var code := int(d["c"])
			return text(MOUSE_NAMES[code]) if MOUSE_NAMES.has(code) else text("mouse_button") % code
		"btn":
			var code := int(d["c"])
			return text(PAD_NAMES[code]) if PAD_NAMES.has(code) else text("pad_button") % code
		"axis":
			var pos := float(d["v"]) > 0.0
			var axis := int(d["axis"])
			if axis >= 4:
				return text("pad_lt" if axis == 4 else "pad_rt")
			var direction := "direction_right" if pos else "direction_left"
			if axis % 2 == 1:
				direction = "direction_down" if pos else "direction_up"
			return text("pad_left_stick" if axis < 2 else "pad_right_stick") + " " + text(direction)
	return "-"

# ------------------------------------------------------------------ UI
## Settings view for the pause and main menu: Back button + a scrolling list that a pad can walk
## completely (focus follows; sliders, checks, option buttons and rebind buttons are all focusable).
static func build_panel(on_back: Callable = Callable()) -> VBoxContainer:
	var outer := VBoxContainer.new()
	outer.name = "Settings"
	outer.add_to_group(PANELS)
	outer.add_theme_constant_override("separation", 8)
	var back := Button.new()
	back.name = "Back"
	back.text = text("menu_back")
	back.custom_minimum_size = Vector2(0, 40)
	if on_back.is_valid():
		back.pressed.connect(on_back)
	outer.add_child(back)
	var sc := ScrollContainer.new()
	sc.name = "Scroll"
	sc.follow_focus = true
	sc.custom_minimum_size = Vector2(540, 520)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var v := VBoxContainer.new()
	v.name = "List"
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	var apply_now := func():
		apply(outer.get_tree())
		save()
	_locale_option(v)
	_section(v, "section_display")
	_check(v, "show_hud", "hud", apply_now)
	_check(v, "frame_times", "frame_times", func():
		# No need to traverse the world or reset the shadow atlas for a HUD label.
		outer.get_tree().call_group(GROUP, "_on_settings_applied")
		save())
	_check(v, "minimap", "minimap", apply_now)
	_check(v, "minimap_rotate", "minimap_rotate", apply_now)
	_check(v, "subtitles", "subtitles", apply_now)
	_option(v, "subtitle_size", "subtitle_size", {0: "subtitle_small", 1: "subtitle_medium", 2: "subtitle_large"}, apply_now)
	_slider(v, "subtitle_background", "subtitle_bg", 0.0, 100.0, 5.0, apply_now)
	_slider(v, "fov", "fov", 55.0, 100.0, 1.0, apply_now)
	_option(v, "graphics", "quality", {0: "quality_low", 1: "quality_medium", 2: "quality_high"}, apply_now)
	_option(v, "render_scale", "render_scale", RENDER_SCALES, apply_now)
	var perf_note := Label.new()
	perf_note.name = "PerformanceNote"
	perf_note.text = text("performance_note")
	perf_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perf_note.set_meta("uw_locale_key", "performance_note")
	perf_note.add_theme_font_size_override("font_size", 15)
	v.add_child(perf_note)
	_section(v, "section_audio")
	for s in [["audio_master", "master"], ["audio_music", "music"], ["audio_effects", "effects"], ["audio_ambience", "ambience"], ["audio_voice", "voice"]]:
		_slider(v, s[0], s[1], 0.0, 100.0, 5.0, apply_now)
	_section(v, "section_camera")
	_slider(v, "mouse_sensitivity", "mouse_sens", 0.2, 3.0, 0.05, apply_now)
	_slider(v, "pad_sensitivity", "pad_sens", 1.0, 10.0, 1.0, apply_now)
	_check(v, "invert_y", "invert_y", apply_now)
	_option(v, "aim_help", "aim_help", {0: "aim_help_off", 1: "aim_help_standard"}, apply_now)
	_check(v, "hit_kick", "hit_kick", apply_now)
	_section(v, "section_controls")
	_check(v, "aim_toggle", "aim_toggle", apply_now)
	_check(v, "sprint_toggle", "sprint_toggle", apply_now)
	var cap := RebindCapture.new()
	cap.name = "RebindCapture"
	cap.list = v
	outer.add_child(cap)
	var head := HBoxContainer.new()
	for t in [["binding_action", 190], ["binding_keyboard", 160], ["binding_pad", 160]]:
		var l := Label.new()
		l.text = text(t[0])
		l.set_meta("uw_locale_key", t[0])
		l.custom_minimum_size = Vector2(t[1], 0)
		head.add_child(l)
	v.add_child(head)
	for a in ACTIONS:
		if not InputMap.has_action(a[0]):
			continue
		var row := HBoxContainer.new()
		row.name = "Bind_" + str(a[0])
		var l := Label.new()
		l.text = text("action_" + str(a[0]))
		l.set_meta("uw_locale_key", "action_" + str(a[0]))
		l.custom_minimum_size = Vector2(190, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		for pad in [false, true]:
			var b := Button.new()
			b.name = "Pad" if pad else "Kb"
			b.custom_minimum_size = Vector2(160, 34)
			b.text = label_of(current(a[0], pad))
			var act: String = a[0]
			var is_pad: bool = pad
			b.pressed.connect(func(): cap.begin(act, is_pad, b))
			row.add_child(b)
		v.add_child(row)
	var reset := Button.new()
	reset.name = "ResetDefaults"
	reset.text = text("restore_defaults")
	reset.set_meta("uw_locale_key", "restore_defaults")
	reset.custom_minimum_size = Vector2(0, 38)
	reset.pressed.connect(func():
		reset_to_defaults(outer.get_tree())
		refresh(v))
	v.add_child(reset)
	return outer

## Re-reads every widget from `values` / the bindings (after a reset or a swap).
static func refresh(list: Control) -> void:
	for n in list.find_children("*", "", true, false):
		if n.has_meta("uw_locale_key"):
			var key: String = n.get_meta("uw_locale_key")
			if n is Label:
				n.text = text(key).to_upper() if key.begins_with("section_") else text(key)
			elif n is Button:
				n.text = text(key)
		if not n.has_meta("uw_key"):
			continue
		var k: String = n.get_meta("uw_key")
		if n is HSlider:
			(n as HSlider).set_value_no_signal(float(values[k]))
			var lab := n.get_meta("uw_label", null) as Label
			if lab:
				lab.text = _slider_text(text(String(lab.get_meta("uw_text_key", ""))), float(values[k]))
		elif n is CheckButton:
			(n as CheckButton).set_pressed_no_signal(bool(values[k]))
		elif n is OptionButton:
			var option := n as OptionButton
			if k == "language":
				option.select(LANGUAGES.find(language()))
				continue
			var keys: Dictionary = option.get_meta("uw_option_text_keys")
			for i in option.item_count:
				option.set_item_text(i, text(keys[option.get_item_id(i)]))
			option.select(option.get_item_index(int(values[k])))
	for row in list.get_children():
		if String(row.name).begins_with("Bind_"):
			var act := String(row.name).trim_prefix("Bind_")
			(row.get_node("Kb") as Button).text = label_of(current(act, false))
			(row.get_node("Pad") as Button).text = label_of(current(act, true))

static func _section(v: VBoxContainer, text_key: String) -> void:
	var l := Label.new()
	l.text = UWSettings.text(text_key).to_upper()
	l.set_meta("uw_locale_key", text_key)
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color(0.98, 0.78, 0.45))
	v.add_child(l)

static func _check(v: VBoxContainer, text_key: String, key: String, done: Callable) -> void:
	var c := CheckButton.new()
	c.text = UWSettings.text(text_key)
	c.set_meta("uw_locale_key", text_key)
	c.set_meta("uw_key", key)
	c.button_pressed = bool(values[key])
	c.toggled.connect(func(on: bool):
		values[key] = on
		done.call())
	v.add_child(c)

static func _slider_text(text: String, x: float) -> String:
	return "%s   %s" % [text, str(roundi(x)) if is_equal_approx(x, roundf(x)) else "%.2f" % x]

static func _slider(v: VBoxContainer, text_key: String, key: String, lo: float, hi: float, step: float, done: Callable) -> void:
	var l := Label.new()
	l.text = _slider_text(UWSettings.text(text_key), float(values[key]))
	l.set_meta("uw_text_key", text_key)
	v.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.set_meta("uw_key", key)
	sl.value = float(values[key])
	sl.custom_minimum_size = Vector2(320, 24)
	sl.focus_mode = Control.FOCUS_ALL
	sl.set_meta("uw_label", l)
	sl.value_changed.connect(func(x: float):
		values[key] = x
		l.text = _slider_text(UWSettings.text(text_key), x)
		done.call())
	v.add_child(sl)

## Store the item's ID (e.g. 75 percent), independent of its position in the menu.
static func _option(v: VBoxContainer, text_key: String, key: String, items: Dictionary, done: Callable) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = UWSettings.text(text_key)
	l.set_meta("uw_locale_key", text_key)
	l.custom_minimum_size = Vector2(190, 0)
	h.add_child(l)
	var o := OptionButton.new()
	for id in items:
		o.add_item(UWSettings.text(String(items[id])), int(id))
	o.set_meta("uw_key", key)
	o.set_meta("uw_option_text_keys", items.duplicate(true))
	o.select(o.get_item_index(int(values[key])))
	o.item_selected.connect(func(i: int):
		values[key] = o.get_item_id(i)
		done.call())
	h.add_child(o)
	v.add_child(h)

static func _locale_option(v: VBoxContainer) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = text("language")
	l.set_meta("uw_locale_key", "language")
	l.custom_minimum_size = Vector2(190, 0)
	h.add_child(l)
	var o := OptionButton.new()
	o.name = "Language"
	o.add_item(text("language_english"), 0)
	o.add_item(text("language_german"), 1)
	o.select(LANGUAGES.find(language()))
	o.set_meta("uw_key", "language")
	o.item_selected.connect(func(index: int): set_language(LANGUAGES[index], o.get_tree()))
	h.add_child(o)
	v.add_child(h)
