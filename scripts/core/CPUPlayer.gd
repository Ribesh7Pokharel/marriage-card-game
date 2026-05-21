extends Node

# ═══════════════════════════════════════════════════════
#  CPUPlayer.gd - Simplified reliable AI
#  Uses timer-based actions instead of await chains
# ═══════════════════════════════════════════════════════

enum Difficulty { EASY, MEDIUM, HARD }

@export var player_index : int        = 1
@export var difficulty   : Difficulty = Difficulty.MEDIUM

var _game_state     : Node  = null
var _meld_validator : Node  = null
var _think_timer    : Timer = null
var _known_tiplu    : CardData = null
var _seen_discards  : Array[CardData] = []


func _ready() -> void:
	_game_state     = get_node("/root/GameState")
	_meld_validator = get_node("/root/MeldValidator")

	_think_timer          = Timer.new()
	_think_timer.one_shot = true
	_think_timer.timeout.connect(_execute_action)
	add_child(_think_timer)

	_game_state.turn_changed.connect(_on_turn_changed)
	_game_state.phase_changed.connect(_on_phase_changed)
	_game_state.card_discarded.connect(_on_card_discarded)
	_game_state.tiplu_revealed_to_player.connect(_on_tiplu_revealed)
	_game_state.cut_initiated.connect(_on_cut_initiated)


# ── TURN DETECTION ───────────────────────────────────────
func _on_turn_changed(current: int) -> void:
	if current != player_index:
		return
	if _game_state.phase == GameState.Phase.DRAW or _game_state.phase == GameState.Phase.PLAY:
		_schedule_action(randf_range(0.8, 1.8))


func _on_phase_changed(_new_phase: GameState.Phase) -> void:
	pass  # Handled by cut_initiated signal


func _on_cut_initiated(cutter: int) -> void:
	if cutter != player_index:
		return
	# CPU cuts after short delay
	_schedule_action(1.0)


func _on_tiplu_revealed(p_index: int, tiplu: CardData) -> void:
	if p_index == player_index:
		_known_tiplu = tiplu


func _on_card_discarded(_p: int, card: CardData) -> void:
	if difficulty == Difficulty.HARD:
		_seen_discards.append(card)


func _schedule_action(delay: float) -> void:
	if _think_timer.is_stopped():
		_think_timer.start(delay)


# ── MAIN ACTION ──────────────────────────────────────────
func _execute_action() -> void:
	if _game_state.current_player != player_index:
		# Check if we need to cut
		if _game_state.phase == GameState.Phase.CUT_WINDOW and _game_state.cutter_index == player_index:
			_do_cut()
		return

	match _game_state.phase:
		GameState.Phase.DRAW:
			_do_draw_phase()
		GameState.Phase.PLAY:
			_do_play_phase()
		GameState.Phase.CUT_WINDOW:
			if _game_state.cutter_index == player_index:
				_do_cut()
		GameState.Phase.TUNNELA_WINDOW:
			_check_tunnelas()
			_schedule_action(0.5)


# ── DRAW PHASE ───────────────────────────────────────────
func _do_draw_phase() -> void:
	# First try to open without drawing (DRAW phase open)
	if not _game_state.players[player_index].has_opened:
		var opened : bool = _try_open()
		if opened:
			return  # Cut will trigger via cut_initiated signal

	# Decide draw vs pickup
	if _should_pick_discard():
		_game_state.pick_up_discard(player_index)
	else:
		_game_state.draw_from_deck(player_index)

	# Schedule play phase action
	_schedule_action(0.6)


# ── PLAY PHASE ───────────────────────────────────────────
func _do_play_phase() -> void:
	var my_player : PlayerData = _game_state.players[player_index]

	# Try to open if not opened
	if not my_player.has_opened:
		var opened : bool = _try_open()
		if opened:
			# Must discard before cutting
			_schedule_action(0.5)
			return

	# Try to finish
	if my_player.has_opened and my_player.has_seen_tiplu:
		var finished : bool = _try_finish()
		if finished:
			return

	# Discard
	_do_discard()


# ── CUT ──────────────────────────────────────────────────
func _do_cut() -> void:
	if _game_state.phase != GameState.Phase.CUT_WINDOW:
		return
	if _game_state.cutter_index != player_index:
		return
	print("[CPU%d] Cutting deck..." % player_index)
	if randf() < 0.5:
		_game_state.player_cuts_top(player_index)
	else:
		_game_state.player_cuts_bottom(player_index)


# ── TUNNELA ──────────────────────────────────────────────
func _check_tunnelas() -> void:
	var hand        : Array[CardData] = _game_state.players[player_index].hand
	var face_groups : Dictionary      = _group_by_face(hand)

	for key in face_groups:
		var group : Array = face_groups[key]
		if group.size() >= 3:
			var ids : Array = [
				(group[0] as CardData).unique_id,
				(group[1] as CardData).unique_id,
				(group[2] as CardData).unique_id
			]
			_game_state.declare_tunnela(player_index, ids)
			return


# ── OPEN SETS ─────────────────────────────────────────────
func _try_open() -> bool:
	var hand : Array[CardData] = _game_state.players[player_index].hand.duplicate()

	# Try dublee play (HARD only)
	if difficulty == Difficulty.HARD:
		var dubs : Array = _find_seven_dublees(hand)
		if dubs.size() == 7:
			var ids : Array = dubs.map(
				func(pair: Array): return pair.map(func(c: CardData): return c.unique_id)
			)
			return _game_state.show_dublee_opening(player_index, ids)

	# Find opening sets accounting for tunnelas
	var tunnela_count : int = _game_state.players[player_index].tunnelas.size()
	var sets_needed   : int = 3 - tunnela_count

	if sets_needed <= 0:
		# All sets covered by tunnelas — open with empty sets array
		return _game_state.show_opening_sets(player_index, [])

	var all_sets : Array = _meld_validator.find_opening_sets(hand)
	if all_sets.is_empty():
		return false

	# Find a combination with enough sets
	for combo in all_sets:
		if combo.size() >= sets_needed:
			var best : Array = combo.slice(0, sets_needed)
			var ids  : Array = best.map(
				func(s: Array): return s.map(func(c: CardData): return c.unique_id)
			)
			return _game_state.show_opening_sets(player_index, ids)

	return false


# ── FINISH ────────────────────────────────────────────────
func _try_finish() -> bool:
	var player : PlayerData = _game_state.players[player_index]

	if player.is_dublee_play:
		return _try_finish_dublee()

	var hand   : Array[CardData] = player.hand.duplicate()
	var result : Array           = _find_four_sets(hand)
	if result.is_empty():
		return false

	var ids : Array = result.map(
		func(s: Array): return s.map(func(c: CardData): return c.unique_id)
	)
	return _game_state.declare_finish_sequence(player_index, ids)


func _try_finish_dublee() -> bool:
	var hand        : Array[CardData] = _game_state.players[player_index].hand.duplicate()
	var face_groups : Dictionary      = _group_by_face(hand)

	for key in face_groups:
		var group : Array = face_groups[key]
		if group.size() >= 2:
			var a : CardData = group[0] as CardData
			var b : CardData = group[1] as CardData
			if a.deck_index != b.deck_index and not a.is_wild_joker:
				return _game_state.declare_finish_dublee(player_index, [a.unique_id, b.unique_id])

	return false


# ── DISCARD ───────────────────────────────────────────────
func _do_discard() -> void:
	if _game_state.phase != GameState.Phase.PLAY:
		return
	if _game_state.current_player != player_index:
		return

	var hand : Array[CardData] = _game_state.players[player_index].hand
	if hand.is_empty():
		return

	var card : CardData = _choose_discard(hand)
	if card:
		print("[CPU%d] Discarding %s" % [player_index, card.display_name()])
		_game_state.discard_card(player_index, card.unique_id)


func _should_pick_discard() -> bool:
	var top : CardData = _game_state.top_discard()
	if not top:
		return false
	if difficulty == Difficulty.EASY:
		return randf() < 0.2
	return _card_is_useful(top)


func _card_is_useful(card: CardData) -> bool:
	var hand : Array[CardData] = _game_state.players[player_index].hand

	if card.is_wild_joker:
		return true

	if _known_tiplu and card.role in [CardData.Role.TIPLU, CardData.Role.ALTER]:
		return true

	for h in hand:
		if h.suit == card.suit and not h.is_wild_joker:
			if abs(h.rank_value - card.rank_value) <= 2:
				return true
		if h.same_face_as(card) and h.deck_index != card.deck_index:
			return true

	return false


func _choose_discard(hand: Array[CardData]) -> CardData:
	if difficulty == Difficulty.EASY:
		return hand[randi() % hand.size()]

	var worst       : CardData = null
	var worst_score : float    = INF

	for card in hand:
		var score : float = _card_score(card, hand)
		if score < worst_score:
			worst_score = score
			worst       = card

	return worst


func _card_score(card: CardData, hand: Array[CardData]) -> float:
	if card.is_wild_joker:         return 100.0
	if card.role == CardData.Role.TIPLU:  return 90.0
	if card.role == CardData.Role.ALTER:  return 85.0
	if card.role == CardData.Role.JHIPLU: return 70.0
	if card.role == CardData.Role.POPLU:  return 70.0

	var score : float = 0.0
	for other in hand:
		if other.unique_id == card.unique_id: continue
		if other.suit == card.suit and not other.is_wild_joker:
			var diff : int = abs(other.rank_value - card.rank_value)
			if diff <= 2:
				score += (3.0 - float(diff)) * 10.0
		if other.same_face_as(card) and other.deck_index != card.deck_index:
			score += 20.0

	score += (1.0 - abs(float(card.rank_value - 7) / 7.0)) * 5.0
	return score


func _find_four_sets(hand: Array[CardData]) -> Array:
	var remaining  : Array[CardData] = hand.duplicate()
	var found_sets : Array           = []

	for _i in 4:
		if remaining.size() < 3:
			break
		var found : Array[CardData] = _find_one_set(remaining)
		if found.is_empty():
			break
		found_sets.append(found)
		for card in found:
			remaining.erase(card)

	if found_sets.size() == 4 and remaining.size() >= 1:
		return found_sets
	return []


func _find_one_set(hand: Array[CardData]) -> Array[CardData]:
	var n : int = hand.size()
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var combo : Array[CardData] = [hand[i], hand[j], hand[k]]
				var result : MeldValidator.ValidationResult = _meld_validator.validate(combo, true)
				if result.is_valid:
					return combo
	return []


func _find_seven_dublees(hand: Array[CardData]) -> Array:
	var groups : Dictionary = _group_by_face(hand)
	var dublees : Array     = []

	for key in groups:
		var group : Array = groups[key]
		if group.size() >= 2:
			var a : CardData = group[0] as CardData
			var b : CardData = group[1] as CardData
			if a.deck_index != b.deck_index and not a.is_wild_joker:
				dublees.append([a, b])
				if dublees.size() == 7:
					return dublees
	return dublees


func _group_by_face(hand: Array[CardData]) -> Dictionary:
	var groups : Dictionary = {}
	for card in hand:
		if card.is_wild_joker:
			continue
		var key : String = "%d_%d" % [card.rank, card.suit]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(card)
	return groups
