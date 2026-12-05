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
var _last_discard_face : String = ""  # Never take back what we just threw


# A server table passes its own game and difficulty before adding the CPU
var game_state_node  : Node = null
var difficulty_given : bool = false


func _ready() -> void:
	_game_state     = game_state_node if game_state_node else get_node("/root/GameState")
	_meld_validator = get_node("/root/MeldValidator")
	if not difficulty_given:
		difficulty  = GameConfig.cpu_difficulty as Difficulty

	_think_timer          = Timer.new()
	_think_timer.one_shot = true
	_think_timer.timeout.connect(_execute_action)
	add_child(_think_timer)

	_game_state.game_started.connect(_on_game_started)
	_game_state.turn_changed.connect(_on_turn_changed)
	_game_state.phase_changed.connect(_on_phase_changed)
	_game_state.card_discarded.connect(_on_card_discarded)
	_game_state.tiplu_revealed_to_player.connect(_on_tiplu_revealed)
	_game_state.cut_initiated.connect(_on_cut_initiated)


# ── TURN DETECTION ───────────────────────────────────────
func _on_game_started() -> void:
	if player_index >= _game_state.players.size():
		return
	_known_tiplu = null
	_seen_discards.clear()
	_check_tunnelas()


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


# Called when a CPU takes over a seat mid-game (a friend disconnected)
func take_over() -> void:
	if player_index < _game_state.players.size() and _game_state.players[player_index].has_seen_tiplu:
		_known_tiplu = _game_state.get_tiplu()
	_schedule_action(0.8)


func _schedule_action(delay: float) -> void:
	if _think_timer.is_stopped():
		_think_timer.start(delay)


# ── MAIN ACTION ──────────────────────────────────────────
func _execute_action() -> void:
	if player_index >= _game_state.players.size():
		return
	_game_state.acting_seat = player_index
	_act()
	_game_state.acting_seat = -1

	# Watchdog: if it's still our turn, keep acting so the game never stalls
	if _game_state.current_player == player_index and _game_state.phase in [
		GameState.Phase.DRAW, GameState.Phase.PLAY, GameState.Phase.CUT_WINDOW
	]:
		_schedule_action(0.6)


func _act() -> void:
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


# ── DRAW PHASE ───────────────────────────────────────────
func _do_draw_phase() -> void:
	# RULE: you may open before drawing — then you cut and play your turn
	if not _game_state.players[player_index].has_opened:
		if _try_open():
			return  # Cut follows; the watchdog / turn_changed continues the turn

	# Decide draw vs pickup (fall back to deck if pickup is refused)
	if not (_should_pick_discard() and _game_state.pick_up_discard(player_index)):
		_game_state.draw_from_deck(player_index)


# ── PLAY PHASE ───────────────────────────────────────────
func _do_play_phase() -> void:
	var my_player : PlayerData = _game_state.players[player_index]

	# Try to open if not opened
	if not my_player.has_opened:
		var opened : bool = _try_open()
		if opened:
			return  # Watchdog schedules the discard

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
	if _game_state.phase != GameState.Phase.TUNNELA_WINDOW:
		return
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

	var found : Array = _meld_validator.find_sets(hand, sets_needed, false, true)
	if found.is_empty():
		return false

	var ids : Array = found.map(
		func(s: Array): return s.map(func(c: CardData): return c.unique_id)
	)
	return _game_state.show_opening_sets(player_index, ids)


# ── FINISH ────────────────────────────────────────────────
func _try_finish() -> bool:
	var player : PlayerData = _game_state.players[player_index]

	if player.is_dublee_play:
		return _try_finish_dublee()

	var hand : Array[CardData] = player.hand.duplicate()
	if hand.size() % 3 != 1:
		return false
	var needed : int   = (hand.size() - 1) / 3
	var result : Array = _meld_validator.find_sets(hand, needed, true, false)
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

	# Never try to throw the card we just picked up from the discard pile
	var picked_id : String = _game_state.players[player_index].get_meta("picked_up_id", "")
	# Keep cards that already form complete sets
	var protected : Dictionary = {}
	if difficulty != Difficulty.EASY:
		var seen : bool = _known_tiplu != null
		for n in range(4, 0, -1):
			var sets : Array = _meld_validator.find_sets(hand, n, seen, false)
			if not sets.is_empty():
				for set_cards in sets:
					for c in set_cards:
						protected[c.unique_id] = true
				break

	var options : Array[CardData] = []
	for c in hand:
		if c.unique_id != picked_id and not protected.has(c.unique_id):
			options.append(c)
	if options.is_empty():
		for c in hand:
			if c.unique_id != picked_id:
				options.append(c)
	if options.is_empty():
		options = hand.duplicate()

	var card : CardData = _choose_discard(options)
	if card:
		print("[CPU%d] Discarding %s" % [player_index, card.display_name()])
		_last_discard_face = "%d_%d" % [card.rank, card.suit]
		_game_state.discard_card(player_index, card.unique_id)


func _should_pick_discard() -> bool:
	var top : CardData = _game_state.top_discard()
	if not top or not _game_state.discard_live:
		return false
	if "%d_%d" % [top.rank, top.suit] == _last_discard_face:
		return false
	if difficulty == Difficulty.EASY:
		return randf() < 0.2
	return _card_is_useful(top)


func _card_is_useful(card: CardData) -> bool:
	var hand : Array[CardData] = _game_state.players[player_index].hand

	if card.is_wild_joker:
		return true

	if _known_tiplu and card.is_wildcard:
		return true
	if _known_tiplu and card.role == CardData.Role.TIPLU:
		return true

	# Only take it if it actually increases the number of complete sets
	# we can make (looser logic made CPUs swap the same discards forever)
	var seen : bool = _known_tiplu != null
	var with_card : Array[CardData] = hand.duplicate()
	with_card.append(card)
	return _max_sets(with_card, seen) > _max_sets(hand, seen)


func _max_sets(cards: Array[CardData], seen: bool) -> int:
	for n in range(7, 0, -1):
		if cards.size() >= n * 3 and not _meld_validator.find_sets(cards, n, seen, false).is_empty():
			return n
	return 0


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
	if _known_tiplu:  # Only "know" roles after seeing the Tiplu
		if card.role == CardData.Role.TIPLU:  return 90.0
		if card.role == CardData.Role.ALTER:  return 85.0
		if card.role == CardData.Role.JHIPLU: return 70.0
		if card.role == CardData.Role.POPLU:  return 70.0
		if card.role == CardData.Role.ORDINARY_JOKER: return 60.0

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
