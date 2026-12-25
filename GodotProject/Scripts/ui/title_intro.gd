## T-UI-06 - the opening: black, "ClarityCompassStudio presents", the title over the first shot of the city,
## then the menu. Once per start of the game, and any key, button or click goes straight to the menu.
class_name TitleIntro
extends Control

signal done

const STUDIO := "ClarityCompassStudio"      # the name on the opening card and in the credits (owner, 2026-12-25)
const CARD := [0.6, 3.6]          # seconds: the studio card comes and goes
const TITLE := [4.4, 8.2]
const LENGTH := 9.2
const PATIENCE := 24.0            # the city is not there yet: hold the black this long, then go on

static var seen := false

var clock := 0.0
var ended := false
var waiting := func() -> bool: return false
var _black: ColorRect
var _card: Label
var _title: VBoxContainer
var _held := 0.0

## Only where somebody is watching.
static func wanted() -> bool:
	return not seen and DisplayServer.get_name() != "headless"

func _ready() -> void:
	seen = true
	name = "Intro"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_black)
	_card = _text(STUDIO, 40, 6)
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var small := _text(UWSettings.text("intro_presents"), 22, 10)
	small.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	small.offset_top = 96
	_card.add_child(small)
	add_child(_card)
	_title = VBoxContainer.new()
	_title.alignment = BoxContainer.ALIGNMENT_CENTER
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.add_child(_text("UNDERWORLD", 170, -4, Color("fff1da")))
	_title.add_child(_text("THE AMERICAN DREAM", 38, 22, Color("ffac75")))
	add_child(_title)
	_show()

func _text(what: String, px: int, spacing: int, color := Color("f3e3cf")) -> Label:
	var l := Label.new()
	l.text = what
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var face := FontVariation.new()
	face.base_font = ThemeDB.fallback_font
	face.spacing_glyph = spacing
	face.variation_embolden = 1.3 if px > 100 else 0.0
	l.add_theme_font_override("font", face)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override("shadow_offset_y", 4)
	return l

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)                   # a slow frame while the city loads must not eat the opening
	if clock >= TITLE[0] - 0.4 and waiting.call() and _held < PATIENCE:
		_held += delta
		return
	clock += delta
	_show()
	if clock >= LENGTH:
		finish()

func _show() -> void:
	_card.modulate.a = _pulse(CARD, 0.7)
	_title.modulate.a = _pulse(TITLE, 0.8)
	_title.scale = Vector2.ONE * (1.0 + 0.035 * clampf((clock - TITLE[0]) / (TITLE[1] - TITLE[0]), 0.0, 1.0))
	_title.pivot_offset = size * 0.5
	_black.color.a = 1.0 - smoothstep(TITLE[0] - 0.2, TITLE[0] + 1.6, clock)

func _pulse(span: Array, soft: float) -> float:
	return smoothstep(span[0], span[0] + soft, clock) * (1.0 - smoothstep(span[1] - soft, span[1], clock))

func _input(event: InputEvent) -> void:
	if ended or (OS.is_debug_build() and OS.get_environment("UW_TITLE_SABOTAGE") == "deaf"):
		return
	if (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed():
		get_viewport().set_input_as_handled()
		finish()

func finish() -> void:
	if ended:
		return
	ended = true
	done.emit()
	var out := create_tween()
	out.tween_property(self, "modulate:a", 0.0, 0.35)
	out.tween_callback(queue_free)
