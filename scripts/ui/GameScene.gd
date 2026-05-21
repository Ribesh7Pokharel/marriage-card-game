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

# ══════════════════════════════════════════════════════════
#  SETUP
# ══════════════════════════════════════════════════════════
func _ready() -> void:
	_connect_signals()
	_connect_buttons()
	_hide_all_panels()
	_spawn_cpu_players()
	_start_game()

func _start_game() -> void:
	GameState.start_game(
		GameState.num_players,
		GameState.is_multiplayer,
		GameState.game_mode,
		GameState.rate_per_point
	)

func _spawn_cpu_players() -> void:
	for i in range(1, GameState.num_players):
		var cpu : Node   = load("res://scripts/core/CPUPlayer.gd").new()
		cpu.set("player_index", i)
		add_child(cpu)
		_cpu_players.append(cpu)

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
		if tunnela_panel:
			tunnela_panel.show()

func _show_choice_card_popup(card: CardData) -> void:
	# Show the choice card prominently when game starts
	var popup       := PanelContainer.new()
	popup.name      = "ChoiceCardPopup"
	popup.z_index   = 100

	var sb := StyleBoxFlat.new()
	sb.bg_color            = Color.WHITE
	sb.border_width_left   = 4
	sb.border_width_top    = 4
	sb.border_width_right  = 4
	sb.border_width_bottom = 4
	sb.border_color        = Color(0.961, 0.651, 0.137)
	sb.corner_radius_top_left     = 12
	sb.corner_radius_top_right    = 12
	sb.corner_radius_bottom_right = 12
	sb.corner_radius_bottom_left  = 12
	sb.content_margin_left   = 24
	sb.content_margin_right  = 24
	sb.content_margin_top    = 20
	sb.content_margin_bottom = 20
	popup.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "✦ Choice Card ✦"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.961, 0.651, 0.137))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var card_lbl := Label.new()
	card_lbl.text = "%s
%s" % [card.rank_label(), card.suit_symbol()]
	card_lbl.add_theme_font_size_override("font_size", 48)
	card_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	if card.is_wild_joker:
		card_lbl.add_theme_color_override("font_color", Color(0.5, 0.0, 0.8))
	elif card.is_red:
		card_lbl.add_theme_color_override("font_color", Color(0.8, 0.05, 0.05))
	else:
		card_lbl.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05))

	var sub := Label.new()
	sub.text = "This card starts the discard pile"
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	vb.add_child(title)
	vb.add_child(card_lbl)
	vb.add_child(sub)
	popup.add_child(vb)

	$UI.add_child(popup)
	popup.set_anchors_preset(Control.PRESET_CENTER)

	# Show for 2.5 seconds then fade
	popup.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(popup, "modulate:a", 1.0, 0.3)
	t.tween_interval(2.5)
	t.tween_property(popup, "modulate:a", 0.0, 0.4)
	t.tween_callback(popup.queue_free)

func _on_turn_changed(player_index: int) -> void:
	_update_top_bar()
	_update_action_buttons()
	_refresh_opponents()
	var pname : String = GameState.players[player_index].player_name
	if player_index == GameState.local_player:
		_flash_status("Your turn! Draw a card or show sets.", false)
	else:
		_flash_status("%s is thinking..." % pname, false)

func _on_phase_changed(new_phase: GameState.Phase) -> void:
	_update_action_buttons()
	_update_top_bar()
	if cut_panel:
		cut_panel.visible = (new_phase == GameState.Phase.CUT_WINDOW)
	if tunnela_panel:
		tunnela_panel.visible = (new_phase == GameState.Phase.TUNNELA_WINDOW)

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
	_flash_status(message, is_error)

func _on_tunnela_declared(player_index: int, _tunnela: Array) -> void:
	if player_index == GameState.local_player:
		_refresh_hand()
		_refresh_floor_sets()
	_refresh_opponents()

func _on_player_opened(player_index: int, _sets: Array) -> void:
	_refresh_opponents()
	if player_index == GameState.local_player:
		_refresh_hand()
		_refresh_floor_sets()

func _on_tiplu_revealed(player_index: int, tiplu: CardData) -> void:
	if player_index == GameState.local_player:
		if tiplu_label:
			tiplu_label.text = "Tiplu: %s  Jhiplu: %s  Poplu: %s" % [
				tiplu.display_name(),
				_jhiplu_label(tiplu),
				_poplu_label(tiplu)
			]
			tiplu_label.show()
		_refresh_hand()
		_refresh_floor_sets()
		_flash_status("Your Tiplu is %s!" % tiplu.display_name(), false)
	else:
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
		cut_label.text = "Choose a pile to cut:"
	if btn_cut_left:
		btn_cut_left.text  = "Left\n(%d)" % top_count
	if btn_cut_right:
		btn_cut_right.text = "Right\n(%d)" % bottom_count

func _on_game_won(_winner_index: int, _scores: Array) -> void:
	if win_panel:
		win_panel.show()

func _on_scores_calculated(results: Array) -> void:
	if not scores_container:
		return
	for child in scores_container.get_children():
		child.queue_free()
	for result in results:
		var lbl      := Label.new()
		var net      : int    = result["net_payment"]
		var seen_str : String = "(seen)" if result["has_seen"] else "(unseen)"

		if result["is_winner"]:
			if net >= 0:
				lbl.text = "🏆 %s %s — %d pts — WINS +%d pts" % [
					result["player_name"], seen_str, result["card_points"], net
				]
				lbl.add_theme_color_override("font_color", Color(0.961, 0.651, 0.137))
			else:
				# Winner has to pay out because opponents had more valuable cards!
				lbl.text = "🏆 %s %s — %d pts — wins but pays %d pts" % [
					result["player_name"], seen_str, result["card_points"], abs(net)
				]
				lbl.add_theme_color_override("font_color", Color(1.0, 0.6, 0.2))
		else:
			if net > 0:
				lbl.text = "%s %s — %d pts — pays %d pts" % [
					result["player_name"], seen_str, result["card_points"], net
				]
				lbl.add_theme_color_override("font_color", Color(0.9, 0.3, 0.3))
			else:
				# This player RECEIVES money even though they didn't win
				lbl.text = "%s %s — %d pts — receives %d pts" % [
					result["player_name"], seen_str, result["card_points"], abs(net)
				]
				lbl.add_theme_color_override("font_color", Color(0.2, 0.8, 0.3))

		lbl.add_theme_font_size_override("font_size", 14)
		scores_container.add_child(lbl)
	if win_label:
		for r in results:
			if r["is_winner"]:
				win_label.text = "%s Wins! 🎉" % r["player_name"]
				break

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
	GameState.end_tunnela_window()
	if tunnela_panel: tunnela_panel.hide()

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
	# Minimum cards depends on tunnelas shown
	var tunnela_count : int = GameState.get_my_player().tunnelas.size()
	var sets_needed   : int = 3 - tunnela_count
	var min_cards     : int = sets_needed * 3

	if selected_count < min_cards or selected_count % 3 != 0:
		if tunnela_count > 0:
			_flash_status("You have %d tunnela(s)! Select %d more sequence(s) (%d cards)." % [
				tunnela_count, sets_needed, min_cards
			], true)
		else:
			_flash_status("Select cards in groups of 3 (min 9) for sequences, or exactly 14 for Dublee!", true)
		return

	var seq_sets : Array = []
	var seq_ids  : Array = _selected_card_ids.duplicate()
	while seq_ids.size() >= 3:
		seq_sets.append(seq_ids.slice(0, 3))
		seq_ids = seq_ids.slice(3)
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
		if _selected_card_ids.size() < 12:
			_flash_status("Select 12 cards (4 sets of 3) to finish!", true)
			return
		var finish_sets : Array = []
		var finish_ids  : Array = _selected_card_ids.duplicate()
		while finish_ids.size() >= 3:
			finish_sets.append(finish_ids.slice(0, 3))
			finish_ids = finish_ids.slice(3)
		GameState.declare_finish_sequence(GameState.local_player, finish_sets)

func _on_discard_pressed() -> void:
	if _selected_card_ids.size() != 1:
		_flash_status("Select exactly 1 card to discard!", true)
		return
	var ok : bool = GameState.discard_card(GameState.local_player, _selected_card_ids[0])
	if ok:
		_clear_selection()

func _on_hint_pressed() -> void:
	var hand : Array[CardData] = GameState.get_my_hand()
	var sets  : Array          = MeldValidator.find_opening_sets(hand)
	if sets.is_empty():
		_flash_status("No obvious opening sets found — keep drawing!", false)
		return
	_clear_selection()
	for set_cards in sets[0]:
		for card in set_cards:
			var c : CardData = card as CardData
			if not _selected_card_ids.has(c.unique_id):
				_selected_card_ids.append(c.unique_id)
	_refresh_hand()
	_flash_status("Hint: try the highlighted cards!", false)

func _on_quit() -> void:
	get_tree().change_scene_to_file("res://scenes/screens/MainMenu.tscn")

func _on_play_again() -> void:
	get_tree().change_scene_to_file("res://scenes/screens/MainMenu.tscn")

# ══════════════════════════════════════════════════════════
#  HAND RENDERING
# ══════════════════════════════════════════════════════════
func _refresh_hand() -> void:
	if not hand_container:
		return
	for child in hand_container.get_children():
		child.queue_free()
	var hand   : Array[CardData] = GameState.get_my_hand()
	var sorted : Array[CardData] = hand.duplicate()
	# Sort: alternating black-red-black-red by interleaving suits
	# Suit order: SPADES(black)=0, HEARTS(red)=1, CLUBS(black)=3, DIAMONDS(red)=2
	# Remap to: SPADES=0, HEARTS=1, CLUBS=2, DIAMONDS=3 for alternating
	sorted.sort_custom(func(a: CardData, b: CardData) -> bool:
		# Jokers always go to the end
		if a.is_wild_joker and not b.is_wild_joker: return false
		if b.is_wild_joker and not a.is_wild_joker: return true
		# Alternate: black suits (Spades=0, Clubs=2) and red suits (Hearts=1, Diamonds=3)
		var suit_order : Dictionary = {
			CardData.Suit.SPADES:   0,
			CardData.Suit.HEARTS:   1,
			CardData.Suit.CLUBS:    2,
			CardData.Suit.DIAMONDS: 3,
			CardData.Suit.JOKER:    4
		}
		var sa : int = suit_order.get(a.suit, 4)
		var sb : int = suit_order.get(b.suit, 4)
		if sa != sb:
			return sa < sb
		return a.rank_value < b.rank_value
	)
	for card in sorted:
		var btn := _make_card_button(card)
		hand_container.add_child(btn)
	if hand_label:
		hand_label.text = "Your Hand (%d cards)" % hand.size()

func _make_card_button(card: CardData) -> Button:
	var btn                 := Button.new()
	btn.name                = card.unique_id
	btn.custom_minimum_size = Vector2(56, 80)
	var is_selected : bool  = _selected_card_ids.has(card.unique_id)

	# White card background
	var sb := StyleBoxFlat.new()
	sb.corner_radius_top_left     = 6
	sb.corner_radius_top_right    = 6
	sb.corner_radius_bottom_right = 6
	sb.corner_radius_bottom_left  = 6
	sb.content_margin_left        = 4
	sb.content_margin_right       = 4
	sb.content_margin_top         = 4
	sb.content_margin_bottom      = 4
	sb.bg_color                   = Color.WHITE
	if is_selected:
		sb.border_width_left   = 3
		sb.border_width_top    = 3
		sb.border_width_right  = 3
		sb.border_width_bottom = 3
		sb.border_color        = Color(0.961, 0.651, 0.137)
	else:
		sb.border_width_left   = 1
		sb.border_width_top    = 1
		sb.border_width_right  = 1
		sb.border_width_bottom = 1
		sb.border_color        = Color(0.3, 0.3, 0.3, 0.5)

	btn.add_theme_stylebox_override("normal",   sb)
	btn.add_theme_stylebox_override("hover",    sb)
	btn.add_theme_stylebox_override("pressed",  sb)
	btn.add_theme_stylebox_override("focus",    sb)
	btn.add_theme_stylebox_override("disabled", sb)

	# Card text
	btn.text = "%s\n%s" % [card.rank_label(), card.suit_symbol()]
	btn.add_theme_font_size_override("font_size", 14)

	if card.is_wild_joker:
		btn.add_theme_color_override("font_color", Color(0.5, 0.0, 0.8))
	elif card.is_red:
		btn.add_theme_color_override("font_color", Color(0.8, 0.05, 0.05))
	else:
		btn.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05))

	# Role badge
	if card.role != CardData.Role.NORMAL and card.role != CardData.Role.WILD_JOKER:
		btn.text += "\n[%s]" % card.role_label()
		btn.add_theme_color_override("font_color", Color(0.7, 0.4, 0.0))

	# Lift selected cards up
	if is_selected:
		btn.position.y = -20

	btn.pressed.connect(_on_card_pressed.bind(card.unique_id))
	return btn

func _on_card_pressed(uid: String) -> void:
	if not GameState.is_my_turn():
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
	_refresh_hand()

func _clear_selection() -> void:
	_selected_card_ids.clear()
	_refresh_hand()

# ══════════════════════════════════════════════════════════
#  UI UPDATES
# ══════════════════════════════════════════════════════════
func _update_top_bar() -> void:
	if turn_label:
		if GameState.is_my_turn():
			turn_label.text = "🟢 Your Turn"
			turn_label.add_theme_color_override("font_color", Color(0.961, 0.651, 0.137))
		else:
			var p : PlayerData = GameState.players[GameState.current_player]
			turn_label.text = "⏳ %s" % p.player_name
			turn_label.add_theme_color_override("font_color", Color(0.66, 0.85, 0.70))
	if phase_label:
		phase_label.text = GameState.phase_label()
	_update_deck_display()

func _update_deck_display() -> void:
	if deck_count:
		deck_count.text = "Deck: %d" % DeckManager.deck_count()
	if btn_draw_deck:
		btn_draw_deck.text = "🂠\nDraw\n(%d)" % DeckManager.deck_count()

func _update_discard_display() -> void:
	var top : CardData = GameState.top_discard()
	if not discard_label:
		return

	# Style as white card
	var sb := StyleBoxFlat.new()
	sb.corner_radius_top_left     = 6
	sb.corner_radius_top_right    = 6
	sb.corner_radius_bottom_right = 6
	sb.corner_radius_bottom_left  = 6
	sb.content_margin_left        = 8
	sb.content_margin_right       = 8
	sb.content_margin_top         = 8
	sb.content_margin_bottom      = 8

	if top:
		sb.bg_color            = Color.WHITE
		sb.border_width_left   = 1
		sb.border_width_top    = 1
		sb.border_width_right  = 1
		sb.border_width_bottom = 1
		sb.border_color        = Color(0.3, 0.3, 0.3, 0.5)
		var card_text : String = "%s\n%s" % [top.rank_label(), top.suit_symbol()]
		if top.role != CardData.Role.NORMAL:
			card_text += "\n[%s]" % top.role_label()
		discard_label.text = card_text
		if top.is_wild_joker:
			discard_label.add_theme_color_override("font_color", Color(0.5, 0.0, 0.8))
		elif top.is_red:
			discard_label.add_theme_color_override("font_color", Color(0.8, 0.05, 0.05))
		else:
			discard_label.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05))
	else:
		sb.bg_color            = Color(0.15, 0.15, 0.15, 0.3)
		sb.border_width_left   = 1
		sb.border_width_top    = 1
		sb.border_width_right  = 1
		sb.border_width_bottom = 1
		sb.border_color        = Color(1, 1, 1, 0.15)
		discard_label.text = "empty"
		discard_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))

	discard_label.add_theme_stylebox_override("normal", sb)

func _update_action_buttons() -> void:
	var my_turn    : bool       = GameState.is_my_turn()
	var play_phase : bool       = GameState.phase == GameState.Phase.PLAY
	var draw_phase : bool       = GameState.phase == GameState.Phase.DRAW
	var player     : PlayerData = GameState.get_my_player()

	if btn_draw_deck: btn_draw_deck.disabled = not (my_turn and draw_phase)
	if btn_draw_disc: btn_draw_disc.disabled  = not (my_turn and draw_phase)
	if btn_discard:   btn_discard.disabled    = not (my_turn and play_phase)
	if btn_hint:      btn_hint.disabled       = not my_turn
	if btn_open_sets:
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
	var p     : PlayerData    = GameState.players[player_index]
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(140, 80)

	var sb := StyleBoxFlat.new()
	sb.bg_color            = Color(0, 0, 0, 0.3)
	sb.border_width_left   = 1
	sb.border_width_top    = 1
	sb.border_width_right  = 1
	sb.border_width_bottom = 1
	sb.border_color        = Color(0.961, 0.651, 0.137, 0.6) if GameState.current_player == player_index else Color(1, 1, 1, 0.15)
	sb.corner_radius_top_left     = 10
	sb.corner_radius_top_right    = 10
	sb.corner_radius_bottom_right = 10
	sb.corner_radius_bottom_left  = 10
	sb.content_margin_left        = 10
	sb.content_margin_right       = 10
	sb.content_margin_top         = 8
	sb.content_margin_bottom      = 8
	panel.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)

	var name_lbl := Label.new()
	name_lbl.text = p.player_name
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color",
		Color(0.961, 0.651, 0.137) if GameState.current_player == player_index else Color(0.66, 0.85, 0.70)
	)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var cards_lbl := Label.new()
	cards_lbl.text = "%d cards" % p.hand_count()
	cards_lbl.add_theme_font_size_override("font_size", 12)
	cards_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	cards_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var status_parts : Array[String] = []
	if p.has_opened:     status_parts.append("Opened")
	if p.has_seen_tiplu: status_parts.append("Seen Tiplu")
	if p.is_dublee_play: status_parts.append("Dublee")
	if not p.tunnelas.is_empty(): status_parts.append("Tunnela!")

	var status_lbl := Label.new()
	status_lbl.text = " | ".join(status_parts) if not status_parts.is_empty() else "Playing"
	status_lbl.add_theme_font_size_override("font_size", 11)
	status_lbl.add_theme_color_override("font_color", Color(0.961, 0.651, 0.137, 0.8))
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	vb.add_child(name_lbl)
	vb.add_child(cards_lbl)
	vb.add_child(status_lbl)
	panel.add_child(vb)
	return panel

# ── FLOOR SETS DISPLAY ───────────────────────────────────
func _refresh_floor_sets() -> void:
	var existing := $UI.get_node_or_null("FloorSets")
	if existing:
		existing.queue_free()

	var player : PlayerData = GameState.get_my_player()
	var all_sets : Array = []

	# Tunnelas first, then open sets
	for t in player.tunnelas:
		all_sets.append({"cards": t, "type": "Tunnela"})
	for s in player.open_sets:
		all_sets.append({"cards": s, "type": "Set"})

	if all_sets.is_empty():
		return

	var container := VBoxContainer.new()
	container.name = "FloorSets"
	container.z_index = 10
	container.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	container.position = Vector2(170, 350)

	var title := Label.new()
	title.text = "Your Floor Sets:"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.961, 0.651, 0.137))
	container.add_child(title)

	for set_info in all_sets:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)

		var type_lbl := Label.new()
		type_lbl.text = set_info["type"] + ":"
		type_lbl.add_theme_font_size_override("font_size", 11)
		type_lbl.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		type_lbl.custom_minimum_size = Vector2(55, 0)
		row.add_child(type_lbl)

		var set_cards : Array = set_info["cards"]
		for card in set_cards:
			var c   : CardData = card as CardData
			var btn := PanelContainer.new()
			btn.custom_minimum_size = Vector2(40, 56)

			var sb := StyleBoxFlat.new()
			sb.bg_color = Color.WHITE
			sb.border_width_left   = 1
			sb.border_width_top    = 1
			sb.border_width_right  = 1
			sb.border_width_bottom = 1
			sb.border_color = Color(0.3, 0.3, 0.3, 0.5)
			sb.corner_radius_top_left      = 4
			sb.corner_radius_top_right     = 4
			sb.corner_radius_bottom_left   = 4
			sb.corner_radius_bottom_right  = 4
			sb.content_margin_left   = 4
			sb.content_margin_right  = 4
			sb.content_margin_top    = 2
			sb.content_margin_bottom = 2
			btn.add_theme_stylebox_override("panel", sb)

			var lbl := Label.new()
			lbl.text = "%s
%s" % [c.rank_label(), c.suit_symbol()]
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

			if c.is_wild_joker:
				lbl.add_theme_color_override("font_color", Color(0.5, 0.0, 0.8))
			elif c.is_red:
				lbl.add_theme_color_override("font_color", Color(0.8, 0.05, 0.05))
			else:
				lbl.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05))

			if c.role != CardData.Role.NORMAL and c.role != CardData.Role.WILD_JOKER:
				lbl.text += "
[%s]" % c.role_label()
				lbl.add_theme_color_override("font_color", Color(0.7, 0.4, 0.0))

			btn.add_child(lbl)
			row.add_child(btn)

		container.add_child(row)

	$UI.add_child(container)

# ── DRAWN CARD POPUP ─────────────────────────────────────
func _show_drawn_card_popup(card: CardData) -> void:
	# Create a temporary card popup in the center of the screen
	var popup       := PanelContainer.new()
	popup.name      = "DrawnCardPopup"
	popup.z_index   = 100

	var sb := StyleBoxFlat.new()
	sb.bg_color            = Color.WHITE
	sb.border_width_left   = 3
	sb.border_width_top    = 3
	sb.border_width_right  = 3
	sb.border_width_bottom = 3
	sb.border_color        = Color(0.961, 0.651, 0.137)
	sb.corner_radius_top_left     = 12
	sb.corner_radius_top_right    = 12
	sb.corner_radius_bottom_right = 12
	sb.corner_radius_bottom_left  = 12
	sb.content_margin_left   = 20
	sb.content_margin_right  = 20
	sb.content_margin_top    = 20
	sb.content_margin_bottom = 20
	popup.add_theme_stylebox_override("panel", sb)

	var vb  := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)

	var title := Label.new()
	title.text = "Card Drawn!"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var card_lbl := Label.new()
	card_lbl.text = "%s
%s" % [card.rank_label(), card.suit_symbol()]
	card_lbl.add_theme_font_size_override("font_size", 36)
	card_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	if card.is_wild_joker:
		card_lbl.add_theme_color_override("font_color", Color(0.5, 0.0, 0.8))
	elif card.is_red:
		card_lbl.add_theme_color_override("font_color", Color(0.8, 0.05, 0.05))
	else:
		card_lbl.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05))

	if card.role != CardData.Role.NORMAL:
		var role_lbl := Label.new()
		role_lbl.text = "[%s]" % card.role_label()
		role_lbl.add_theme_font_size_override("font_size", 16)
		role_lbl.add_theme_color_override("font_color", Color(0.961, 0.651, 0.137))
		role_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(role_lbl)

	vb.add_child(title)
	vb.add_child(card_lbl)
	popup.add_child(vb)

	# Add to UI layer and center it
	$UI.add_child(popup)
	popup.set_anchors_preset(Control.PRESET_CENTER)

	# Animate: fade in then fade out
	popup.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(popup, "modulate:a", 1.0, 0.2)
	t.tween_interval(1.2)
	t.tween_property(popup, "modulate:a", 0.0, 0.3)
	t.tween_callback(popup.queue_free)

# ── STATUS FLASH ─────────────────────────────────────────
func _flash_status(message: String, is_error: bool) -> void:
	if not status_label:
		return
	status_label.text = message
	status_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.4, 0.4) if is_error else Color.WHITE
	)
	if _status_tween:
		_status_tween.kill()
	_status_tween = create_tween()
	_status_tween.tween_interval(4.0)
	_status_tween.tween_property(status_label, "modulate:a", 0.5, 0.5)
	_status_tween.tween_property(status_label, "modulate:a", 1.0, 0.1)

# ── HELPERS ──────────────────────────────────────────────
func _jhiplu_label(tiplu: CardData) -> String:
	var rank : int = tiplu.rank_value - 1
	if rank <= 0: rank = 13  # Ace-1 = King
	return CardData.RANK_LABELS[rank as CardData.Rank] + tiplu.suit_symbol()

func _poplu_label(tiplu: CardData) -> String:
	var rank : int = tiplu.rank_value + 1
	if rank >= 14: rank = 1  # King+1 = Ace
	return CardData.RANK_LABELS[rank as CardData.Rank] + tiplu.suit_symbol()
