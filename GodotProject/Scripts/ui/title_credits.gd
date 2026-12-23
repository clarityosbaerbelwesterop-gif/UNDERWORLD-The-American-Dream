## T-UI-06 - the credits page of the title screen. The people whose clothes and hair the characters wear
## come from Data/credits_characters.json (CC-BY asks for their name in the game), the engine's licence
## and its libraries from the engine itself, so the page cannot fall behind what ships.
## UW_TITLE_SABOTAGE=nocredit leaves the authors out.
class_name TitleCredits
extends RefCounted

const SOURCE := "res://Data/credits_characters.json"

## author -> {"work": [...], "licences": [...]}
static func authors() -> Dictionary:
	var out := {}
	if OS.is_debug_build() and OS.get_environment("UW_TITLE_SABOTAGE") == "nocredit":
		return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	for item: Dictionary in (data as Dictionary).get("garments", []) if data is Dictionary else []:
		var who: Dictionary = out.get_or_add(item.author, {"work": [], "licences": []})
		who.work.append(String(item.title).replace("_", " "))
		if not who.licences.has(item.licence):
			who.licences.append(item.licence)
	return out

static func build_panel(on_back: Callable) -> VBoxContainer:
	var outer := VBoxContainer.new()
	outer.name = "Credits"
	outer.add_theme_constant_override("separation", 8)
	var back := Button.new()
	back.name = "Back"
	back.custom_minimum_size = Vector2(0, 40)
	back.pressed.connect(on_back)
	outer.add_child(back)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(860, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_ALL
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("0d0b12d9")
	paper.set_content_margin_all(22)
	scroll.add_theme_stylebox_override("panel", paper)
	outer.add_child(scroll)
	var page := RichTextLabel.new()
	page.name = "Page"
	page.fit_content = true
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_font_size_override("normal_font_size", 23)
	page.add_theme_color_override("default_color", Color("f3e3cf"))
	scroll.add_child(page)
	refresh(outer)
	return outer

static func refresh(panel: Control) -> void:
	(panel.get_node("Back") as Button).text = UWSettings.text("menu_back")
	var page := panel.get_node("Scroll/Page") as RichTextLabel
	page.clear()
	_head(page, "UNDERWORLD - THE AMERICAN DREAM")
	_line(page, "ClarityCompassAI")
	_head(page, UWSettings.text("credits_wardrobe"))
	var people := authors()
	for who: String in people:
		_line(page, "%s  (%s)" % [who, ", ".join(people[who].licences)])
		_small(page, ", ".join(people[who].work))
	_small(page, UWSettings.text("credits_changed"))
	_small(page, "creativecommons.org/licenses/by/3.0   ·   creativecommons.org/licenses/by/4.0   ·   makehumancommunity.org")
	_head(page, UWSettings.text("credits_music"))
	_line(page, "VSCO 2: Community Edition  (CC0-1.0)")
	_small(page, "Versilian Studios, Sam Gossner, Ivy Audio, Simon Dalzell   ·   github.com/sgossner/VSCO-2-CE")
	_head(page, UWSettings.text("credits_free"))
	_line(page, "MakeHuman, MPFB  ·  Poly Haven  ·  Blender")
	_head(page, "Godot Engine " + str(Engine.get_version_info().string).get_slice("-", 0))
	_small(page, Engine.get_license_text())
	_head(page, UWSettings.text("credits_libraries"))
	for lib: Dictionary in Engine.get_copyright_info():
		for part: Dictionary in lib.parts:
			_small(page, "%s  -  %s  -  %s" % [lib.name, part.license, "; ".join(part.copyright)])

static func _head(page: RichTextLabel, text: String) -> void:
	page.push_color(Color("ffac75"))
	page.push_font_size(26)
	page.add_text(("\n" if page.get_total_character_count() > 0 else "") + text + "\n")
	page.pop()
	page.pop()

static func _line(page: RichTextLabel, text: String) -> void:
	page.add_text(text + "\n")

static func _small(page: RichTextLabel, text: String) -> void:
	page.push_font_size(18)
	page.push_color(Color("c9b9a8"))
	page.add_text(text + "\n")
	page.pop()
	page.pop()
