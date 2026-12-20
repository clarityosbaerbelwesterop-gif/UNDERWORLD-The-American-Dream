## Short end cards within the NY scene. PauseMenu (layer 20) stays usable.
extends CanvasLayer

var heading: Label
var detail: Label
var _cards: Array
var _page := -1
var _duration := 0.0
var _elapsed := 0.0

func begin(cards: Array, seconds: float, skip_hint: String) -> void:
	layer = 12
	_cards = cards
	_duration = seconds / cards.size()
	var bg := ColorRect.new()
	bg.color = Color("0a0f16")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	heading = _line(bg, 46, -44, Color("e3d3b7"))
	detail = _line(bg, 24, 22, Color("dbe2e8"))
	var hint := _line(bg, 17, 0, Color("9bafc1"))
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -240
	hint.offset_right = 240
	hint.offset_top = -78
	hint.offset_bottom = -30
	hint.text = "[%s]  Return to Brooklyn" % skip_hint
	_physics_process(0)

func _line(parent: Control, size: int, y: int, color: Color) -> Label:
	var line := Label.new()
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size", size)
	line.add_theme_color_override("font_color", color)
	parent.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	line.offset_left = -520
	line.offset_right = 520
	line.offset_top = y - 36
	line.offset_bottom = y + 36
	return line

func _physics_process(delta: float) -> void:
	_elapsed += delta
	var page := mini(int(_elapsed / _duration), _cards.size() - 1)
	if page != _page:
		_page = page
		heading.text = _cards[page][0]
		detail.text = _cards[page][1]
	var t := fmod(_elapsed, _duration)
	var alpha := smoothstep(0, 0.45, minf(t, _duration - t))
	heading.modulate.a = alpha
	detail.modulate.a = alpha
