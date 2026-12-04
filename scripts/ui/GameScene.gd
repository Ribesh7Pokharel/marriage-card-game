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
var _btn_menu          : Button = null
var _last_turn_seen    : int    = -1
var _ready_sent        : bool   = false

const MENU_SCENE := "res://scenes/screens/MainMenu.tscn"

# ══════════════════════════════════════════════════════════
#  SETUP
# ══════════════════════════════════════════════════════════
func _ready() -> void:
	_apply_style()
	_build_extra_buttons()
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
	UIKit.background($UI)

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
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", UIKit.GOLD)
	var cap : Label = $UI/TableCenter/PilesRow/TipluPile/TipluCaption
	cap.add_theme_font_size_override("font_size", 12)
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
	_btn_points = Button.new()
	_btn_points.text = "Points"
	_btn_points.tooltip_text = "Points table and your current Maal"
	_btn_points.custom_minimum_size = Vector2(130, 0)
	_btn_points.add_theme_font_size_override("font_size", 17)
	_btn_points.custom_minimum_size.y = 50
	_btn_points.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	$UI/ActionBar.add_child(_btn_points)
	_btn_points.pressed.connect(_show_points_dialog)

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
			_flash_status("Drew: %s" % card.display_name(), false)
			_show_drawn_card_popup(card)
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
	if win_panel:
		win_panel.show()
	_update_play_again_button()

func _update_play_again_button() -> void:
	if NetworkManager.is_host():
		btn_play_again.text = "Play Again (everyone)"
		btn_play_again.disabled = false
	elif GameState.is_multiplayer:
		btn_play_again.text = "Waiting for host to start again..."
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
	rtl.custom_minimum_size = Vector2(0, 430)
	rtl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rtl.add_theme_font_size_override("normal_font_size", 15)
	rtl.add_theme_font_size_override("bold_font_size", 15)
	rtl.text = score_sheet_bbcode(results)
	scores_container.add_child(rtl)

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
	var tiplu : CardData = GameState.get_tiplu()
	var me_seen : bool = GameState.get_my_player().has_seen_tiplu
	var cut_done : bool = tiplu != null or GameState.players.any(func(p): return p.has_seen_tiplu)
	if tiplu and me_seen:
		var v := CardView.make(tiplu, Vector2(88, 124))
		v.show_role = true
		slot.add_child(v)
		cap.text = "Jhiplu %s  ·  Poplu %s" % [_jhiplu_label(tiplu), _poplu_label(tiplu)]
	elif cut_done:
		slot.add_child(CardView.make(null, Vector2(88, 124), false))
		cap.text = "Hidden — show your sets to see it"
	else:
		slot.add_child(_empty_slot())
		cap.text = "Not cut yet"

func _empty_slot() -> Panel:
	var e := Panel.new()
	e.size = Vector2(88, 124)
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
	if NetworkManager.is_host():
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
		child.queue_free()
	var hand   : Array[CardData] = GameState.get_my_hand()
	var sorted : Array[CardData] = hand.duplicate()
	# Sort by suit (alternating black / red) then rank; jokers at the end
	var suit_order : Dictionary = {
		CardData.Suit.SPADES: 0, CardData.Suit.HEARTS: 1,
		CardData.Suit.CLUBS: 2, CardData.Suit.DIAMONDS: 3, CardData.Suit.JOKER: 4,
	}
	sorted.sort_custom(func(a: CardData, b: CardData) -> bool:
		var sa : int = suit_order.get(a.suit, 4)
		var sb : int = suit_order.get(b.suit, 4)
		if sa != sb:
			return sa < sb
		return a.rank_value < b.rank_value
	)
	var roles := _show_roles()
	for card in sorted:
		var v := CardView.make(card, Vector2(70, 128))
		v.name = card.unique_id
		v.headroom = 24
		v.interactive = true
		v.show_role = roles
		v.selected = _selected_card_ids.has(card.unique_id)
		var tip := card.display_name()
		if roles and card.role != CardData.Role.NORMAL:
			tip += "  —  " + card.role_label()
		v.tooltip_text = tip
		v.pressed.connect(_on_card_pressed.bind(card.unique_id))
		hand_container.add_child(v)
	_update_hand_label()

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
		c.queue_free()
	var n : int = DeckManager.deck_count()
	if n <= 0:
		slot.add_child(_empty_slot())
		return
	var layers : int = clampi(n / 25 + 1, 1, 4)
	for i in layers:
		var back := CardView.make(null, Vector2(88, 124), false)
		back.position = Vector2(i * 1.5, -i * 2.5)
		slot.add_child(back)
	var cnt := UIKit.pill("%d" % n, Color(0, 0, 0, 0.7), UIKit.GOLD, 13)
	cnt.position = Vector2(56, 98)
	slot.add_child(cnt)
	if deck_count and not GameState.players.is_empty():
		deck_count.text = "%s mode  ·  %d in deck" % [GameConfig.mode_name(), n]

func _update_discard_display() -> void:
	var slot : Control = $UI/TableCenter/PilesRow/DiscardPile/DiscardSlot
	for c in slot.get_children():
		c.queue_free()
	var top : CardData = GameState.top_discard()
	if top:
		var v := CardView.make(top, Vector2(88, 124))
		v.show_role = _show_roles()
		v.dimmed = not GameState.discard_live
		v.tooltip_text = top.display_name()
		slot.add_child(v)
		discard_label.text = "" if GameState.discard_live else "dead — draw from the deck"
	else:
		slot.add_child(_empty_slot())
		discard_label.text = "empty"

func _update_action_buttons() -> void:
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

func _refresh_opponents() -> void:
	if not opponents_area:
		return
	for child in opponents_area.get_children():
		child.queue_free()
	for i in GameState.num_players:
		if i == GameState.local_player:
			continue
		var panel := _make_opponent_panel(i)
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
	vb.add_child(chips)

	# Sets this player has put on the table (everyone can see them)
	var shown_sets : Array[String] = []
	for t in p.tunnelas:  shown_sets.append(_set_text(t))
	for s in p.open_sets: shown_sets.append(_set_text(s))
	for d in p.dublees:   shown_sets.append(_set_text(d))
	if not shown_sets.is_empty():
		var sets_lbl := UIKit.label("  ".join(shown_sets), 11, Color(1, 1, 1, 0.8))
		sets_lbl.custom_minimum_size = Vector2(160, 0)
		vb.add_child(sets_lbl)

	hb.add_child(vb)
	panel.add_child(hb)
	return panel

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
	container.anchor_left   = 0.03
	container.anchor_right  = 0.97
	container.anchor_top    = 0.565
	container.anchor_bottom = 0.65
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
