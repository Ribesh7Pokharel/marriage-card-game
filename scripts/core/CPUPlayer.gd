extends Node
class_name CPUPlayer

# ═══════════════════════════════════════════════════════
#  CPUPlayer.gd - AI brain for computer opponents.
#  Three difficulty levels: EASY, MEDIUM, HARD
# ═══════════════════════════════════════════════════════

enum Difficulty { EASY, MEDIUM, HARD }

@export var player_index : int        = 1
@export var difficulty   : Difficulty = Difficulty.MEDIUM

const THINK_TIME_MIN : float = 0.8
const THINK_TIME_MAX : float = 2.0

var _game_state     : Node  = null
var _meld_validator : Node  = null
var _think_timer    : Timer = null
var _is_thinking    : bool  = false

var _seen_discards  : Array[CardData] = []
var _known_tiplu    : CardData        = null


func _ready() -> void:
	_game_state     = get_node("/root/GameState")
	_meld_validator = get_node("/root/MeldValidator")

	_think_timer          = Timer.new()
	_think_timer.one_shot = true
	_think_timer.timeout.connect(_execute_turn)
	add_child(_think_timer)

	_game_state.turn_changed.connect(_on_turn_changed)
	_game_state.card_discarded.connect(_on_card_discarded)
	_game_state.tiplu_revealed_to_player.connect(_on_tiplu_revealed)


func _on_turn_changed(current: int) -> void:
	if current != player_index:
		return
	# Trigger on DRAW phase (normal turn) OR PLAY phase (after cut)
	if _game_state.phase != GameState.Phase.DRAW and _game_state.phase != GameState.Phase.PLAY:
		return

	if _is_thinking:
		return

	var think_time : float = randf_range(THINK_TIME_MIN, THINK_TIME_MAX)
	if difficulty == Difficulty.EASY:
		think_time *= 0.5
	elif difficulty == Difficulty.HARD:
		think_time *= 1.3

	_is_thinking = true
	_think_timer.start(think_time)


func _execute_turn() -> void:
	if _game_state.current_player != player_index:
		return

	_is_thinking = false

	# Draw phase
	_do_draw()
	await get_tree().create_timer(0.6).timeout

	# Check phase again after draw
	if _game_state.current_player != player_index:
		return

	if _game_state.phase == GameState.Phase.TUNNELA_WINDOW:
		_check_tunnelas()
		return

	var my_player : PlayerData = _game_state.players[player_index]

	# Try to open if not opened yet (works in both DRAW and PLAY phase)
	if not my_player.has_opened:
		if _game_state.phase == GameState.Phase.PLAY or _game_state.phase == GameState.Phase.DRAW:
			var opened : bool = _try_open()
			if opened:
				# RULE: Must discard before cutting
				# Game is now in PLAY phase waiting for discard
				await get_tree().create_timer(0.5).timeout
				_do_discard()
				# Cut happens automatically after discard in GameState
				return

	# Try to finish if opened and seen tiplu
	if my_player.has_opened and my_player.has_seen_tiplu:
		if _game_state.phase == GameState.Phase.PLAY:
			var finished : bool = _try_finish()
			if finished:
				return

	# Discard to end turn
	if _game_state.phase == GameState.Phase.PLAY:
		await get_tree().create_timer(0.3).timeout
		_do_discard()


func _do_draw() -> void:
	if _game_state.phase != GameState.Phase.DRAW:
		return
	# FIX: explicit bool type
	var should_pick : bool = _decide_pick_discard()
	if should_pick:
		_game_state.pick_up_discard(player_index)
	else:
		_game_state.draw_from_deck(player_index)


func _decide_pick_discard() -> bool:
	var top : CardData = _game_state.top_discard()
	if not top:
		return false

	match difficulty:
		Difficulty.EASY:
			return randf() < 0.2
		Difficulty.MEDIUM:
			return _card_is_useful(top)
		Difficulty.HARD:
			if not _card_is_useful(top):
				return false
			return true
		_:
			return false


func _card_is_useful(card: CardData) -> bool:
	var hand : Array[CardData] = _game_state.players[player_index].hand

	if card.is_wild_joker:
		return true

	if _known_tiplu:
		if card.role in [CardData.Role.TIPLU, CardData.Role.ALTER, CardData.Role.WILD_JOKER]:
			return true

	for hand_card in hand:
		if hand_card.suit == card.suit and not hand_card.is_wild_joker:
			var diff : int = abs(hand_card.rank_value - card.rank_value)
			if diff == 1:
				return true

	for hand_card in hand:
		if hand_card.same_face_as(card) and hand_card.deck_index != card.deck_index:
			return true

	return false


func _check_tunnelas() -> void:
	var hand : Array[CardData] = _game_state.players[player_index].hand
	var face_groups : Dictionary = _group_by_face(hand)

	for key in face_groups:
		var group : Array = face_groups[key]
		if group.size() == 3:
			var ids : Array = group.map(func(c: CardData): return c.unique_id)
			_game_state.declare_tunnela(player_index, ids)


func _try_open() -> bool:
	var hand : Array[CardData] = _game_state.players[player_index].hand.duplicate()

	if difficulty == Difficulty.HARD:
		var dublee_result : Array = _find_seven_dublees(hand)
		if dublee_result.size() == 7:
			var dublee_ids : Array = dublee_result.map(
				func(pair: Array): return pair.map(func(c: CardData): return c.unique_id)
			)
			return _game_state.show_dublee_opening(player_index, dublee_ids)

	var sets : Array = _meld_validator.find_opening_sets(hand)
	if sets.is_empty():
		return false

	var best_sets : Array = _pick_best_opening(sets)
	if best_sets.is_empty():
		return false

	var set_ids : Array = best_sets.map(
		func(set_cards: Array): return set_cards.map(func(c: CardData): return c.unique_id)
	)
	return _game_state.show_opening_sets(player_index, set_ids)


func _pick_best_opening(all_sets: Array) -> Array:
	if all_sets.is_empty():
		return []

	if difficulty == Difficulty.EASY:
		return all_sets[0]

	var best_score : float = -1.0
	var best       : Array = []

	for combo in all_sets:
		var score : float = _score_opening_combo(combo)
		if score > best_score:
			best_score = score
			best       = combo

	return best


func _score_opening_combo(combo: Array) -> float:
	var score : float = 0.0
	for set_cards in combo:
		for card in set_cards:
			var c : CardData = card as CardData
			if c.role == CardData.Role.NORMAL:
				score += 2.0
			else:
				score -= 3.0
	return score


func _do_cut() -> void:
	# Cut is now handled by _cpu_do_cut_now via timer
	# This function kept for compatibility
	pass


func _try_finish() -> bool:
	var player : PlayerData = _game_state.players[player_index]
	if player.is_dublee_play:
		return _try_finish_dublee()
	return _try_finish_sequence()


func _try_finish_sequence() -> bool:
	var hand : Array[CardData] = _game_state.players[player_index].hand.duplicate()
	var result : Array = _find_four_sets(hand)
	if result.is_empty():
		return false

	var set_ids : Array = result.map(
		func(set_cards: Array): return set_cards.map(func(c: CardData): return c.unique_id)
	)
	return _game_state.declare_finish_sequence(player_index, set_ids)


func _try_finish_dublee() -> bool:
	var hand : Array[CardData] = _game_state.players[player_index].hand.duplicate()
	var face_groups : Dictionary = _group_by_face(hand)

	for key in face_groups:
		var group : Array = face_groups[key]
		if group.size() >= 2:
			var a : CardData = group[0] as CardData
			var b : CardData = group[1] as CardData
			if a.deck_index != b.deck_index and not a.is_wild_joker:
				var ids : Array = [a.unique_id, b.unique_id]
				return _game_state.declare_finish_dublee(player_index, ids)

	return false


func _find_four_sets(hand: Array[CardData]) -> Array:
	var remaining : Array[CardData] = hand.duplicate()
	var found_sets : Array = []

	for _attempt in 4:
		if remaining.size() < 3:
			break
		var set_found : Array[CardData] = _find_one_set(remaining, true)
		if set_found.is_empty():
			break
		found_sets.append(set_found)
		for card in set_found:
			remaining.erase(card)

	if found_sets.size() == 4 and remaining.size() >= 1:
		return found_sets

	return []


func _find_one_set(hand: Array[CardData], tiplu_seen: bool) -> Array[CardData]:
	var n : int = hand.size()
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var combo : Array[CardData] = [hand[i], hand[j], hand[k]]
				var result : MeldValidator.ValidationResult = _meld_validator.validate(combo, tiplu_seen)
				if result.is_valid:
					return combo
	return []


func _find_seven_dublees(hand: Array[CardData]) -> Array:
	var groups : Dictionary = _group_by_face(hand)
	var dublees : Array = []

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


func _do_discard() -> void:
	if _game_state.phase != GameState.Phase.PLAY:
		push_warning("[CPU%d] Cannot discard - wrong phase: %s" % [player_index, _game_state.phase])
		return
	if _game_state.current_player != player_index:
		push_warning("[CPU%d] Cannot discard - not our turn" % player_index)
		return
	var hand : Array[CardData] = _game_state.players[player_index].hand
	if hand.is_empty():
		return
	var card_to_discard : CardData = _choose_discard(hand)
	if card_to_discard:
		print("[CPU%d] Discarding %s" % [player_index, card_to_discard.display_name()])
		_game_state.discard_card(player_index, card_to_discard.unique_id)


func _choose_discard(hand: Array[CardData]) -> CardData:
	match difficulty:
		Difficulty.EASY:
			return hand[randi() % hand.size()]
		Difficulty.MEDIUM:
			return _find_worst_card(hand)
		Difficulty.HARD:
			return _find_strategic_discard(hand)
		_:
			return hand[0]


func _find_worst_card(hand: Array[CardData]) -> CardData:
	var worst       : CardData = null
	var worst_score : float    = INF
	for card in hand:
		var score : float = _card_utility_score(card, hand)
		if score < worst_score:
			worst_score = score
			worst       = card
	return worst


func _find_strategic_discard(hand: Array[CardData]) -> CardData:
	var worst       : CardData = null
	var worst_score : float    = INF
	for card in hand:
		var score : float = _card_utility_score(card, hand)
		if score < worst_score:
			worst_score = score
			worst       = card
	return worst


func _card_utility_score(card: CardData, hand: Array[CardData]) -> float:
	var score : float = 0.0

	if card.is_wild_joker:
		return 100.0
	if card.role in [CardData.Role.TIPLU, CardData.Role.ALTER]:
		return 90.0
	if card.role in [CardData.Role.JHIPLU, CardData.Role.POPLU]:
		return 70.0

	for other in hand:
		if other.unique_id == card.unique_id:
			continue
		if other.suit == card.suit and not other.is_wild_joker:
			var diff : int = abs(other.rank_value - card.rank_value)
			if diff <= 2:
				score += (3.0 - float(diff)) * 10.0

	for other in hand:
		if other.unique_id == card.unique_id:
			continue
		if other.same_face_as(card) and other.deck_index != card.deck_index:
			score += 20.0

	var mid_bonus : float = 1.0 - abs(float(card.rank_value - 7) / 7.0)
	score += mid_bonus * 5.0

	return score


func _on_cut_initiated_cpu(cutter: int) -> void:
	# When CPU initiates a cut, schedule the cut action
	if cutter == player_index:
		var cut_timer := get_tree().create_timer(0.8)
		cut_timer.timeout.connect(_cpu_do_cut_now)

func _on_phase_changed(_new_phase: GameState.Phase) -> void:
	# Phase change handler - cut is handled by cut_initiated signal
	pass

func _cpu_do_cut_now() -> void:
	if _game_state.phase != GameState.Phase.CUT_WINDOW:
		return
	if _game_state.cutter_index != player_index:
		return
	if randf() < 0.5:
		_game_state.player_cuts_top(player_index)
	else:
		_game_state.player_cuts_bottom(player_index)

func _on_card_discarded(_player_index: int, card: CardData) -> void:
	if difficulty == Difficulty.HARD:
		_seen_discards.append(card)


func _on_tiplu_revealed(p_index: int, tiplu: CardData) -> void:
	if p_index == player_index:
		_known_tiplu = tiplu
		# After seeing Tiplu, continue our turn if it's still ours
		if _game_state.current_player == player_index:
			var continue_timer := get_tree().create_timer(0.8)
			continue_timer.timeout.connect(_continue_turn_after_cut)

func _continue_turn_after_cut() -> void:
	if _game_state.current_player != player_index:
		return
	if _game_state.phase != GameState.Phase.PLAY:
		# If still in wrong phase, wait a bit more
		var retry_timer := get_tree().create_timer(0.5)
		retry_timer.timeout.connect(_continue_turn_after_cut)
		return

	var my_player : PlayerData = _game_state.players[player_index]

	# Try to finish if possible
	if my_player.has_seen_tiplu:
		var finished : bool = _try_finish()
		if finished:
			return

	# Otherwise discard to end turn
	_do_discard()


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
