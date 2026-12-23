# UNDERWORLD - one reference canvas for every screen-space UI layer (T-UI-03, GPU-report bug 16).
#
# The project runs without a stretch mode (window/stretch belongs to the Regie), so a Control tree
# laid out in pixels kept its pixel size at every window size. At 960x540 the HUD took twice its
# share of the picture, and the 1120 px world subtitle ran across the ammo counter and the health
# bar. In addition the health bar sat on the minimap at every size.
#
# fit() gives a layer's root Control the size of a 1920x1080 reference canvas and scales it onto
# the window uniformly:
#   s = min(view.x / 1920, view.y / 1080)
# The layout is authored once, in reference pixels, and keeps its share of the screen at every
# resolution. The canvas is never smaller than 1920x1080, so nothing tuned at 1080p gets squeezed:
# a wider or taller window gets more room and the anchors spread the layout out.
# If the project ever switches to stretch mode "canvas_items", the visible rect is already the
# reference size and s = 1, so the UI is never scaled twice.
#
# The screen zones are named here once, so the combat HUD and the world HUD cannot drift into each
# other again:
#   bottom-left    minimap with the health bar docked under it (combat HUD / world HUD)
#   bottom-right   weapon name, ammo, area name (combat HUD / world HUD)
#   bottom-centre  objective line and the subtitle band, stacked, never overlapping
# Negative controls (debug builds only):
#   UW_HUD_SABOTAGE=scale   no scaling, and the subtitle band never hugs its line
#   UW_HUD_SABOTAGE=layout  the minimap goes back on top of the health bar
class_name HudLayout
extends RefCounted

const REF := Vector2(1920.0, 1080.0)
const MARGIN := 24.0                          ## screen edge to every read-out
const GAP := 10.0                             ## between two stacked blocks
const MAP := 230.0                            ## minimap edge (WorldHUD.MAP_SIZE)
const HEALTH_H := 44.0                        ## health number + bar, docked under the minimap
const MAP_BOTTOM := MARGIN + HEALTH_H + GAP   ## minimap's lower edge above the screen bottom
const RIGHT_W := 400.0                        ## bottom-right column: weapon, ammo, area name
const AREA_H := 44.0
const AMMO_H := 44.0
const WEAPON_H := 30.0
const AMMO_BOTTOM := MARGIN + AREA_H + GAP    ## ammo's lower edge above the screen bottom
const SUB_MAX_W := 1000.0                     ## widest subtitle band; shorter lines get a shorter band
const SUB_SCENE_W := 1720.0                   ## while the cinema bars are on: one line fits in the lower bar
static var sub_w := SUB_MAX_W                 ## what holds right now
const SUB_BOTTOM := 60.0                      ## bottom-centre stack's lower edge above the screen bottom

static var _sabotage := "?"


static func sabotage(mode: String) -> bool:
	if _sabotage == "?":
		_sabotage = OS.get_environment("UW_HUD_SABOTAGE").strip_edges() if OS.is_debug_build() else ""
	return _sabotage == mode


## Scale from the reference canvas to a window of size `view`.
static func factor(view: Vector2) -> float:
	if sabotage("scale"):
		return 1.0
	return maxf(minf(view.x / REF.x, view.y / REF.y), 0.05)


## Puts `root` (a Control directly under a CanvasLayer or a viewport) on the reference canvas,
## scaled onto the visible rect. Call it again when the viewport changes size.
static func fit(root: Control) -> void:
	if root == null or not root.is_inside_tree():
		return
	var view := root.get_viewport().get_visible_rect().size
	var s := factor(view)
	root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.position = Vector2.ZERO
	root.scale = Vector2(s, s)
	root.size = view / s


## The bottom-centre stack: children pile up from the bottom edge (alignment END, growing upward),
## so a two-line subtitle pushes the objective line up instead of running into it.
static func bottom_centre(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = "BottomCentre"
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_END
	v.add_theme_constant_override("separation", 6)
	v.anchor_left = 0.5
	v.anchor_right = 0.5
	v.anchor_top = 1.0
	v.anchor_bottom = 1.0
	v.offset_left = -SUB_MAX_W * 0.5
	v.offset_right = SUB_MAX_W * 0.5
	v.offset_top = -SUB_BOTTOM
	v.offset_bottom = -SUB_BOTTOM
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	parent.add_child(v)
	return v


## Anchors `c` to the bottom-left or bottom-right corner (`right`) with a box `w` x `h` whose lower
## edge is `bottom` reference pixels above the screen bottom.
static func dock_bottom(c: Control, right: bool, w: float, h: float, bottom: float) -> void:
	c.anchor_left = 1.0 if right else 0.0
	c.anchor_right = c.anchor_left
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = -MARGIN - w if right else MARGIN
	c.offset_right = -MARGIN if right else MARGIN + w
	c.offset_bottom = -bottom
	c.offset_top = -bottom - h
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Screen rectangle of a Control in its viewport's pixels (scale and canvas layer included).
static func screen_rect(c: Control) -> Rect2:
	var xf := c.get_global_transform_with_canvas()
	return Rect2(xf.origin, c.size * xf.get_scale())
