# UNDERWORLD - menu sounds (T-AUD-02): focus moves -> UI_Hover, a button press -> UI_Click, one level
# back -> UI_Back. Ids come from Data/Content/audio.json bindings.ui, played on the UI bus by the
# AudioDirector (PROCESS_MODE_ALWAYS, so they sound in the pause menu too). Wire once after a menu is
# built; widgets added later need another wire() call (already-wired ones are skipped).
class_name UISounds
extends RefCounted

static func play(kind: String) -> void:
	var a := AudioDirector.instance
	if a == null:
		return
	var fallback := {"hover": "UI_Hover", "click": "UI_Click", "back": "UI_Back"}
	a.play_2d(String(a.bindings.get("ui", {}).get(kind, fallback.get(kind, "UI_Click"))))

static func wire(root: Node) -> void:
	var nodes: Array = root.find_children("*", "Control", true, false)
	if root is Control:
		nodes.append(root)
	for n in nodes:
		var c := n as Control
		if c == null or c.has_meta(&"uw_snd"):
			continue
		c.set_meta(&"uw_snd", true)
		if c.focus_mode != Control.FOCUS_NONE:
			c.focus_entered.connect(play.bind("hover"))
		if c is BaseButton:
			c.mouse_entered.connect(play.bind("hover"))
			if String(c.name) != "Back":        # Back plays UI_Back through the menu's back()
				(c as BaseButton).pressed.connect(play.bind("click"))
