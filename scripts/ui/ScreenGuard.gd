extends CanvasLayer

# ═══════════════════════════════════════════════════════
#  ScreenGuard.gd  (Autoload)
#  On phones the game is played sideways. The Android app
#  locks to landscape by itself; in a phone BROWSER we can't
#  lock it, so this shows a friendly "turn your phone" card
#  whenever the screen is taller than it is wide.
# ═══════════════════════════════════════════════════════

var _overlay : Control


func _ready() -> void:
	layer = 128
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		return
	_overlay = ColorRect.new()
	(_overlay as ColorRect).color = Color(0.02, 0.12, 0.06, 0.97)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var lbl := Label.new()
	lbl.text = "↻\n\nTurn your phone sideways\nto play Marriage"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.add_theme_font_size_override("font_size", 40)
	lbl.add_theme_color_override("font_color", Color(0.96, 0.70, 0.18))
	_overlay.add_child(lbl)
	add_child(_overlay)
	get_viewport().size_changed.connect(_check)
	_check()


func _check() -> void:
	var s := get_viewport().get_visible_rect().size
	_overlay.visible = s.y > s.x
