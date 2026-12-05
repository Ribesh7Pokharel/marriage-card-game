class_name CardView
extends Control

# ═══════════════════════════════════════════════════════
#  CardView.gd — draws one playing card in code.
#  Face: rounded white card, rank + suit in two corners,
#  a big suit in the middle, a coloured tag for Maal.
#  Back: deep red with a gold diamond pattern.
#  Tap → `pressed` signal. Selected cards lift + glow.
#  Press and move → drag the card (works with touch too).
#  Drops onto this card are handed to `on_drop`.
# ═══════════════════════════════════════════════════════

signal pressed

const RED    := Color(0.80, 0.08, 0.12)
const BLACK  := Color(0.10, 0.10, 0.12)
const PURPLE := Color(0.45, 0.10, 0.70)
const GOLD   := Color(0.96, 0.70, 0.18)

const ROLE_COLORS := {
	CardData.Role.TIPLU:          Color(0.85, 0.20, 0.20),
	CardData.Role.JHIPLU:         Color(0.20, 0.50, 0.85),
	CardData.Role.POPLU:          Color(0.20, 0.50, 0.85),
	CardData.Role.ALTER:          Color(0.80, 0.45, 0.05),
	CardData.Role.ORDINARY_JOKER: Color(0.40, 0.40, 0.45),
	CardData.Role.WILD_JOKER:     Color(0.45, 0.10, 0.70),
}

var card       : CardData = null
var face_up    : bool  = true
var selected   : bool  = false : set = set_selected
var show_role  : bool  = false   # Show the Maal tag (only once the Tiplu is seen)
var dimmed     : bool  = false
var interactive: bool  = false
var lift       : float = 0.0     # Current lift (animated)
var headroom   : float = 0.0     # Empty space above the card so it can lift
var draggable  : bool  = false
var on_drop    : Callable         # func(target: CardView, at: Vector2, data: Dictionary)
var can_drop   : Callable         # func(target: CardView, at: Vector2, data: Dictionary) -> bool

const TAP_SLOP := 14.0            # Max finger movement that still counts as a tap
var _press_pos  := Vector2.ZERO
var _press_down := false

var _hover := false
var _font  : Font


static func make(c: CardData, size: Vector2 = Vector2(64, 92), up: bool = true) -> CardView:
	var v := CardView.new()
	v.card = c
	v.face_up = up
	v.custom_minimum_size = size
	v.size = size
	v.size_flags_vertical = Control.SIZE_SHRINK_END
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return v


func _ready() -> void:
	_font = UIKit.font()
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	if interactive:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func(): _hover = true; _animate_lift())
		mouse_exited.connect(func(): _hover = false; _animate_lift())
	lift = _target_lift()


func set_selected(v: bool) -> void:
	selected = v
	if is_inside_tree():
		_animate_lift()
	queue_redraw()


func _target_lift() -> float:
	if selected: return 18.0
	if _hover:   return 6.0
	return 0.0


func _animate_lift() -> void:
	var t := create_tween()
	t.tween_method(func(v: float): lift = v; queue_redraw(), lift, _target_lift(), 0.12)


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_down = true
			_press_pos = event.position
		elif _press_down:
			_press_down = false
			# A tap (not a drag) selects / unselects the card
			if event.position.distance_to(_press_pos) <= TAP_SLOP:
				pressed.emit()
		accept_event()


# ── DRAG & DROP ─────────────────────────────────────────
func _get_drag_data(_at: Vector2) -> Variant:
	if not draggable or card == null:
		return null
	_press_down = false
	var w := custom_minimum_size.x
	var h := custom_minimum_size.y - headroom
	var holder := Control.new()
	var ghost := CardView.make(card, Vector2(w, h) * 1.12)
	ghost.show_role = show_role
	ghost.position = -ghost.size / 2.0
	ghost.rotation = deg_to_rad(-6)
	ghost.modulate.a = 0.95
	holder.add_child(ghost)
	set_drag_preview(holder)
	modulate.a = 0.3   # Leave a faded "hole" where the card was
	return {"kind": "card", "id": card.unique_id}


func _can_drop_data(at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.get("kind") == "card"):
		return false
	if can_drop.is_valid():
		return can_drop.call(self, at, data)
	return on_drop.is_valid()


func _drop_data(at: Vector2, data: Variant) -> void:
	if on_drop.is_valid():
		on_drop.call(self, at, data)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		modulate.a = 1.0


func _draw() -> void:
	# Draw at the card's own size, even if a container stretches the control
	var w := custom_minimum_size.x if custom_minimum_size.x > 0 else size.x
	var h := (custom_minimum_size.y if custom_minimum_size.y > 0 else size.y) - headroom
	var r := Rect2(0, size.y - h - lift, w, h)
	var radius := int(max(4.0, w * 0.1))

	# Shadow
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0.35)
	shadow.set_corner_radius_all(radius)
	draw_style_box(shadow, Rect2(r.position + Vector2(2, 3 + lift * 0.3), r.size))

	if not face_up or card == null:
		_draw_back(r, radius)
		return

	# Face
	var face := StyleBoxFlat.new()
	face.bg_color = Color(1, 1, 1) if not dimmed else Color(0.78, 0.78, 0.78)
	face.set_corner_radius_all(radius)
	face.set_border_width_all(1)
	face.border_color = Color(0, 0, 0, 0.25)
	if selected:
		face.set_border_width_all(3)
		face.border_color = GOLD
		face.shadow_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.6)
		face.shadow_size = 8
	elif _hover:
		face.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.7)
		face.set_border_width_all(2)
	draw_style_box(face, r)

	if card.is_wild_joker:
		_draw_joker(r)
	else:
		_draw_face(r)

	# Maal tag
	if show_role and card.role != CardData.Role.NORMAL:
		var tag_h := h * 0.2
		var tag := StyleBoxFlat.new()
		tag.bg_color = ROLE_COLORS.get(card.role, GOLD)
		tag.corner_radius_bottom_left = radius
		tag.corner_radius_bottom_right = radius
		var tr := Rect2(r.position.x, r.end.y - tag_h, w, tag_h)
		draw_style_box(tag, tr)
		var label := card.role_label().to_upper().replace("ORD.JOKER", "JOKER").replace("WILD JOKER", "WILD")
		var fs := int(max(8, h * 0.11))
		var tw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(_font, Vector2(r.position.x + (w - tw) / 2.0, tr.position.y + tag_h * 0.75), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _suit_color() -> Color:
	return RED if card.is_red else BLACK


func _draw_face(r: Rect2) -> void:
	var col := _suit_color()
	var rank := card.rank_label()
	var suit := card.suit_symbol()
	var fs := int(r.size.y * 0.2)
	var ss := int(r.size.y * 0.17)
	var pad := r.size.x * 0.08

	# Top-left corner
	draw_string(_font, r.position + Vector2(pad, fs * 0.95), rank, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_string(_font, r.position + Vector2(pad + 1, fs * 0.95 + ss), suit, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, col)

	# Bottom-right corner (upside down)
	var br := r.end - Vector2(pad, fs * 0.25)
	draw_set_transform(br, PI, Vector2.ONE)
	draw_string(_font, Vector2(0, fs * 0.7), rank, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

	# Big centre suit (or a court letter for J / Q / K)
	var big := int(r.size.y * 0.42)
	var center := r.position + r.size / 2.0 + Vector2(r.size.x * 0.06, 0)
	var glyph := suit
	if card.rank in [CardData.Rank.JACK, CardData.Rank.QUEEN, CardData.Rank.KING]:
		# Court cards: framed letter with a suit underneath
		var frame := StyleBoxFlat.new()
		frame.bg_color = Color(col.r, col.g, col.b, 0.08)
		frame.set_border_width_all(1)
		frame.border_color = Color(col.r, col.g, col.b, 0.5)
		frame.set_corner_radius_all(3)
		var fr := Rect2(r.position + r.size * Vector2(0.3, 0.22), r.size * Vector2(0.55, 0.56))
		draw_style_box(frame, fr)
		glyph = rank
		big = int(r.size.y * 0.34)
	var gs := _font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, big)
	draw_string(_font, center - Vector2(gs.x / 2.0, -big * 0.35), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, big, col)


func _draw_joker(r: Rect2) -> void:
	# Purple frame, gold star, "JOKER" across the top
	var inner := StyleBoxFlat.new()
	inner.bg_color = Color(PURPLE.r, PURPLE.g, PURPLE.b, 0.08)
	inner.set_border_width_all(1)
	inner.border_color = Color(PURPLE.r, PURPLE.g, PURPLE.b, 0.5)
	inner.set_corner_radius_all(4)
	draw_style_box(inner, r.grow(-r.size.x * 0.09))
	var fs := int(max(7, r.size.y * 0.12))
	var tw := _font.get_string_size("JOKER", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(_font, r.position + Vector2((r.size.x - tw) / 2.0, r.size.y * 0.24), "JOKER",
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PURPLE)
	var c := r.position + Vector2(r.size.x / 2.0, r.size.y * 0.6)
	var rad := r.size.x * 0.28
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		var rr := rad if i % 2 == 0 else rad * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, GOLD)
	pts.append(pts[0])
	draw_polyline(pts, Color(PURPLE.r, PURPLE.g, PURPLE.b, 0.7), 1.2, true)


func _draw_back(r: Rect2, radius: int) -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.55, 0.07, 0.10)
	back.set_corner_radius_all(radius)
	back.set_border_width_all(int(max(2, r.size.x * 0.06)))
	back.border_color = Color(0.97, 0.95, 0.9)
	draw_style_box(back, r)
	# Gold diamond lattice
	var inset := r.grow(-r.size.x * 0.12)
	var step := r.size.x * 0.18
	var gold := Color(GOLD.r, GOLD.g, GOLD.b, 0.45)
	var y := inset.position.y
	var row := 0
	while y < inset.end.y - step * 0.3:
		var x := inset.position.x + (step * 0.5 if row % 2 == 1 else 0.0)
		while x < inset.end.x - step * 0.3:
			var c := Vector2(x + step * 0.5, y + step * 0.5)
			var d := step * 0.32
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), gold)
			x += step
		y += step * 0.8
		row += 1
	# Centre emblem
	var big := int(r.size.y * 0.25)
	var gs := _font.get_string_size("♥", HORIZONTAL_ALIGNMENT_LEFT, -1, big)
	var cc := r.position + r.size / 2.0
	var circle_r := r.size.x * 0.22
	draw_circle(cc, circle_r, Color(0.55, 0.07, 0.10))
	draw_arc(cc, circle_r, 0, TAU, 32, GOLD, 1.5)
	draw_string(_font, cc - Vector2(gs.x / 2.0, -big * 0.35), "♥", HORIZONTAL_ALIGNMENT_LEFT, -1, big, GOLD)
