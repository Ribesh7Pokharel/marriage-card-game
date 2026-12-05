class_name UIKit
extends RefCounted

# ═══════════════════════════════════════════════════════
#  UIKit.gd — the game's look in one place:
#  fonts, colours, a shared Theme, the felt background,
#  and small widget helpers used by every screen.
# ═══════════════════════════════════════════════════════

const GOLD      := Color(0.96, 0.70, 0.18)
const GOLD_DIM  := Color(0.96, 0.70, 0.18, 0.55)
const FELT      := Color(0.08, 0.36, 0.18)
const FELT_DARK := Color(0.02, 0.13, 0.07)
const MINT      := Color(0.72, 0.88, 0.76)
const INK       := Color(0.06, 0.10, 0.08, 0.82)   # Dark glass panels
const CREAM     := Color(0.98, 0.96, 0.90)

static var _font : Font = null
static var _title_font : Font = null
static var _theme : Theme = null


# Bundled fonts (DejaVu, free licence — see assets/fonts/DejaVu-LICENSE.txt).
# Browsers have no system fonts, so the web version uses these directly; on
# desktop / Android they fill in any symbol the system font lacks (♠ ♥ ♦ ♣ ★ ↻).
const FONT_REGULAR := "res://assets/fonts/DejaVuSans.ttf"
const FONT_BOLD    := "res://assets/fonts/DejaVuSans-Bold.ttf"
const FONT_TITLE   := "res://assets/fonts/DejaVuSerif-Bold.ttf"


static func _make_font(names: PackedStringArray, weight: int, bundled: String) -> Font:
	var file : Font = load(bundled)
	if OS.has_feature("web"):
		return file
	var f := SystemFont.new()
	f.font_names = names
	f.font_weight = weight
	f.fallbacks = [file]
	return f


static func font() -> Font:
	if _font == null:
		_font = _make_font(PackedStringArray(["Avenir Next", "Segoe UI", "Helvetica Neue", "Roboto", "Arial"]), 500, FONT_REGULAR)
	return _font


static var _bold_font : Font = null

static func bold_font() -> Font:
	if _bold_font == null:
		_bold_font = _make_font(PackedStringArray(["Avenir Next", "Segoe UI", "Helvetica Neue", "Roboto", "Arial"]), 700, FONT_BOLD)
	return _bold_font


static func title_font() -> Font:
	if _title_font == null:
		_title_font = _make_font(PackedStringArray(["Georgia", "Times New Roman", "Noto Serif", "Serif"]), 700, FONT_TITLE)
	return _title_font


static func _box(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, radius: int = 12,
		pad_x: float = 18, pad_y: float = 9) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.anti_aliasing = true
	return sb


# The shared Theme — apply with `control.theme = UIKit.theme()`
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 16

	# Buttons: dark glass with a gold rim, gold glow on hover
	var normal := _box(Color(0.07, 0.24, 0.13, 0.95), GOLD_DIM, 2, 22)
	normal.shadow_color = Color(0, 0, 0, 0.35)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(0, 2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.11, 0.34, 0.18, 1)
	hover.border_color = GOLD
	hover.shadow_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.35)
	hover.shadow_size = 8
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.05, 0.18, 0.10, 1)
	pressed.border_color = GOLD
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.05, 0.12, 0.08, 0.6)
	disabled.border_color = Color(1, 1, 1, 0.12)
	disabled.shadow_size = 0
	var focus := _box(Color(0, 0, 0, 0), Color(GOLD.r, GOLD.g, GOLD.b, 0.6), 1, 22)
	for cls in ["Button", "OptionButton", "CheckButton", "MenuButton"]:
		t.set_stylebox("normal", cls, normal)
		t.set_stylebox("hover", cls, hover)
		t.set_stylebox("pressed", cls, pressed)
		t.set_stylebox("disabled", cls, disabled)
		t.set_stylebox("focus", cls, focus)
		t.set_color("font_color", cls, CREAM)
		t.set_color("font_hover_color", cls, GOLD)
		t.set_color("font_pressed_color", cls, GOLD)
		t.set_color("font_focus_color", cls, CREAM)
		t.set_color("font_disabled_color", cls, Color(1, 1, 1, 0.3))
	# CheckButton looks better flat
	var flat := _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, 4, 4)
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.set_stylebox(st, "CheckButton", flat)

	# Labels
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.35))
	t.set_constant("shadow_offset_y", "Label", 1)

	# Panels: dark glass
	var glass := _box(INK, Color(1, 1, 1, 0.1), 1, 18, 24, 18)
	glass.shadow_color = Color(0, 0, 0, 0.45)
	glass.shadow_size = 14
	t.set_stylebox("panel", "PanelContainer", glass)
	t.set_stylebox("panel", "Panel", glass)

	# Text inputs
	var field := _box(Color(0, 0, 0, 0.35), Color(1, 1, 1, 0.15), 1, 10, 12, 8)
	var field_focus := field.duplicate() as StyleBoxFlat
	field_focus.border_color = GOLD
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("font_placeholder_color", "LineEdit", Color(1, 1, 1, 0.35))
	t.set_color("caret_color", "LineEdit", GOLD)

	# Dropdown menus & dialogs
	var popup := _box(Color(0.05, 0.16, 0.09, 0.98), GOLD_DIM, 1, 12, 8, 8)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.25), Color(0, 0, 0, 0), 0, 8))
	t.set_color("font_color", "PopupMenu", CREAM)
	t.set_color("font_hover_color", "PopupMenu", GOLD)
	t.set_stylebox("panel", "AcceptDialog", _box(Color(0.05, 0.16, 0.09, 0.98), GOLD_DIM, 1, 14, 16, 16))
	t.set_stylebox("embedded_border", "Window", _box(Color(0.05, 0.16, 0.09, 0.98), GOLD_DIM, 2, 14, 16, 16))
	t.set_color("title_color", "Window", GOLD)

	# Rich text (rules / scores)
	t.set_color("default_color", "RichTextLabel", CREAM)
	t.set_font("bold_font", "RichTextLabel", bold_font())

	# Scrollbars: slim gold
	var grabber := _box(GOLD_DIM, Color(0, 0, 0, 0), 0, 6, 0, 0)
	var track := _box(Color(0, 0, 0, 0.2), Color(0, 0, 0, 0), 0, 6, 4, 4)
	for cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", cls, track)
		t.set_stylebox("grabber", cls, grabber)
		t.set_stylebox("grabber_highlight", cls, _box(GOLD, Color(0, 0, 0, 0), 0, 6, 0, 0))
		t.set_stylebox("grabber_pressed", cls, _box(GOLD, Color(0, 0, 0, 0), 0, 6, 0, 0))

	_theme = t
	return t


# Felt table background with soft lighting and a vignette
const FELT_SHADER := """
shader_type canvas_item;
uniform vec4 center_color : source_color = vec4(0.10, 0.42, 0.21, 1.0);
uniform vec4 edge_color   : source_color = vec4(0.02, 0.12, 0.06, 1.0);
uniform float aspect = 1.6;
uniform float drop_glow = 0.0;   // 1 while a card is being dragged and can be thrown
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 uv = UV - vec2(0.5, 0.45);
	uv.x *= aspect;
	float d = length(uv);
	vec3 col = mix(center_color.rgb, edge_color.rgb, smoothstep(0.15, 1.05, d));
	// felt grain
	float n = hash(floor(FRAGCOORD.xy)) * 0.05 - 0.025;
	float n2 = hash(floor(FRAGCOORD.xy * 0.5) + 7.0) * 0.03 - 0.015;
	col += n + n2;
	// table outline (glows green while you can drop a card on the table)
	float ring_d = length((UV - vec2(0.5, 0.42)) / vec2(0.47, 0.36));
	float ring = abs(ring_d - 1.0);
	vec3 ring_col = mix(vec3(0.96, 0.70, 0.18), vec3(0.45, 0.95, 0.55), drop_glow);
	float ring_w = mix(0.004, 0.022, drop_glow);
	col = mix(col, ring_col, (1.0 - smoothstep(0.0, ring_w, ring)) * mix(0.18, 0.9, drop_glow));
	col += vec3(0.02, 0.11, 0.04) * drop_glow * (1.0 - smoothstep(0.9, 1.0, ring_d));
	COLOR = vec4(col, 1.0);
}
"""


static func background(parent: Node) -> ColorRect:
	var bg := ColorRect.new()
	bg.name = "Felt"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FELT_SHADER
	mat.shader = sh
	bg.material = mat
	parent.add_child(bg)
	if parent is Node:
		parent.move_child(bg, 0)
	return bg


static func button(text: String, size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


static func title(text: String, size: int = 40) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", title_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func label(text: String, size: int = 15, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func panel() -> PanelContainer:
	return PanelContainer.new()   # Styled by the theme


# Small rounded pill (status chips, phase badge…)
static func pill(text: String, bg: Color, fg: Color = CREAM, size: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(bg, Color(0, 0, 0, 0), 0, 10, 8, 2))
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", fg)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func style_box(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, radius: int = 12,
		pad_x: float = 18, pad_y: float = 9) -> StyleBoxFlat:
	return _box(bg, border, bw, radius, pad_x, pad_y)


# A full-screen scrollable text page with a title and a Back button.
static func text_page(root: Control, heading: String, bbcode: String, back_scene: String) -> void:
	root.theme = theme()
	background(root)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 140)
	margin.add_theme_constant_override("margin_right", 140)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 30)
	root.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	margin.add_child(vb)

	vb.add_child(title(heading, 44))

	var p := panel()
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(p)
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.scroll_active = true
	rtl.add_theme_font_size_override("normal_font_size", 17)
	rtl.add_theme_font_size_override("bold_font_size", 17)
	rtl.add_theme_constant_override("line_separation", 4)
	rtl.text = bbcode
	p.add_child(rtl)

	var back := button("←  Back")
	back.custom_minimum_size = Vector2(200, 0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): root.get_tree().change_scene_to_file(back_scene))
	vb.add_child(back)


# ── PHONE KEYBOARD ──────────────────────────────────────
# On phones (especially in a browser) the on-screen keyboard can leave the
# page scrolled or zoomed after it closes. Call this when typing is done.
static func after_typing() -> void:
	DisplayServer.virtual_keyboard_hide()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.marriageRefit && window.marriageRefit()", true)


# Hook every text box under `node`: Enter closes the keyboard, and leaving
# the box re-fits the screen.
static func mobile_friendly_inputs(node: Node) -> void:
	for c in node.get_children():
		var le : LineEdit = null
		if c is LineEdit:
			le = c
		elif c is SpinBox:
			le = (c as SpinBox).get_line_edit()   # The number box's hidden text field
		if le:
			le.virtual_keyboard_enabled = true
			le.text_submitted.connect(func(_t): le.release_focus(); after_typing())
			le.focus_exited.connect(after_typing)
		mobile_friendly_inputs(c)
