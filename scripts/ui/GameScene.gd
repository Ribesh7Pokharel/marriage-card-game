extends Node2D

# ═══════════════════════════════════════════════════════
#  GameScene.gd - Main game table controller
# ═══════════════════════════════════════════════════════

# ── NODE REFERENCES ─────────────────────────────────────
@onready var turn_label    : Label  = $UI/TopBar/TopBarHBox/TurnLabel
@onready var phase_label   : Label  = $UI/TopBar/TopBarHBox/PhaseLabel
@onready var deck_count    : Label  = $UI/TopBar/TopBarHBox/DeckCount
@onready var btn_quit      : Button = $UI/TopBar/TopBarHBox/BtnQuit

@onready var status_label  : Label  = $UI/TableCenter/StatusLabel
@onready var btn_draw_deck : Button = $UI/TableCenter/PilesRow/DeckPile/BtnDrawDeck
@onready var btn_draw_disc : Button = $UI/TableCenter/PilesRow/DiscardPile/BtnDrawDiscard
@onready var discard_label : Label  = $UI/TableCenter/PilesRow/DiscardPile/DiscardLabel
@onready var tiplu_label   : Label  = $UI/TableCenter/TipluLabel

@onready var cut_panel     : Panel  = $UI/CutPanel
@onready var btn_cut_left  : Button = $UI/CutPanel/CutVBox/HBox/BtnCutLeft
@onready var btn_cut_right : Button = $UI/CutPanel/CutVBox/HBox/BtnCutRight
@onready var cut_label     : Label  = $UI/CutPanel/CutVBox/CutLabel

@onready var hand_container : HBoxContainer = $UI/HandArea/HandScroll/HandContainer
@onready var hand_label     : Label         = $UI/HandArea/HandLabel

@onready var btn_open_sets  : Button = $UI/ActionBar/BtnOpenSets
@onready var btn_finish     : Button = $UI/ActionBar/BtnFinish
@onready var btn_discard    : Button = $UI/ActionBar/BtnDiscard
@onready var btn_hint       : Button = $UI/ActionBar/BtnHint

@onready var opponents_area : HBoxContainer = $UI/OpponentsArea

@onready var tunnela_panel  : Panel  = $UI/TunnelPanel
@onready var btn_declare_tun: Button = $UI/TunnelPanel/TunnelVBox/BtnDeclareTunnela
@onready var btn_skip_tun   : Button = $UI/TunnelPanel/TunnelVBox/BtnSkipTunnela

@onready var win_panel       : Panel         = $UI/WinPanel
@onready var win_label       : Label         = $UI/WinPanel/WinVBox/WinLabel
@onready var scores_container: VBoxContainer = $UI/WinPanel/WinVBox/ScoresContainer
@onready var btn_play_again  : Button        = $UI/WinPanel/WinVBox/BtnPlayAgain

# ── STATE ────────────────────────────────────────────────
var _selected_card_ids : Array  = []
var _cpu_players       : Array  = []
var _status_tween      : Tween  = null
var _btn_points        : Button = null
var _chat_popup        : Control = null   # Quick-chat message picker (open tables)
var _voice_btn         : Button = null    # Voice chat (friend tables, browser)
var _voice_popup       : Control = null
var _btn_menu          : Button = null
var _last_turn_seen    : int    = -1
var _ready_sent        : bool   = false

# The player's own arrangement of their hand (card ids, left → right).
# Starts sorted by suit; after that it only changes when the player drags
# cards or presses a Sort button. New cards are added on the right.
var _hand_order        : Array  = []
var _last_drawn_id     : String = ""
var _dragging          : bool   = false
var _hand_step         : float  = 60.0
var _L                 : Dictionary = {}   # Responsive layout metrics
var _felt              : ColorRect = null
var _history_saved     : bool = false
var _session_label     : RichTextLabel = null

# The oval table drawn on the felt (same numbers as UIKit's felt shader)
const TABLE_CENTER := Vector2(0.5, 0.42)
const TABLE_RADII  := Vector2(0.47, 0.36)

const MENU_SCENE := "res://scenes/screens/MainMenu.tscn"

# ══════════════════════════════════════════════════════════
#  SETUP
# ══════════════════════════════════════════════════════════
func _ready() -> void:
	_apply_style()
	_build_extra_buttons()
	_setup_touch_controls()
	_layout()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_connect_signals()
	_connect_buttons()
	_hide_all_panels()
	if GameState.is_client():
		# Online client: the host runs the game and sends us snapshots
		NetworkManager.client_scene_ready()
		if not GameState.players.is_empty():
			_on_state_synced()
		else:
			_flash_status("Connecting to the host's game...", false)
	else:
		_spawn_cpu_players()
		_start_game()

# ── LOOK & FEEL ──────────────────────────────────────────
func _apply_style() -> void:
	var th := UIKit.theme()
	for c in $UI.get_children():
		if c is Control:
			c.theme = th
	_felt = UIKit.background($UI)

	$UI/TopBar.add_theme_stylebox_override("panel",
		UIKit.style_box(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), 0, 0, 20, 8))
	turn_label.add_theme_font_size_override("font_size", 19)
	phase_label.add_theme_font_size_override("font_size", 14)
	phase_label.add_theme_stylebox_override("normal", UIKit.style_box(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 12, 12, 3))
	deck_count.add_theme_font_size_override("font_size", 14)
	deck_count.add_theme_color_override("font_color", UIKit.MINT)
	btn_quit.add_theme_font_size_override("font_size", 14)

	status_label.add_theme_font_size_override("font_size", 16)
	status_label.add_theme_stylebox_override("normal",
		UIKit.style_box(Color(0, 0, 0, 0.45), UIKit.GOLD_DIM, 1, 18, 20, 7))

	for path in ["DeckPile/DeckPileLabel", "DiscardPile/DiscardPileLabel", "TipluPile/TipluPileLabel"]:
		var l : Label = $UI/TableCenter/PilesRow.get_node(path)
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", UIKit.GOLD)
	var cap : Label = $UI/TableCenter/PilesRow/TipluPile/TipluCaption
	cap.add_theme_font_size_override("font_size", 13)
	cap.add_theme_color_override("font_color", UIKit.MINT)
	discard_label.add_theme_font_size_override("font_size", 12)
	discard_label.add_theme_color_override("font_color", Color(1, 0.75, 0.6))
	for b in [btn_draw_deck, btn_draw_disc]:
		b.add_theme_font_size_override("font_size", 14)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	hand_label.add_theme_font_size_override("font_size", 13)
	hand_label.add_theme_color_override("font_color", UIKit.MINT)

	btn_open_sets.text = "Show Sets"
	btn_finish.text    = "Finish"
	btn_discard.text   = "Throw"
	btn_hint.text      = "Hint"
	for pile in ["DeckPile", "DiscardPile", "TipluPile"]:
		($UI/TableCenter/PilesRow.get_node(pile) as VBoxContainer).alignment = BoxContainer.ALIGNMENT_BEGIN
	$UI/HandArea/HandScroll.size_flags_vertical = Control.SIZE_SHRINK_END
	$UI/HandArea.alignment = BoxContainer.ALIGNMENT_END
	for b in [btn_open_sets, btn_finish, btn_discard, btn_hint]:
		b.add_theme_font_size_override("font_size", 17)
		b.custom_minimum_size.y = 50
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	for lbl in [cut_label, $UI/TunnelPanel/TunnelVBox/TunnelaLabel]:
		lbl.add_theme_font_size_override("font_size", 18)
	win_label.add_theme_font_override("font", UIKit.title_font())
	win_label.add_theme_font_size_override("font_size", 36)
	win_label.add_theme_color_override("font_color", UIKit.GOLD)
	for b in [btn_cut_left, btn_cut_right]:
		b.add_theme_font_size_override("font_size", 15)
		b.custom_minimum_size = Vector2(150, 210)
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		# A small face-down pile drawn on the button
		for i in 3:
			var back := CardView.make(null, Vector2(84, 118), false)
			back.position = Vector2(33 + i * 2, 18 - i * 3)
			back.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			b.add_child(back)
		var pl := Label.new()
		pl.name = "PileLabel"
		pl.position = Vector2(0, 160)
		pl.size = Vector2(150, 36)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.add_theme_font_size_override("font_size", 15)
		pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pl)
		b.text = ""

	# Solid modal panels over a dimmed table
	var modal := UIKit.style_box(Color(0.03, 0.11, 0.06, 0.98), UIKit.GOLD_DIM, 2, 20, 0, 0)
	modal.shadow_color = Color(0, 0, 0, 0.6)
	modal.shadow_size = 30
	for pnl in [cut_panel, tunnela_panel, win_panel]:
		pnl.add_theme_stylebox_override("panel", modal)
		pnl.visibility_changed.connect(_update_backdrop)
	var dim := ColorRect.new()
	dim.name = "Backdrop"
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.visible = false
	$UI.add_child(dim)
	$UI.move_child(dim, cut_panel.get_index())

# ── RESPONSIVE LAYOUT ────────────────────────────────────
# Everything is placed from the screen size, so the table works on
# phones (landscape), tablets and desktop. Heights scale with the screen;
# the hand overlaps cards more when space is tight.
func _on_viewport_resized() -> void:
	_layout()
	if not GameState.players.is_empty():
		_refresh_hand()
		_refresh_floor_sets()
		_update_deck_display()
		_update_discard_display()
		_update_tiplu_label()
		_update_action_buttons()


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var ins := _safe_insets(vp)
	var h := vp.y
	var top_h   : float = 46.0
	var act_h   : float = clampf(h * 0.085, 50, 66)
	var card_h  : float = clampf(h * 0.19, 104, 170)        # visible hand-card height
	var head    : float = 24.0                               # lift room above cards
	var hand_card := Vector2(roundf(card_h * 0.7), card_h + head)
	var hand_h  : float = hand_card.y + 34                   # + header row
	var floor_h : float = clampf(h * 0.085, 54, 72)
	var opp_h   : float = clampf(h * 0.13, 84, 120)
	var pile_h  : float = clampf(h * 0.16, 92, 132)
	_L = {
		"hand_card": hand_card, "head": head,
		"pile": Vector2(roundf(pile_h * 0.71), pile_h),
		"floor_top": -(act_h + ins.b + hand_h + floor_h),
		"floor_bottom": -(act_h + ins.b + hand_h),
		"inset_l": ins.l, "inset_r": ins.r,
	}

	_place($UI/TopBar, 0, 0, 1, 0, ins.l, ins.t, -ins.r, ins.t + top_h)
	_place(opponents_area, 0, 0, 1, 0, ins.l + 8, ins.t + top_h + 6, -ins.r - 8, ins.t + top_h + 6 + opp_h)
	_place($UI/ActionBar, 0, 1, 1, 1, ins.l, -act_h - ins.b, -ins.r, -ins.b)
	_place($UI/HandArea, 0, 1, 1, 1, ins.l + 10, -act_h - ins.b - hand_h, -ins.r - 10, -act_h - ins.b)
	_place($UI/TableCenter, 0, 0, 1, 1, ins.l + 20, ins.t + top_h + opp_h + 10, -ins.r - 20, _L.floor_top)
	$UI/HandArea/HandScroll.custom_minimum_size.y = hand_card.y + 6
	for path in ["DeckPile/DeckSlot", "DiscardPile/DiscardSlot", "TipluPile/TipluSlot"]:
		($UI/TableCenter/PilesRow.get_node(path) as Control).custom_minimum_size = _L.pile
	for b in [btn_open_sets, btn_finish]:
		b.custom_minimum_size = Vector2(clampf(vp.x * 0.13, 150, 220), act_h - 12)


func _place(c: Control, al: float, at: float, ar: float, ab: float,
		ol: float, ot: float, o_r: float, ob: float) -> void:
	c.anchor_left = al; c.anchor_top = at; c.anchor_right = ar; c.anchor_bottom = ab
	c.offset_left = ol; c.offset_top = ot; c.offset_right = o_r; c.offset_bottom = ob


# Phone notches / rounded corners: keep UI inside the safe area
func _safe_insets(vp: Vector2) -> Dictionary:
	var z := {"l": 0.0, "t": 0.0, "r": 0.0, "b": 0.0}
	if not OS.has_feature("mobile"):
		return z
	var win := Vector2(DisplayServer.window_get_size())
	if win.x <= 0 or win.y <= 0:
		return z
	var safe := DisplayServer.get_display_safe_area()
	var sx := vp.x / win.x
	var sy := vp.y / win.y
	z.l = maxf(0, safe.position.x * sx)
	z.t = maxf(0, safe.position.y * sy)
	z.r = maxf(0, (win.x - safe.end.x) * sx)
	z.b = maxf(0, (win.y - safe.end.y) * sy)
	return z


func _pile_size() -> Vector2:
	return _L.get("pile", Vector2(88, 124))


# ── TOUCH CONTROLS ───────────────────────────────────────
# Tap the deck to draw. Tap the discard pile to pick it up, or — with one
# card selected — to throw it. Drag a card onto the discard pile to throw,
# or onto another card in your hand to move it there.
func _setup_touch_controls() -> void:
	var deck_slot : Control = $UI/TableCenter/PilesRow/DeckPile/DeckSlot
	var disc_slot : Control = $UI/TableCenter/PilesRow/DiscardPile/DiscardSlot
	for slot in [deck_slot, disc_slot]:
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	deck_slot.gui_input.connect(_on_deck_slot_input)
	disc_slot.gui_input.connect(_on_discard_slot_input)
	# Throwing: drop a card ANYWHERE on the oval table. A full-screen catcher
	# sits just above the felt, and everything on the table forwards drops to it.
	var zone := Control.new()
	zone.name = "TableDropZone"
	zone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	zone.mouse_filter = Control.MOUSE_FILTER_PASS
	$UI.add_child(zone)
	$UI.move_child(zone, _felt.get_index() + 1)
	for c in [zone, disc_slot, deck_slot, $UI/TableCenter, opponents_area]:
		c.set_drag_forwarding(Callable(), _can_drop_on_table, _drop_on_table)

	# Dropping on empty space in the hand moves the card to the end
	hand_container.mouse_filter = Control.MOUSE_FILTER_PASS
	hand_container.set_drag_forwarding(Callable(), _can_drop_on_hand, _drop_on_hand)

	# Cards always fit, so the hand never scrolls (scrolling fights card drags on touch)
	$UI/HandArea/HandScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	$UI/HandArea.resized.connect(_fit_hand_spacing)

	# The piles replace these buttons
	btn_draw_deck.hide()
	btn_draw_disc.hide()
	btn_discard.hide()


func _is_tap(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed


func _on_deck_slot_input(event: InputEvent) -> void:
	if not _is_tap(event):
		return
	if GameState.is_my_turn() and GameState.phase == GameState.Phase.DRAW:
		_on_draw_deck_pressed()


func _on_discard_slot_input(event: InputEvent) -> void:
	if not _is_tap(event) or not GameState.is_my_turn():
		return
	match GameState.phase:
		GameState.Phase.DRAW:
			_on_draw_discard_pressed()
		GameState.Phase.PLAY:
			if _selected_card_ids.size() == 1:
				_throw_card(_selected_card_ids[0])
			else:
				_flash_status("Drag a card here to throw it — or select one card and tap the pile.", false)


func _can_drop_on_table(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("kind") == "card" \
		and GameState.is_my_turn() and GameState.phase == GameState.Phase.PLAY \
		and _pointer_on_table()


func _drop_on_table(_at: Vector2, data: Variant) -> void:
	_throw_card(data["id"])


# Is the pointer inside the oval table (and not over your own hand)?
func _pointer_on_table() -> bool:
	var vp := get_viewport().get_visible_rect().size
	var m := get_viewport().get_mouse_position()
	if $UI/HandArea.get_global_rect().has_point(m):
		return false
	var d := (m / vp - TABLE_CENTER) / TABLE_RADII
	return d.length() <= 1.0


func _throw_card(uid: String) -> void:
	if GameState.discard_card(GameState.local_player, uid):
		_selected_card_ids.erase(uid)


func _can_drop_on_hand(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("kind") == "card" and _hand_order.has(data["id"])


func _drop_on_hand(_at: Vector2, data: Variant) -> void:
	var src : String = data["id"]
	_hand_order.erase(src)
	# Left of the first card → start, otherwise → end
	var mx : float = hand_container.get_local_mouse_position().x
	if hand_container.get_child_count() > 0 and mx < (hand_container.get_child(0) as Control).position.x:
		_hand_order.insert(0, src)
	else:
		_hand_order.append(src)
	_refresh_hand()


# Dropped onto another card in the hand: insert before or after it
func _on_card_dropped_on_card(target: CardView, _at: Vector2, data: Dictionary) -> void:
	var src : String = data["id"]
	var dst : String = target.card.unique_id
	if src == dst or not _hand_order.has(src):
		return
	# Use the pointer position directly (the drop position Godot passes can be
	# in the wrong space when the window is scaled)
	var local_x : float = target.get_local_mouse_position().x
	var visible_w : float = minf(_hand_step, target.size.x)
	var after : bool = local_x > visible_w * 0.5
	_hand_order.erase(src)
	var idx : int = _hand_order.find(dst)
	if after:
		idx += 1
	_hand_order.insert(idx, src)
	_refresh_hand()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		_dragging = true
		_update_action_buttons()
	elif what == NOTIFICATION_DRAG_END:
		_dragging = false
		_update_action_buttons()


func _sort_hand(mode: String) -> void:
	if GameState.players.is_empty():
		return
	_hand_order = _sorted_ids(GameState.get_my_hand(), mode)
	_refresh_hand()
	_flash_status("Sorted by %s — drag cards to arrange them your own way." % ("suit" if mode == "suit" else "number"), false)


const SUIT_ORDER := {
	CardData.Suit.SPADES: 0, CardData.Suit.HEARTS: 1,
	CardData.Suit.CLUBS: 2, CardData.Suit.DIAMONDS: 3, CardData.Suit.JOKER: 4,
}

func _sorted_ids(hand: Array, mode: String) -> Array:
	var cards : Array = hand.duplicate()
	cards.sort_custom(func(a: CardData, b: CardData) -> bool:
		if a.is_wild_joker != b.is_wild_joker:
			return b.is_wild_joker            # Jokers on the far right
		var sa : int = SUIT_ORDER.get(a.suit, 4)
		var sb : int = SUIT_ORDER.get(b.suit, 4)
		if mode == "rank":
			if a.rank_value != b.rank_value:
				return a.rank_value < b.rank_value
			return sa < sb
		if sa != sb:
			return sa < sb
		return a.rank_value < b.rank_value
	)
	return cards.map(func(c: CardData): return c.unique_id)


func _set_glow(slot: Control, on: bool, color: Color = UIKit.GOLD) -> void:
	var glow : Panel = slot.get_node_or_null("Glow")
	if not on:
		if glow:
			glow.queue_free()
		return
	if glow == null:
		glow = Panel.new()
		glow.name = "Glow"
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(glow)
		var tw := glow.create_tween().set_loops()
		tw.tween_property(glow, "modulate:a", 0.45, 0.6).set_trans(Tween.TRANS_SINE)
		tw.tween_property(glow, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	slot.move_child(glow, 0)
	var sb := UIKit.style_box(Color(color.r, color.g, color.b, 0.12), color, 3, 14)
	sb.shadow_color = Color(color.r, color.g, color.b, 0.55)
	sb.shadow_size = 16
	glow.add_theme_stylebox_override("panel", sb)
	glow.position = Vector2(-7, -9)
	glow.size = _pile_size() + Vector2(14, 16)


func _update_backdrop() -> void:
	var dim := $UI.get_node_or_null("Backdrop")
	if dim:
		# Tunnela panel keeps the hand visible (you select cards while it's open)
		dim.visible = cut_panel.visible or win_panel.visible

func _start_game() -> void:
	GameState.start_game(
		GameState.num_players,
		GameState.is_multiplayer,
		GameState.game_mode,
		GameState.rate_per_point
	)

func _spawn_cpu_players() -> void:
	if not GameState.is_multiplayer:
		GameState.human_seats = [GameState.local_player]
	for i in GameState.num_players:
		if not GameState.is_seat_human(i):
			_spawn_cpu(i)

func _spawn_cpu(seat: int) -> Node:
	var cpu : Node = load("res://scripts/core/CPUPlayer.gd").new()
	cpu.set("player_index", seat)
	add_child(cpu)
	_cpu_players.append(cpu)
	return cpu

# Host: a friend disconnected — a CPU plays their seat
func _on_seat_became_cpu(seat: int) -> void:
	var cpu := _spawn_cpu(seat)
	cpu.call("take_over")
	_refresh_opponents()

func _build_extra_buttons() -> void:
	# Small buttons live in the top bar so the bottom stays clear on phones
	var bar : HBoxContainer = $UI/TopBar/TopBarHBox
	_btn_points = Button.new()
	_btn_points.text = "Points"
	_btn_points.tooltip_text = "Points table and your current Maal"
	bar.add_child(_btn_points)
	_btn_points.pressed.connect(_show_points_dialog)
	btn_hint.reparent(bar)
	if OS.has_feature("web"):
		# Phone browsers: go fullscreen so the address bar doesn't eat the table
		var fs := Button.new()
		fs.text = "Fullscreen"
		fs.add_theme_font_size_override("font_size", 14)
		fs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fs.pressed.connect(func():
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN))
		bar.add_child(fs)
		bar.move_child(fs, btn_quit.get_index())
	# Quick chat — only at open tables (strangers), preset messages only
	var chat_btn := Button.new()
	chat_btn.text = "Chat"
	chat_btn.tooltip_text = "Send a quick message to the table"
	chat_btn.visible = NetworkManager.table_open and NetworkManager.is_online()
	chat_btn.pressed.connect(_toggle_chat_popup)
	bar.add_child(chat_btn)
	# Voice chat — friend tables in the browser version
	_voice_btn = Button.new()
	_voice_btn.visible = VoiceChat.available() and VoiceChat.supported()
	_voice_btn.pressed.connect(_toggle_voice_popup)
	bar.add_child(_voice_btn)
	_update_voice_button()
	for b in [btn_hint, _btn_points, chat_btn, _voice_btn]:
		b.add_theme_font_size_override("font_size", 14)
		b.custom_minimum_size = Vector2(90, 0)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.move_child(b, btn_quit.get_index())

	# Hand header: label + sort buttons
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 10)
	$UI/HandArea.add_child(header)
	$UI/HandArea.move_child(header, 0)
	hand_label.reparent(header)
	for pair in [["Sort by suit", "suit"], ["Sort by number", "rank"]]:
		var sb := Button.new()
		sb.text = pair[0]
		sb.add_theme_font_size_override("font_size", 12)
		sb.add_theme_stylebox_override("normal", UIKit.style_box(Color(0, 0, 0, 0.3), UIKit.GOLD_DIM, 1, 12, 10, 2))
		sb.add_theme_stylebox_override("hover", UIKit.style_box(Color(0, 0, 0, 0.45), UIKit.GOLD, 1, 12, 10, 2))
		sb.add_theme_stylebox_override("pressed", UIKit.style_box(Color(0, 0, 0, 0.45), UIKit.GOLD, 1, 12, 10, 2))
		sb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		sb.pressed.connect(_sort_hand.bind(pair[1]))
		header.add_child(sb)

	_btn_menu = Button.new()
	_btn_menu.text = "Main Menu"
	$UI/WinPanel/WinVBox.add_child(_btn_menu)
	_btn_menu.pressed.connect(_on_quit)

func _connect_signals() -> void:
	GameState.game_started.connect(_on_game_started)
	GameState.turn_changed.connect(_on_turn_changed)
	GameState.phase_changed.connect(_on_phase_changed)
	GameState.card_drawn.connect(_on_card_drawn)
	GameState.card_discarded.connect(_on_card_discarded)
	GameState.status_message.connect(_on_status_message)
	GameState.tunnela_declared.connect(_on_tunnela_declared)
	GameState.player_opened.connect(_on_player_opened)
	GameState.tiplu_revealed_to_player.connect(_on_tiplu_revealed)
	GameState.cut_initiated.connect(_on_cut_initiated)
	GameState.game_won.connect(_on_game_won)
	GameState.scores_calculated.connect(_on_scores_calculated)
	DeckManager.waiting_for_cut.connect(_on_waiting_for_cut)
	GameState.state_synced.connect(_on_state_synced)
	GameState.seat_became_cpu.connect(_on_seat_became_cpu)
	NetworkManager.session_changed.connect(_show_session_totals)
	NetworkManager.chat_received.connect(_show_chat_bubble)
	VoiceChat.state_changed.connect(func():
		_update_voice_button()
		_refresh_opponents())
	VoiceChat.levels_changed.connect(_update_speaking)
	NetworkManager.lobby_changed.connect(_update_play_again_button)
	# Open tables: keep the "next game in Ns" countdown ticking
	var countdown := Timer.new()
	countdown.wait_time = 0.5
	countdown.autostart = true
	countdown.timeout.connect(func():
		if win_panel.visible and NetworkManager.table_open:
			_update_play_again_button())
	add_child(countdown)

func _connect_buttons() -> void:
	btn_quit.pressed.connect(_on_quit)
	btn_draw_deck.pressed.connect(_on_draw_deck_pressed)
	btn_draw_disc.pressed.connect(_on_draw_discard_pressed)
	btn_open_sets.pressed.connect(_on_open_sets_pressed)
	btn_finish.pressed.connect(_on_finish_pressed)
	btn_discard.pressed.connect(_on_discard_pressed)
	btn_hint.pressed.connect(_on_hint_pressed)
	btn_cut_left.pressed.connect(_on_cut_left)
	btn_cut_right.pressed.connect(_on_cut_right)
	btn_declare_tun.pressed.connect(_on_declare_tunnela)
	btn_skip_tun.pressed.connect(_on_skip_tunnela)
	btn_play_again.pressed.connect(_on_play_again)

func _hide_all_panels() -> void:
	if cut_panel:     cut_panel.hide()
	if tunnela_panel: tunnela_panel.hide()
	if win_panel:     win_panel.hide()
	if tiplu_label:   tiplu_label.hide()

# ══════════════════════════════════════════════════════════
#  SIGNAL HANDLERS
# ══════════════════════════════════════════════════════════
func _on_game_started() -> void:
	_update_tiplu_label()
	_refresh_hand()
	_refresh_opponents()
	_update_top_bar()
	_update_action_buttons()
	_update_discard_display()

	# Show the choice card (first flipped card after dealing)
	var choice_card : CardData = GameState.top_discard()
	if choice_card:
		_show_choice_card_popup(choice_card)

	if GameState.phase == GameState.Phase.TUNNELA_WINDOW:
		if _hand_has_tunnela():
			if tunnela_panel:
				tunnela_panel.show()
			_flash_status("You have a Tunnela! Select the 3 identical cards and declare it.", false)
		else:
			# Nothing to declare — start play right away (deferred so CPUs can declare first)
			if tunnela_panel:
				tunnela_panel.hide()
			_send_ready.call_deferred()

func _hand_has_tunnela() -> bool:
	var counts : Dictionary = {}
	for c in GameState.get_my_hand():
		if c.is_wild_joker:
			continue
		var key := "%d_%d" % [c.rank, c.suit]
		counts[key] = counts.get(key, 0) + 1
		if counts[key] >= 3:
			return true
	return false

func _show_roles() -> bool:
	return GameState.get_my_player().has_seen_tiplu

func _show_choice_card_popup(card: CardData) -> void:
	_card_popup("✦  Choice Card  ✦", card, "This card starts the discard pile", 2.2)

# A card shown big in the middle of the table for a moment
func _card_popup(title_text: String, card: CardData, sub_text: String, hold: float) -> void:
	var old := $UI.get_node_or_null("CardPopup")
	if old:
		old.queue_free()
	var popup := PanelContainer.new()
	popup.name = "CardPopup"
	popup.theme = UIKit.theme()
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.add_theme_stylebox_override("panel",
		UIKit.style_box(Color(0.03, 0.1, 0.06, 0.92), UIKit.GOLD, 2, 18, 26, 18))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.custom_minimum_size = Vector2(240, 0)
	var t := UIKit.label(title_text, 17, UIKit.GOLD)
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cv := CardView.make(card, Vector2(112, 160))
	cv.show_role = _show_roles()
	cc.add_child(cv)
	vb.add_child(cc)
	if sub_text != "":
		var sl := UIKit.label(sub_text, 13, UIKit.MINT)
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(sl)
	popup.add_child(vb)
	$UI.add_child(popup)
	popup.reset_size()
	popup.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	popup.position.y -= 40
	popup.pivot_offset = popup.size / 2.0

	popup.modulate.a = 0.0
	popup.scale = Vector2(0.85, 0.85)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(popup, "modulate:a", 1.0, 0.18)
	tw.tween_property(popup, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(hold)
	tw.chain().tween_property(popup, "modulate:a", 0.0, 0.3)
	tw.chain().tween_callback(popup.queue_free)
func _on_turn_changed(player_index: int) -> void:
	_update_top_bar()
	_update_action_buttons()
	_refresh_opponents()
	var pname : String = GameState.players[player_index].player_name
	if player_index == GameState.local_player:
		_flash_status("Your turn! Draw a card (or show your sets first).", false)
	else:
		_flash_status("%s is thinking..." % pname, false)

func _on_phase_changed(new_phase: GameState.Phase) -> void:
	_update_action_buttons()
	_update_top_bar()
	if cut_panel:
		cut_panel.visible = (new_phase == GameState.Phase.CUT_WINDOW)
	if tunnela_panel and new_phase != GameState.Phase.TUNNELA_WINDOW:
		tunnela_panel.hide()

func _on_card_drawn(player_index: int, card: CardData) -> void:
	if player_index == GameState.local_player:
		if card:
			_last_drawn_id = card.unique_id   # Highlighted in the hand — no popup over the table
			_flash_status("You drew %s — it's on the right of your hand." % card.display_name(), false)
		_refresh_hand()
	_update_deck_display()
	_update_discard_display()
	_update_action_buttons()

func _on_card_discarded(player_index: int, _card: CardData) -> void:
	if player_index == GameState.local_player:
		_refresh_hand()
		_clear_selection()
	_update_discard_display()
	_update_action_buttons()
	_refresh_opponents()

func _on_status_message(message: String, is_error: bool) -> void:
	# Only show errors caused by this player (not CPUs or other people)
	if is_error and GameState.acting_seat != -1 and GameState.acting_seat != GameState.local_player:
		return
	_flash_status(message, is_error)

func _on_tunnela_declared(player_index: int, _tunnela: Array) -> void:
	if player_index == GameState.local_player:
		_refresh_hand()
		_refresh_floor_sets()
		if not _hand_has_tunnela():
			_flash_status("Tunnela declared! Press Start Play when ready.", false)
	_refresh_opponents()

func _on_player_opened(player_index: int, _sets: Array) -> void:
	_refresh_opponents()
	if player_index == GameState.local_player:
		_refresh_hand()
		_refresh_floor_sets()

func _on_tiplu_revealed(player_index: int, tiplu: CardData) -> void:
	if player_index == GameState.local_player:
		_update_tiplu_label()
		_refresh_hand()
		_refresh_floor_sets()
		_update_discard_display()
		_card_popup("✦  Your Tiplu  ✦", tiplu, "Jhiplu %s  ·  Poplu %s" % [_jhiplu_label(tiplu), _poplu_label(tiplu)], 2.0)
		_flash_status("Your Tiplu is %s!" % tiplu.display_name(), false)
	else:
		_update_tiplu_label()
		_flash_status("%s has seen the Tiplu!" % GameState.players[player_index].player_name, false)

func _on_cut_initiated(player_index: int) -> void:
	if player_index == GameState.local_player:
		# Human is cutting — show the panel
		if cut_panel:
			cut_panel.show()
		_flash_status("Cut the deck — choose a pile!", false)
	else:
		# CPU is cutting — hide panel, show message
		if cut_panel:
			cut_panel.hide()
		_flash_status("%s is cutting the deck..." % GameState.players[player_index].player_name, false)

func _on_waiting_for_cut(top_count: int, bottom_count: int) -> void:
	if cut_label:
		cut_label.text = "Cut the deck — pick a pile blindly.\nThe card you get is the Tiplu."
	if btn_cut_left:
		btn_cut_left.get_node("PileLabel").text = "Left pile\n%d cards" % top_count
	if btn_cut_right:
		btn_cut_right.get_node("PileLabel").text = "Right pile\n%d cards" % bottom_count

func _on_game_won(_winner_index: int, _scores: Array) -> void:
	_refresh_hand()
	_refresh_floor_sets()
	if win_panel:
		win_panel.show()
	_update_play_again_button()
	_save_to_history()
	_show_session_totals()


# Online games go into this device's game log (Main menu → Game History)
func _save_to_history() -> void:
	if _history_saved or not GameState.is_multiplayer or GameState.last_scores.is_empty():
		return
	_history_saved = true
	var mode : String = str(GameState.last_scores[0].get("mode", GameConfig.game_mode))
	GameHistory.record(GameState.last_scores, GameState.local_player,
		NetworkManager.table_code, mode, GameConfig.rate_per_point)


# Running totals for everyone at this table (online only)
func _show_session_totals() -> void:
	if not GameState.is_multiplayer or not scores_container:
		return
	if _session_label == null or not is_instance_valid(_session_label):
		_session_label = RichTextLabel.new()
		_session_label.bbcode_enabled = true
		_session_label.fit_content = true
		_session_label.add_theme_font_size_override("normal_font_size", 14)
		_session_label.add_theme_font_size_override("bold_font_size", 14)
		scores_container.add_child(_session_label)
	var totals : Array = NetworkManager.session_totals
	if totals.is_empty():
		_session_label.text = ""
		return
	var games : int = 0
	for e in totals:
		games = max(games, int(e["games"]))
	var rate : int = GameConfig.rate_per_point
	var t := "[b][color=#f5a623]This table so far — %d game%s[/color][/b]   " % [games, "" if games == 1 else "s"]
	var parts : Array[String] = []
	for e in totals:
		var net : int = e["net"]
		var col := "#5fd35f" if net >= 0 else "#ff6b6b"
		var s := "%s [color=%s]%s[/color]" % [e["name"], col, _signed(net)]
		if rate > 0:
			s += " [color=%s](%s)[/color]" % [col, _signed(int(e["money"]))]
		parts.append(s)
	t += "   ·   ".join(parts)
	_session_label.text = t

func _update_play_again_button() -> void:
	if NetworkManager.is_online() and NetworkManager.table_open:
		var secs := NetworkManager.seconds_to_start()
		btn_play_again.text = ("Next game in %ds — tap to start now" % secs) if secs > 0 else "Next game starting..."
		btn_play_again.disabled = not NetworkManager.can_manage() or secs <= 0
		if btn_play_again.disabled and secs > 0:
			btn_play_again.text = "Next game in %ds  (Menu to leave)" % secs
	elif NetworkManager.is_online() and NetworkManager.can_manage():
		btn_play_again.text = "Play Again (everyone)"
		btn_play_again.disabled = false
	elif GameState.is_multiplayer:
		btn_play_again.text = "Waiting for the table leader to start again..."
		btn_play_again.disabled = true
	else:
		btn_play_again.text = "Play Again"
		btn_play_again.disabled = false

func _on_scores_calculated(results: Array) -> void:
	if not scores_container or results.is_empty():
		return
	for child in scores_container.get_children():
		child.queue_free()

	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = false
	rtl.scroll_active = true
	rtl.custom_minimum_size = Vector2(0, 260)
	rtl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rtl.add_theme_font_size_override("normal_font_size", 15)
	rtl.add_theme_font_size_override("bold_font_size", 15)
	rtl.text = score_sheet_bbcode(results)
	scores_container.add_child(rtl)
	_session_label = null
	_show_session_totals()

	if win_label:
		for r in results:
			if r["is_winner"]:
				win_label.text = "%s Wins! 🎉" % r["player_name"]
				break


# Full itemised score sheet — every number shown so there's no dispute
static func score_sheet_bbcode(results: Array) -> String:
	var t : int = results[0]["total_t"]
	var n : int = results[0]["n"]
	var rate : int = GameConfig.rate_per_point
	var winner_name := ""
	for r in results:
		if r["is_winner"]:
			winner_name = r["player_name"]
	var out := ""
	out += "[b]Mode: %s   ·   T (everyone's card points) = %d   ·   n (players) = %d[/b]\n" % [
		str(results[0]["mode"]).capitalize(), t, n]
	out += "[color=#bbbbbb]Each opponent pays the winner T + w − (n × S).  w = 3 if seen, 10 if not (+5 if the winner finished on 8 Dublees). Negative = the winner pays them.[/color]\n\n"

	for r in results:
		var head : String = r["player_name"]
		if r["is_winner"]:
			head = "🏆 " + head + " (winner)"
		head += "  —  " + ("saw the Tiplu" if r["has_seen"] else "never saw the Tiplu")
		out += "[b][color=#f5a623]%s[/color][/b]\n" % head
		for it in r["maal_items"]:
			out += "    %s  =  %d\n" % [it[0], it[1]]
		out += "    [b]Card points (S) = %d[/b]\n" % r["maal"]
		if not r["is_winner"]:
			var pays : int = r["pays_winner"]
			out += "    Pays %s: %d + %d − (%d × %d) = [b]%d[/b]" % [winner_name, t, r["w"], n, r["maal"], pays]
			if pays < 0:
				out += "  → %s pays them %d" % [winner_name, -pays]
			out += "\n"
		var net : int = r["net"]
		var col : String = "#5fd35f" if net >= 0 else "#ff6b6b"
		var verdict : String = ("receives %d" % net) if net >= 0 else ("pays %d" % -net)
		out += "    [b][color=%s]NET: %s points → %s[/color][/b]" % [col, _signed(net), verdict]
		if rate > 0:
			out += "[color=%s]  (money: %s)[/color]" % [col, _signed(r["money"])]
		out += "\n\n"

	var check := 0
	for r in results:
		check += int(r["net"])
	out += "[color=#bbbbbb]Check: all nets add up to %d (should be 0).[/color]" % check
	return out


static func _signed(v: int) -> String:
	return ("+%d" % v) if v > 0 else str(v)


func _show_points_dialog() -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "Points"
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.custom_minimum_size = Vector2(620, 440)
	var text := GameConfig.points_table_bbcode()
	if not GameState.players.is_empty():
		var me : PlayerData = GameState.get_my_player()
		text += "\n[b]Your Maal right now[/b]\n"
		if me.has_seen_tiplu:
			var m : Dictionary = GameState.maal_preview(GameState.local_player)
			for it in m["items"]:
				text += "    %s = %d\n" % [it[0], it[1]]
			text += "    [b]Total = %d[/b]\n" % m["total"]
		else:
			text += "    You haven't seen the Tiplu yet, so your Maal counts as 0.\n"
	rtl.text = text
	dlg.add_child(rtl)
	dlg.confirmed.connect(dlg.queue_free)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()


# ══════════════════════════════════════════════════════════
#  ONLINE CLIENT — redraw everything from the host's snapshot
# ══════════════════════════════════════════════════════════
func _on_state_synced() -> void:
	if GameState.players.is_empty():
		return
	# Drop selected cards that are no longer in hand
	var hand_ids := {}
	for c in GameState.get_my_hand():
		hand_ids[c.unique_id] = true
	_selected_card_ids = _selected_card_ids.filter(func(uid): return hand_ids.has(uid))

	_refresh_hand()
	_refresh_opponents()
	_refresh_floor_sets()
	_update_top_bar()
	_update_action_buttons()
	_update_discard_display()
	_update_tiplu_label()

	var ph := GameState.phase
	if cut_panel:
		cut_panel.visible = ph == GameState.Phase.CUT_WINDOW and GameState.cutter_index == GameState.local_player
	if ph == GameState.Phase.TUNNELA_WINDOW:
		_ready_sent = _ready_sent and GameState.get_my_player().tunnelas_declared
		if not GameState.get_my_player().tunnelas_declared and not _ready_sent:
			if _hand_has_tunnela():
				if tunnela_panel and not tunnela_panel.visible:
					tunnela_panel.show()
					_flash_status("You have a Tunnela! Select the 3 identical cards and declare it.", false)
			else:
				if tunnela_panel: tunnela_panel.hide()
				_send_ready()
	else:
		_ready_sent = false
		if tunnela_panel: tunnela_panel.hide()

	if ph == GameState.Phase.GAME_OVER:
		if not win_panel.visible:
			_on_scores_calculated(GameState.last_scores)
			_on_game_won(GameState.winner_index, GameState.last_scores)
	elif win_panel.visible:
		win_panel.hide()

	if GameState.current_player != _last_turn_seen and ph in [GameState.Phase.DRAW, GameState.Phase.TUNNELA_WINDOW]:
		_last_turn_seen = GameState.current_player
		if ph == GameState.Phase.DRAW and GameState.is_my_turn():
			_flash_status("Your turn! Draw a card (or show your sets first).", false)


func _update_tiplu_label() -> void:
	var slot : Control = $UI/TableCenter/PilesRow/TipluPile/TipluSlot
	var cap  : Label   = $UI/TableCenter/PilesRow/TipluPile/TipluCaption
	if tiplu_label:
		tiplu_label.hide()
	for c in slot.get_children():
		c.queue_free()
	if GameState.players.is_empty():
		return
	var ps := _pile_size()
	var tiplu : CardData = GameState.get_tiplu()
	var me_seen : bool = GameState.get_my_player().has_seen_tiplu
	var cut_done : bool = tiplu != null or GameState.players.any(func(p): return p.has_seen_tiplu)
	if tiplu and me_seen:
		var v := CardView.make(tiplu, ps)
		v.show_role = true
		slot.add_child(v)
		cap.text = "Jhiplu %s  ·  Poplu %s" % [_jhiplu_label(tiplu), _poplu_label(tiplu)]
	elif cut_done:
		slot.add_child(CardView.make(null, ps, false))
		cap.text = "Hidden — show your sets to see it"
	else:
		slot.add_child(_empty_slot())
		cap.text = "Not cut yet"

func _empty_slot() -> Panel:
	var e := Panel.new()
	e.size = _pile_size()
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.add_theme_stylebox_override("panel", UIKit.style_box(Color(0, 0, 0, 0.18), Color(1, 1, 1, 0.22), 2, 10))
	return e


# ══════════════════════════════════════════════════════════
#  BUTTON HANDLERS
# ══════════════════════════════════════════════════════════
func _on_draw_deck_pressed() -> void:
	GameState.draw_from_deck(GameState.local_player)

func _on_draw_discard_pressed() -> void:
	GameState.pick_up_discard(GameState.local_player)

func _on_cut_left() -> void:
	GameState.player_cuts_top(GameState.local_player)
	if cut_panel: cut_panel.hide()

func _on_cut_right() -> void:
	GameState.player_cuts_bottom(GameState.local_player)
	if cut_panel: cut_panel.hide()

func _on_declare_tunnela() -> void:
	if _selected_card_ids.size() != 3:
		_flash_status("Select exactly 3 cards for a Tunnela!", true)
		return
	var ok : bool = GameState.declare_tunnela(GameState.local_player, _selected_card_ids)
	if ok:
		_clear_selection()

func _on_skip_tunnela() -> void:
	_send_ready()
	if tunnela_panel: tunnela_panel.hide()

func _send_ready() -> void:
	if _ready_sent:
		return
	_ready_sent = true
	GameState.player_ready(GameState.local_player)

func _on_open_sets_pressed() -> void:
	var selected_count : int = _selected_card_ids.size()

	# Dublee opening: select exactly 14 cards (7 pairs)
	if selected_count == 14:
		# Auto-detect pairs from selected cards
		var hand        : Array[CardData] = GameState.get_my_hand()
		var selected_cards : Array[CardData] = []
		for uid in _selected_card_ids:
			for card in hand:
				if card.unique_id == uid:
					selected_cards.append(card)
					break

		# Group into pairs by face (same rank + suit)
		var dublee_sets  : Array = []
		var used_indices : Array = []

		for i in selected_cards.size():
			if used_indices.has(i):
				continue
			for j in range(i + 1, selected_cards.size()):
				if used_indices.has(j):
					continue
				var a : CardData = selected_cards[i]
				var b : CardData = selected_cards[j]
				if a.same_face_as(b) and a.deck_index != b.deck_index:
					dublee_sets.append([a.unique_id, b.unique_id])
					used_indices.append(i)
					used_indices.append(j)
					break

		if dublee_sets.size() != 7:
			_flash_status("Could only find %d valid Dublees from selection. Need exactly 7!" % dublee_sets.size(), true)
			return

		var dublee_ok : bool = GameState.show_dublee_opening(GameState.local_player, dublee_sets)
		if dublee_ok:
			_clear_selection()
		return

	# Regular sequence opening
	# Number of sets needed depends on tunnelas shown
	var tunnela_count : int = GameState.get_my_player().tunnelas.size()
	var sets_needed   : int = max(0, 3 - tunnela_count)

	if sets_needed == 0:
		if GameState.show_opening_sets(GameState.local_player, []):
			_clear_selection()
		return

	if selected_count < sets_needed * 3:
		if tunnela_count > 0:
			_flash_status("You have %d tunnela(s)! Select %d more pure sequence(s)." % [
				tunnela_count, sets_needed
			], true)
		else:
			_flash_status("Select the cards of 3 pure sequences / tunnelas (9+ cards), or 14 cards for 7 Dublees!", true)
		return

	# Work out the sets automatically — click order doesn't matter
	var parts : Array = MeldValidator.partition_into_sets(
		_selected_cards(), false, true, sets_needed
	)
	if parts.is_empty():
		_flash_status("Those cards don't form %d pure sequences / tunnelas." % sets_needed, true)
		return
	var seq_sets : Array = parts.map(
		func(set_cards: Array): return set_cards.map(func(c: CardData): return c.unique_id)
	)
	var seq_ok : bool = GameState.show_opening_sets(GameState.local_player, seq_sets)
	if seq_ok:
		_clear_selection()

func _on_finish_pressed() -> void:
	var player : PlayerData = GameState.get_my_player()
	if player.is_dublee_play:
		if _selected_card_ids.size() != 2:
			_flash_status("Select 2 cards for your final Dublee!", true)
			return
		GameState.declare_finish_dublee(GameState.local_player, _selected_card_ids)
	else:
		# Selection can be: nothing (auto), the 1 card to throw, or all cards except the throw.
		var hand : Array[CardData] = GameState.get_my_hand()
		var throw_options : Array[CardData] = []
		var sel := _selected_cards()
		if sel.size() == 1:
			throw_options = sel
		elif sel.size() == hand.size() - 1:
			for c in hand:
				if not sel.has(c):
					throw_options.append(c)
		elif sel.is_empty():
			throw_options = hand.duplicate()
		else:
			_flash_status("To finish: select the 1 card to throw (or nothing to auto-detect).", true)
			return

		for throw_card in throw_options:
			var rest : Array[CardData] = []
			for c in hand:
				if c != throw_card:
					rest.append(c)
			var parts : Array = MeldValidator.partition_into_sets(rest, true, false)
			if not parts.is_empty():
				var finish_sets : Array = parts.map(
					func(set_cards: Array): return set_cards.map(func(c: CardData): return c.unique_id)
				)
				# The one card left over is thrown automatically by GameState
				if GameState.declare_finish_sequence(GameState.local_player, finish_sets):
					return
		_flash_status("Your cards can't all be grouped into valid sets yet — keep playing!", true)

func _selected_cards() -> Array[CardData]:
	var out : Array[CardData] = []
	for uid in _selected_card_ids:
		var c : CardData = GameState.get_my_player().find_card_by_id(uid)
		if c:
			out.append(c)
	return out

func _on_discard_pressed() -> void:
	if _selected_card_ids.size() != 1:
		_flash_status("Select exactly 1 card to discard!", true)
		return
	var ok : bool = GameState.discard_card(GameState.local_player, _selected_card_ids[0])
	if ok:
		_clear_selection()

func _on_hint_pressed() -> void:
	var player : PlayerData      = GameState.get_my_player()
	var hand   : Array[CardData] = GameState.get_my_hand()
	var sets   : Array           = []
	var msg    : String          = ""

	if not player.has_opened:
		var needed : int = max(0, 3 - player.tunnelas.size())
		sets = MeldValidator.find_sets(hand, needed, false, true)
		if sets.is_empty():
			sets = MeldValidator.find_sets(hand, 1, false, true)
			msg = "You have %d pure sequence(s) highlighted — need %d to show." % [sets.size(), needed]
		else:
			msg = "Hint: these cards form your opening sets — press Show Sets!"
	else:
		var seen : bool = player.has_seen_tiplu
		for n in range(4, 0, -1):
			sets = MeldValidator.find_sets(hand, n, seen, false)
			if not sets.is_empty():
				break
		msg = "Hint: %d set(s) highlighted in your hand." % sets.size()

	if sets.is_empty():
		_flash_status("No sets found yet — keep drawing!", false)
		return
	_selected_card_ids.clear()
	for set_cards in sets:
		for card in set_cards:
			var c : CardData = card as CardData
			if not _selected_card_ids.has(c.unique_id):
				_selected_card_ids.append(c.unique_id)
	_refresh_hand()
	_flash_status(msg, false)

func _on_quit() -> void:
	if NetworkManager.is_online():
		NetworkManager.leave()
	get_tree().change_scene_to_file(MENU_SCENE)

func _on_play_again() -> void:
	if NetworkManager.is_online() and NetworkManager.can_manage():
		NetworkManager.start_online_game()      # Same table, new deal for everyone
	elif not GameState.is_multiplayer:
		get_tree().reload_current_scene()

# ══════════════════════════════════════════════════════════
#  HAND RENDERING
# ══════════════════════════════════════════════════════════
func _refresh_hand() -> void:
	if not hand_container or GameState.players.is_empty():
		return
	for child in hand_container.get_children():
		hand_container.remove_child(child)
		child.queue_free()
	var hand : Array[CardData] = GameState.get_my_hand()
	var by_id := {}
	for c in hand:
		by_id[c.unique_id] = c

	# Keep the player's own order; new cards go on the right
	if _hand_order.is_empty():
		_hand_order = _sorted_ids(hand, "suit")
	else:
		_hand_order = _hand_order.filter(func(uid): return by_id.has(uid))
		for c in hand:
			if not _hand_order.has(c.unique_id):
				_hand_order.append(c.unique_id)

	var roles := _show_roles()
	var size : Vector2 = _L.get("hand_card", Vector2(76, 136))
	for uid in _hand_order:
		var card : CardData = by_id[uid]
		var v := CardView.make(card, size)
		v.name = uid
		v.headroom = _L.get("head", 24.0)
		v.interactive = true
		v.draggable = true
		v.on_drop = _on_card_dropped_on_card
		v.show_role = roles
		v.selected = _selected_card_ids.has(uid)
		var tip := card.display_name()
		if roles and card.role != CardData.Role.NORMAL:
			tip += "  —  " + card.role_label()
		v.tooltip_text = tip
		v.pressed.connect(_on_card_pressed.bind(uid))
		hand_container.add_child(v)
		if uid == _last_drawn_id:
			# Briefly highlight the card you just drew
			v.modulate = Color(1.25, 1.1, 0.6)
			v.create_tween().tween_property(v, "modulate", Color.WHITE, 1.2)
	_last_drawn_id = ""
	_fit_hand_spacing()
	_update_hand_label()


# Overlap cards just enough to fit the screen width
func _fit_hand_spacing() -> void:
	var n : int = hand_container.get_child_count()
	var w : float = (_L.get("hand_card", Vector2(76, 136)) as Vector2).x
	var avail : float = $UI/HandArea.size.x - 8
	if avail <= 50:
		avail = get_viewport().get_visible_rect().size.x - 40
	var step : float = w + 4
	if n > 1:
		step = minf(w + 4, (avail - w) / (n - 1))
	step = maxf(step, w * 0.3)
	_hand_step = step
	hand_container.add_theme_constant_override("separation", int(step - w))

func _update_hand_label() -> void:
	if not hand_label:
		return
	var txt := "YOUR HAND  ·  %d cards" % GameState.get_my_hand().size()
	if not _selected_card_ids.is_empty():
		txt += "  ·  %d selected" % _selected_card_ids.size()
	hand_label.text = txt

func _update_hand_selection() -> void:
	for v in hand_container.get_children():
		if v is CardView and v.card:
			v.selected = _selected_card_ids.has(v.card.unique_id)
	_update_hand_label()


func _on_card_pressed(uid: String) -> void:
	# Anyone can select cards during the Tunnela window; otherwise only on your turn
	if not GameState.is_my_turn() and GameState.phase != GameState.Phase.TUNNELA_WINDOW:
		return
	if GameState.phase not in [
		GameState.Phase.PLAY,
		GameState.Phase.DRAW,
		GameState.Phase.TUNNELA_WINDOW
	]:
		return
	if _selected_card_ids.has(uid):
		_selected_card_ids.erase(uid)
	else:
		_selected_card_ids.append(uid)
	_update_hand_selection()

func _clear_selection() -> void:
	_selected_card_ids.clear()
	_refresh_hand()

# ══════════════════════════════════════════════════════════
#  UI UPDATES
# ══════════════════════════════════════════════════════════
func _update_top_bar() -> void:
	if GameState.players.is_empty():
		return
	if GameState.is_my_turn():
		turn_label.text = "●  Your turn"
		turn_label.add_theme_color_override("font_color", UIKit.GOLD)
	else:
		var p : PlayerData = GameState.players[GameState.current_player]
		turn_label.text = "◌  %s's turn" % p.player_name
		turn_label.add_theme_color_override("font_color", UIKit.MINT)
	phase_label.text = GameState.phase_label()
	deck_count.text = "%s mode  ·  %d in deck" % [GameConfig.mode_name(), DeckManager.deck_count()]
	_update_deck_display()

func _update_deck_display() -> void:
	var slot : Control = $UI/TableCenter/PilesRow/DeckPile/DeckSlot
	for c in slot.get_children():
		if c.name != "Glow":
			c.queue_free()
	var ps := _pile_size()
	var n : int = DeckManager.deck_count()
	if n <= 0:
		slot.add_child(_empty_slot())
		return
	var layers : int = clampi(n / 25 + 1, 1, 4)
	for i in layers:
		var back := CardView.make(null, ps, false)
		back.position = Vector2(i * 1.5, -i * 2.5)
		slot.add_child(back)
	var cnt := UIKit.pill("%d" % n, Color(0, 0, 0, 0.7), UIKit.GOLD, 13)
	cnt.position = ps - Vector2(34, 26)
	slot.add_child(cnt)
	if deck_count and not GameState.players.is_empty():
		deck_count.text = "%s mode  ·  %d in deck" % [GameConfig.mode_name(), n]

func _update_discard_display() -> void:
	var slot : Control = $UI/TableCenter/PilesRow/DiscardPile/DiscardSlot
	for c in slot.get_children():
		if c.name != "Glow":
			c.queue_free()
	var top : CardData = GameState.top_discard()
	if top:
		var v := CardView.make(top, _pile_size())
		v.show_role = _show_roles()
		v.dimmed = not GameState.discard_live
		slot.add_child(v)
		discard_label.text = "" if GameState.discard_live else "dead — draw from the deck"
	else:
		slot.add_child(_empty_slot())
		discard_label.text = "empty"

func _update_action_buttons() -> void:
	if GameState.players.is_empty():
		return
	var my_turn    : bool       = GameState.is_my_turn()
	var play_phase : bool       = GameState.phase == GameState.Phase.PLAY
	var draw_phase : bool       = GameState.phase == GameState.Phase.DRAW
	var player     : PlayerData = GameState.get_my_player()

	if btn_draw_deck: btn_draw_deck.disabled = not (my_turn and draw_phase)
	if btn_draw_disc: btn_draw_disc.disabled  = not (my_turn and draw_phase and GameState.discard_live)
	if btn_discard:   btn_discard.disabled    = not (my_turn and play_phase)
	if btn_hint:      btn_hint.disabled       = not my_turn
	if btn_open_sets:
		# RULE: you may show before drawing (cut, then play) or after drawing (throw, then cut)
		btn_open_sets.disabled = not (my_turn and (play_phase or draw_phase) and not player.has_opened)
	if btn_finish:
		btn_finish.disabled = not (my_turn and play_phase and player.has_opened and player.has_seen_tiplu)

	# Light up what you can tap / drop on right now
	var rows := $UI/TableCenter/PilesRow
	var can_draw : bool = my_turn and draw_phase
	var can_pick : bool = can_draw and GameState.discard_live and GameState.top_discard() != null
	var can_throw : bool = my_turn and play_phase
	if _felt and _felt.material:
		var target_glow : float = 1.0 if (can_throw and _dragging) else 0.0
		var mat : ShaderMaterial = _felt.material
		var cur : Variant = mat.get_shader_parameter("drop_glow")
		create_tween().tween_method(func(v: float): mat.set_shader_parameter("drop_glow", v),
			0.0 if cur == null else float(cur), target_glow, 0.15)
	_set_glow(rows.get_node("DeckPile/DeckSlot"), can_draw)
	_set_glow(rows.get_node("DiscardPile/DiscardSlot"), can_pick)
	(rows.get_node("DeckPile/DeckPileLabel") as Label).text = "TAP TO DRAW" if can_draw else "DECK"
	var disc_lbl : Label = rows.get_node("DiscardPile/DiscardPileLabel")
	if can_throw:
		disc_lbl.text = "DROP ON THE TABLE" if _dragging else "DRAG A CARD HERE"
	elif can_pick:
		disc_lbl.text = "TAP TO PICK UP"
	else:
		disc_lbl.text = "DISCARD"

func _refresh_opponents() -> void:
	if not opponents_area:
		return
	for child in opponents_area.get_children():
		child.queue_free()
	for i in GameState.num_players:
		if i == GameState.local_player:
			continue
		var panel := _make_opponent_panel(i)
		panel.set_meta("seat", i)
		opponents_area.add_child(panel)

func _make_opponent_panel(player_index: int) -> PanelContainer:
	var p      : PlayerData = GameState.players[player_index]
	var active : bool       = GameState.current_player == player_index
	var panel  := PanelContainer.new()
	panel.custom_minimum_size = Vector2(230, 0)
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var sb := UIKit.style_box(Color(0.02, 0.09, 0.05, 0.78),
		UIKit.GOLD if active else Color(1, 1, 1, 0.12), 2 if active else 1, 16, 14, 10)
	if active:
		sb.shadow_color = Color(UIKit.GOLD.r, UIKit.GOLD.g, UIKit.GOLD.b, 0.45)
		sb.shadow_size = 14
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_drag_forwarding(Callable(), _can_drop_on_table, _drop_on_table)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.add_child(_avatar(p.player_name, active, player_index))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var name_lbl := UIKit.label(p.player_name, 16, UIKit.GOLD if active else UIKit.CREAM)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(name_lbl)

	# Fan of face-down cards + count
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var fan := Control.new()
	var shown : int = min(p.hand_count(), 9)
	fan.custom_minimum_size = Vector2(16 + shown * 7, 26)
	for i in shown:
		var back := CardView.make(null, Vector2(18, 26), false)
		back.position = Vector2(i * 7, 0)
		fan.add_child(back)
	row.add_child(fan)
	var cnt_lbl := UIKit.label("%d cards" % p.hand_count(), 12, UIKit.MINT)
	cnt_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(cnt_lbl)
	vb.add_child(row)

	# Status chips
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 4)
	if GameState.dealer_index == player_index:
		chips.add_child(UIKit.pill("Dealer", Color(1, 1, 1, 0.12), UIKit.CREAM, 11))
	if p.has_opened:
		chips.add_child(UIKit.pill("Opened", Color(0.15, 0.5, 0.25), UIKit.CREAM, 11))
	if p.has_seen_tiplu:
		chips.add_child(UIKit.pill("Seen", Color(0.75, 0.5, 0.1), UIKit.CREAM, 11))
	if p.is_dublee_play:
		chips.add_child(UIKit.pill("Dublee", Color(0.3, 0.3, 0.6), UIKit.CREAM, 11))
	if not p.tunnelas.is_empty():
		chips.add_child(UIKit.pill("Tunnela ×%d" % p.tunnelas.size(), Color(0.55, 0.15, 0.2), UIKit.CREAM, 11))
	if not p.is_human:
		chips.add_child(UIKit.pill("CPU", Color(1, 1, 1, 0.08), UIKit.MINT, 11))
	var voice_peer := _peer_at_seat(player_index)
	if voice_peer != 0 and VoiceChat.is_member(voice_peer):
		var vp := UIKit.pill("Voice", Color(0.15, 0.45, 0.3), UIKit.CREAM, 11)
		vp.name = "VoicePill"
		vp.set_meta("peer", voice_peer)
		chips.add_child(vp)
	vb.add_child(chips)

	# Sets this player has put on the table (everyone can see them)
	var shown_sets : Array[String] = []
	for t in p.tunnelas:  shown_sets.append(_set_text(t))
	for s in p.open_sets: shown_sets.append(_set_text(s))
	for d in p.dublees:   shown_sets.append(_set_text(d))
	if not shown_sets.is_empty():
		var sets_lbl := UIKit.label("  ".join(shown_sets), 11, Color(1, 1, 1, 0.8))
		sets_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sets_lbl.clip_text = true
		sets_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sets_lbl.custom_minimum_size = Vector2(160, 0)
		sets_lbl.tooltip_text = sets_lbl.text
		sets_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		vb.add_child(sets_lbl)

	hb.add_child(vb)
	panel.add_child(hb)
	_let_drops_through(panel)
	return panel

# Children of a seat shouldn't swallow a dropped card — let it reach the seat
func _let_drops_through(node: Node) -> void:
	for c in node.get_children():
		if c is Control and (c as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		_let_drops_through(c)

# Round avatar with the player's initial, coloured from their name
const AVATAR_HUES : Array[float] = [0.58, 0.02, 0.78, 0.12, 0.45]

func _avatar(player_name: String, active: bool, seat: int = 0) -> Control:
	var hue : float = AVATAR_HUES[seat % AVATAR_HUES.size()]
	var av := PanelContainer.new()
	av.custom_minimum_size = Vector2(46, 46)
	av.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var sb := UIKit.style_box(Color.from_hsv(hue, 0.45, 0.55), UIKit.GOLD if active else Color(1, 1, 1, 0.5), 2, 23, 0, 0)
	av.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = player_name.substr(4, 1) if player_name.begins_with("CPU ") else player_name.substr(0, 1).to_upper()
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	av.add_child(l)
	return av

func _set_text(cards: Array) -> String:
	return "[" + "".join(cards.map(func(c: CardData): return c.display_name() if not c.is_wild_joker else "JK")) + "]"

# ── FLOOR SETS DISPLAY ───────────────────────────────────
func _refresh_floor_sets() -> void:
	var existing := $UI.get_node_or_null("FloorSets")
	if existing:
		existing.queue_free()
	if GameState.players.is_empty():
		return

	var player : PlayerData = GameState.get_my_player()
	var all_sets : Array = []
	for t in player.tunnelas:
		all_sets.append({"cards": t, "type": "Tunnela"})
	for s in player.open_sets:
		all_sets.append({"cards": s, "type": "Set"})
	for d in player.dublees:
		all_sets.append({"cards": d, "type": "Dublee"})
	if all_sets.is_empty():
		return

	# A wrapping strip just above your hand — never covers the hand or buttons
	var container := HFlowContainer.new()
	container.name = "FloorSets"
	container.theme = UIKit.theme()
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(container, 0, 1, 1, 1, _L.get("inset_l", 0.0) + 20, _L.get("floor_top", -330.0),
		-_L.get("inset_r", 0.0) - 20, _L.get("floor_bottom", -260.0))
	container.alignment = FlowContainer.ALIGNMENT_CENTER
	container.add_theme_constant_override("h_separation", 16)
	container.add_theme_constant_override("v_separation", 4)

	var roles := _show_roles()
	for set_info in all_sets:
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override("panel", UIKit.style_box(Color(0, 0, 0, 0.3), Color(1, 1, 1, 0.1), 1, 10, 8, 4))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", -8)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tl := UIKit.label(set_info["type"].to_upper() + "  ", 10, UIKit.GOLD)
		tl.autowrap_mode = TextServer.AUTOWRAP_OFF
		tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(tl)
		for card in set_info["cards"]:
			var cv := CardView.make(card as CardData, Vector2(40, 56))
			cv.show_role = roles
			hb.add_child(cv)
		chip.add_child(hb)
		container.add_child(chip)

	$UI.add_child(container)
	# Keep popups (cut / tunnela / win) drawn above the strip
	$UI.move_child(container, $UI/TableCenter.get_index() + 1)

# ── DRAWN CARD POPUP ─────────────────────────────────────
func _show_drawn_card_popup(card: CardData) -> void:
	_card_popup("You drew", card, "", 0.9)
# ── STATUS FLASH ─────────────────────────────────────────
func _flash_status(message: String, is_error: bool) -> void:
	if not status_label:
		return
	status_label.text = message
	status_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5) if is_error else UIKit.CREAM)
	status_label.add_theme_stylebox_override("normal", UIKit.style_box(
		Color(0.25, 0.03, 0.03, 0.6) if is_error else Color(0, 0, 0, 0.45),
		Color(1, 0.4, 0.4, 0.7) if is_error else UIKit.GOLD_DIM, 1, 18, 20, 7))
	if _status_tween:
		_status_tween.kill()
	status_label.modulate.a = 1.0
	status_label.scale = Vector2.ONE
	if is_error:
		# Little shake for errors
		_status_tween = create_tween()
		var x := status_label.position.x
		for i in 4:
			_status_tween.tween_property(status_label, "position:x", x + (6 if i % 2 == 0 else -6), 0.04)
		_status_tween.tween_property(status_label, "position:x", x, 0.04)

# ── HELPERS ──────────────────────────────────────────────
func _jhiplu_label(tiplu: CardData) -> String:
	var rank : int = tiplu.rank_value - 1
	if rank <= 0: rank = 13  # Ace-1 = King
	return CardData.RANK_LABELS[rank as CardData.Rank] + tiplu.suit_symbol()

func _poplu_label(tiplu: CardData) -> String:
	var rank : int = tiplu.rank_value + 1
	if rank >= 14: rank = 1  # King+1 = Ace
	return CardData.RANK_LABELS[rank as CardData.Rank] + tiplu.suit_symbol()


# ══════════════════════════════════════════════════════════
#  QUICK CHAT (open tables)
# ══════════════════════════════════════════════════════════

func _toggle_chat_popup() -> void:
	if _chat_popup and is_instance_valid(_chat_popup):
		_chat_popup.queue_free()
		_chat_popup = null
		return
	# Full-screen catcher: tap outside the panel to close
	var catcher := Control.new()
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.z_index = 50
	catcher.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			_toggle_chat_popup())
	$UI.add_child(catcher)
	_chat_popup = catcher

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.style_box(Color(0.03, 0.1, 0.06, 0.97), UIKit.GOLD, 2, 16, 14, 12))
	catcher.add_child(panel)
	# Just under the top bar, on the right (where the Chat button is)
	var ins := _safe_insets(get_viewport().get_visible_rect().size)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -ins.r - 10
	panel.offset_left = panel.offset_right
	panel.offset_top = ins.t + 52
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	var title := UIKit.label("Quick chat", 15, UIKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)
	for i in NetworkManager.QUICK_CHAT.size():
		var b := UIKit.button(NetworkManager.QUICK_CHAT[i], 15)
		b.custom_minimum_size = Vector2(150, 42)
		b.pressed.connect(func():
			NetworkManager.send_chat(i)
			_toggle_chat_popup())
		grid.add_child(b)
	var mute := CheckButton.new()
	mute.text = "Mute other players' messages"
	mute.add_theme_font_size_override("font_size", 14)
	mute.button_pressed = NetworkManager.chat_muted
	mute.toggled.connect(func(on): NetworkManager.chat_muted = on)
	vb.add_child(mute)


# A speech bubble next to whoever sent the message, gone after a few seconds
func _show_chat_bubble(seat: int, text: String) -> void:
	var anchor := Rect2()
	var below := true
	if seat == GameState.local_player:
		var hand : Control = $UI/HandArea
		anchor = Rect2(hand.global_position + Vector2(hand.size.x * 0.5, 0), Vector2.ZERO)
		below = false
	else:
		for p in opponents_area.get_children():
			if p.has_meta("seat") and int(p.get_meta("seat")) == seat and not p.is_queued_for_deletion():
				anchor = p.get_global_rect()
		if anchor.size == Vector2.ZERO:
			return
	var bubble := PanelContainer.new()
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.z_index = 40
	bubble.add_theme_stylebox_override("panel", UIKit.style_box(Color(0.98, 0.95, 0.86, 0.97), UIKit.GOLD, 2, 14, 14, 8))
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color(0.1, 0.12, 0.1))
	l.add_theme_font_size_override("font_size", 17)
	bubble.add_child(l)
	$UI.add_child(bubble)
	await get_tree().process_frame
	if not is_instance_valid(bubble):
		return
	var x := anchor.position.x + anchor.size.x * 0.5 - bubble.size.x * 0.5
	var y := anchor.end.y + 6 if below else anchor.position.y - bubble.size.y - 6
	var vp := get_viewport().get_visible_rect().size
	bubble.position = Vector2(clampf(x, 8, vp.x - bubble.size.x - 8), y)
	bubble.pivot_offset = bubble.size * 0.5
	bubble.scale = Vector2(0.6, 0.6)
	var tw := create_tween()
	tw.tween_property(bubble, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(3.0)
	tw.tween_property(bubble, "modulate:a", 0.0, 0.4)
	tw.tween_callback(bubble.queue_free)


# ══════════════════════════════════════════════════════════
#  VOICE CHAT (friend tables, browser)
# ══════════════════════════════════════════════════════════

func _peer_at_seat(seat: int) -> int:
	for id in NetworkManager.lobby:
		if int(NetworkManager.lobby[id]["seat"]) == seat:
			return id
	return 0


func _update_voice_button() -> void:
	if not _voice_btn:
		return
	if VoiceChat.joined:
		_voice_btn.text = "Muted" if VoiceChat.muted else "Mic on"
	elif VoiceChat.asking:
		_voice_btn.text = "Voice..."
	else:
		_voice_btn.text = "Voice"
	_voice_btn.add_theme_color_override("font_color",
		UIKit.GOLD if VoiceChat.joined and not VoiceChat.muted else UIKit.CREAM)
	if _voice_popup and is_instance_valid(_voice_popup):
		_toggle_voice_popup()   # Rebuild with the new state
		_toggle_voice_popup()


# The "Voice" pills on opponents light up while that person talks
func _update_speaking() -> void:
	for pill in find_children("VoicePill", "", true, false):
		var talking := VoiceChat.is_speaking(int(pill.get_meta("peer", 0)))
		pill.modulate = Color(1.6, 1.6, 1.0) if talking else Color.WHITE
	if _voice_popup and is_instance_valid(_voice_popup):
		for dot in _voice_popup.find_children("Dot*", "Label", true, false):
			dot.modulate.a = 1.0 if VoiceChat.is_speaking(int(dot.get_meta("peer", 0))) else 0.2


func _toggle_voice_popup() -> void:
	if _voice_popup and is_instance_valid(_voice_popup):
		_voice_popup.queue_free()
		_voice_popup = null
		return
	var catcher := Control.new()
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.z_index = 50
	catcher.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			_toggle_voice_popup())
	$UI.add_child(catcher)
	_voice_popup = catcher

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.style_box(Color(0.03, 0.1, 0.06, 0.97), UIKit.GOLD, 2, 16, 14, 12))
	panel.custom_minimum_size = Vector2(340, 0)
	catcher.add_child(panel)
	var ins := _safe_insets(get_viewport().get_visible_rect().size)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -ins.r - 10
	panel.offset_left = panel.offset_right
	panel.offset_top = ins.t + 52
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	var title := UIKit.label("Voice chat", 15, UIKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	if VoiceChat.joined:
		for id in VoiceChat.members:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var dot := UIKit.label("●", 16, Color(0.4, 1, 0.55))
			dot.name = "Dot%d" % id
			dot.set_meta("peer", id)
			dot.modulate.a = 0.2
			dot.autowrap_mode = TextServer.AUTOWRAP_OFF
			row.add_child(dot)
			var who : String = NetworkManager.lobby.get(id, {}).get("name", "Player")
			if id == NetworkManager.my_peer_id():
				who += " (you)" + ("  — muted" if VoiceChat.muted else "")
			var name_lbl := UIKit.label(who, 15)
			name_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			row.add_child(name_lbl)
			vb.add_child(row)
		var btns := HBoxContainer.new()
		btns.add_theme_constant_override("separation", 8)
		vb.add_child(btns)
		var mute := UIKit.button("Unmute" if VoiceChat.muted else "Mute", 15)
		mute.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mute.pressed.connect(func(): VoiceChat.set_muted(not VoiceChat.muted))
		btns.add_child(mute)
		var leave := UIKit.button("Leave voice", 15)
		leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		leave.pressed.connect(VoiceChat.turn_off)
		btns.add_child(leave)
	else:
		var msg := VoiceChat.error
		if msg == "":
			msg = "Waiting for your microphone — tap Allow in your browser." if VoiceChat.asking \
				else "Talk with the players at this table. Your browser will ask to use your microphone. Only players who also turn voice on can hear you."
		var l := UIKit.label(msg, 13, Color(1, 1, 1, 0.8))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(310, 0)
		vb.add_child(l)
		if not VoiceChat.asking:
			var on := UIKit.button("Turn on voice", 16)
			on.add_theme_color_override("font_color", UIKit.GOLD)
			on.pressed.connect(VoiceChat.turn_on)
			vb.add_child(on)
