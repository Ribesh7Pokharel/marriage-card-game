extends Node

# ═══════════════════════════════════════════════════════
#  GameState.gd  (Autoload singleton)
#  The BRAIN of the game — every rule is enforced here.
#
#  Offline / online host: this runs the real game.
#  Online client: every action is forwarded to the host
#  (NetworkManager), and the host sends back a snapshot
#  of what this player is allowed to see.
#
#  Rules follow the "Marriage: How to Play" rule book:
#    • Turn: draw (deck or the latest discard), optionally
#      show sets, then throw one card.
#    • Open BEFORE drawing → cut straight away, then play
#      your turn. Open AFTER drawing → throw, then cut.
#    • Only the latest discard can be taken, only by the
#      next player; once they draw from the deck it's dead.
# ═══════════════════════════════════════════════════════


# ── SIGNALS ─────────────────────────────────────────────
signal game_started
signal game_over(winner_index: int)
signal turn_changed(player_index: int)
signal phase_changed(new_phase: Phase)

signal card_drawn(player_index: int, card: CardData)
signal card_discarded(player_index: int, card: CardData)

signal tunnela_declared(player_index: int, tunnela: Array)
signal player_opened(player_index: int, sets: Array)
signal tiplu_revealed_to_player(player_index: int, tiplu: CardData)
signal cut_initiated(player_index: int)

signal game_won(winner_index: int, scores: Array)
signal scores_calculated(results: Array)

signal status_message(message: String, is_error: bool)

# Online only
signal state_synced                  # Client: a new snapshot arrived
signal seat_became_cpu(seat: int)    # Host: a player left, a CPU takes over


# ── GAME PHASES ─────────────────────────────────────────
enum Phase {
	WAITING,          # Not started yet
	SETUP,            # (unused)
	TUNNELA_WINDOW,   # Brief window to declare tunnelas
	DRAW,             # Current player must draw
	PLAY,             # Current player can show sets / finish / discard
	CUT_WINDOW,       # Player choosing which pile to cut
	GAME_OVER         # Game has ended
}


# ── REFERENCES ──────────────────────────────────────────
var deck_manager   : DeckManager    = null
var meld_validator : MeldValidator  = null


# ── GAME CONFIGURATION ──────────────────────────────────
var num_players    : int   = 2
var is_multiplayer : bool  = false
var local_player   : int   = 0      # Which seat is "you" on this computer
var seat_names     : Array = []     # Online: names per seat
var human_seats    : Array = [0]    # Seats controlled by people (others are CPU)

# Table settings for this game (filled from `rules` when a game starts)
var game_mode      : String = "normal"
var rate_per_point : int    = 1
# Per-table settings on a multi-table server ({game_mode, rate_per_point}).
# Empty = use the global GameConfig (offline games, player-hosted tables).
var rules          : Dictionary = {}


# ── LIVE GAME STATE ─────────────────────────────────────
var players        : Array[PlayerData] = []
var current_player : int   = 0
var phase          : Phase = Phase.WAITING
var turn_number    : int   = 0
var players_who_opened : Array[int] = []
var cutter_index   : int = -1   # Player who must cut (after their discard)

var last_scores    : Array = []  # Results of the finished game
var winner_index   : int   = -1

# Seat currently performing an action (CPU or remote player), -1 = local UI.
# Used so error messages only show to the person who caused them.
var acting_seat    : int   = -1

# Dealer rotates one seat each game; the player after the dealer starts
var dealer_index   : int   = -1
var seat_pick_text : String = ""   # Result of the seating pick (first game)

# RULE: only the latest discard is live, and only for the next player
var discard_live   : bool  = true

# Opened before drawing → after the cut, the same player plays their turn
var _resume_draw_after_cut : bool = false


# ══════════════════════════════════════════════════════════
#  SETUP
# ══════════════════════════════════════════════════════════

func _ready() -> void:
	# A server table brings its own deck; otherwise use the global one
	if deck_manager == null:
		deck_manager = get_node("/root/DeckManager")
	meld_validator = get_node("/root/MeldValidator")
	deck_manager.tiplu_revealed.connect(_on_tiplu_revealed)
	deck_manager.waiting_for_cut.connect(_on_waiting_for_cut)


func is_client() -> bool:
	return is_multiplayer and NetworkManager.is_client()


func is_seat_human(seat: int) -> bool:
	return human_seats.has(seat)


func start_game(
	p_num_players  : int    = 2,
	p_multiplayer  : bool   = false,
	_p_game_mode   : String = "normal",
	_p_rate        : int    = 1
) -> void:
	var seats_changed : bool = num_players != p_num_players or players.size() != p_num_players
	num_players    = p_num_players
	is_multiplayer = p_multiplayer
	rate_per_point = int(rules.get("rate_per_point", GameConfig.rate_per_point))
	game_mode      = str(rules.get("game_mode", GameConfig.game_mode))
	turn_number    = 0
	current_player = 0
	cutter_index   = -1
	discard_live   = true
	_resume_draw_after_cut = false
	acting_seat    = -1
	last_scores    = []
	winner_index   = -1
	players_who_opened.clear()
	if not is_multiplayer:
		human_seats = [local_player]

	players.clear()
	for i in num_players:
		var p              := PlayerData.new()
		p.player_index     = i
		p.is_human         = is_seat_human(i)
		if i < seat_names.size() and is_multiplayer:
			p.player_name  = seat_names[i]
		elif i == local_player and not is_multiplayer:
			p.player_name  = "You"
		else:
			p.player_name  = "CPU %d" % i
		p.tunnelas_declared = not p.is_human   # CPUs are always "ready"
		p.set_meta("picked_up_id", "")
		players.append(p)

	# Dealer: picked by blind seat-pick the first time, then passes one seat each game
	deck_manager.build_and_shuffle()
	if dealer_index < 0 or seats_changed or dealer_index >= num_players:
		dealer_index = _seat_pick()
	else:
		dealer_index = (dealer_index + 1) % num_players
		seat_pick_text = ""
	current_player = (dealer_index + 1) % num_players

	var hands := deck_manager.deal(num_players)
	for i in num_players:
		players[i].hand = hands[i]

	_set_phase(Phase.TUNNELA_WINDOW)
	emit_signal("game_started")
	emit_signal("turn_changed", current_player)
	if seat_pick_text != "":
		_status(seat_pick_text)
	var dealer_name : String = players[dealer_index].player_name
	var first_name  : String = players[current_player].player_name
	_status("%s %s. %s %s first. Declare any Tunnelas before play begins." % [
		dealer_name, "deal" if dealer_name == "You" else "deals",
		first_name, "play" if first_name == "You" else "plays"])
	print("[GameState] Game started with %d players" % num_players)


# RULE (seating): everyone blindly picks a card; highest is Wild Joker, then
# A, K, Q … 2. The lowest card deals. Identical cards pick again.
func _seat_pick() -> int:
	var order := func(c: CardData) -> int:
		if c.is_wild_joker: return 100
		return 14 if c.rank == CardData.Rank.ACE else c.rank_value
	for _attempt in 20:
		var picks : Array = []
		var pool : Array[CardData] = deck_manager.draw_pile.duplicate()
		pool.shuffle()
		for i in num_players:
			picks.append(pool[i])
		var values : Array = picks.map(func(c): return order.call(c))
		var lowest : int = values.min()
		if values.count(lowest) > 1:
			continue   # Tie for dealer → pick again
		var parts : Array[String] = []
		for i in num_players:
			parts.append("%s %s" % [players[i].player_name, picks[i].display_name()])
		var dealer : int = values.find(lowest)
		seat_pick_text = "Seat pick: %s → lowest card deals." % ", ".join(parts)
		return dealer
	seat_pick_text = ""
	return randi() % num_players


# Online client: actions go to the host instead of running here.
func _forward(method: String, args: Array) -> bool:
	if is_client():
		NetworkManager.send_action(method, args)
		return true
	return false


# ══════════════════════════════════════════════════════════
#  TUNNELA WINDOW
# ══════════════════════════════════════════════════════════

func declare_tunnela(player_index: int, card_ids: Array) -> bool:
	if _forward("declare_tunnela", [player_index, card_ids]): return true
	if phase != Phase.TUNNELA_WINDOW:
		_status("Tunnelas can only be declared at the very start!", true)
		return false

	var player := players[player_index]
	var cards  := _get_cards_from_hand(player_index, card_ids)
	if cards.size() != 3 or card_ids.size() != 3:
		_status("Select exactly 3 cards for a Tunnela!", true)
		return false

	var result := meld_validator.validate_for_opening(cards)
	if not result.is_valid or result.meld_type != "tunnela":
		_status("Not a valid Tunnela! Need 3 identical cards (same rank + suit).", true)
		return false

	for card in cards:
		player.remove_card(card)
	player.tunnelas.append(cards)

	emit_signal("tunnela_declared", player_index, cards)
	_status("%s declared a Tunnela!" % player.player_name)
	return true


# A person says they're done declaring. Play starts when every person is ready.
func player_ready(player_index: int) -> bool:
	if _forward("player_ready", [player_index]): return true
	if phase != Phase.TUNNELA_WINDOW:
		return false
	players[player_index].tunnelas_declared = true
	_check_all_ready()
	return true


func _check_all_ready() -> void:
	if phase != Phase.TUNNELA_WINDOW:
		return
	var waiting : Array[String] = []
	for p in players:
		if not p.tunnelas_declared:
			waiting.append(p.player_name)
	if waiting.is_empty():
		end_tunnela_window()
	else:
		_status("Waiting for %s to start..." % ", ".join(waiting))


func end_tunnela_window() -> void:
	if phase != Phase.TUNNELA_WINDOW:
		return
	for p in players:
		p.tunnelas_declared = true
	_set_phase(Phase.DRAW)
	emit_signal("turn_changed", current_player)
	var first_name : String = players[current_player].player_name
	_status("Play begins! %s %s first." % [first_name, "draw" if first_name == "You" else "draws"])


# ══════════════════════════════════════════════════════════
#  DRAW PHASE
# ══════════════════════════════════════════════════════════

func draw_from_deck(player_index: int) -> bool:
	if _forward("draw_from_deck", [player_index]): return true
	if not _validate_turn(player_index, Phase.DRAW):
		return false

	var card := deck_manager.draw_from_deck()
	if not card:
		_status("The deck is empty!", true)
		return false
	# RULE: the discard you passed on is out of the game for good
	discard_live = false

	players[player_index].hand.append(card)
	players[player_index].set_meta("picked_up_id", "")
	_set_phase(Phase.PLAY)
	emit_signal("card_drawn", player_index, card)
	_status("%s drew from the deck." % players[player_index].player_name)
	return true


func pick_up_discard(player_index: int) -> bool:
	if _forward("pick_up_discard", [player_index]): return true
	if not _validate_turn(player_index, Phase.DRAW):
		return false

	var top : CardData = deck_manager.top_discard()
	if top == null:
		_status("Discard pile is empty!", true)
		return false

	var player := players[player_index]

	# RULE: only the latest discard, and only by the next player
	if not discard_live:
		_status("That discard is dead — draw from the deck.", true)
		return false

	var first_turn : bool = turn_number == 0   # Dealer's choice card: anything goes

	# RULE: a discarded joker can only be taken if you have opened and seen the
	# Tiplu and no other player has opened
	if not first_turn and _is_joker_card(top):
		var others_opened := false
		for idx in players_who_opened:
			if idx != player_index:
				others_opened = true
		if not player.has_seen_tiplu or others_opened:
			_status("You can't pick up a joker now — only a player who has seen the Tiplu, when nobody else has opened.", true)
			return false

	# RULE: Dublee players may only take a discard that completes a Dublee
	if player.is_dublee_play:
		var pairs := false
		for h in player.hand:
			var pair : Array[CardData] = [h, top]
			if meld_validator.validate_dublee(pair).is_valid:
				pairs = true
				break
		if not pairs:
			_status("Playing Dublees: you may only pick up a discard that completes a Dublee.", true)
			return false

	var card := deck_manager.pick_up_discard()
	player.hand.append(card)
	player.set_meta("picked_up_id", card.unique_id)   # Can't throw it this turn
	_set_phase(Phase.PLAY)
	emit_signal("card_drawn", player_index, card)
	_status("%s picked up %s from the discard pile." % [player.player_name, card.display_name()])
	return true


# A joker for pickup purposes: Wild Jokers always, Tiplu-related cards once revealed
func _is_joker_card(card: CardData) -> bool:
	if card.is_wild_joker:
		return true
	return deck_manager.has_tiplu_been_revealed() and card.role != CardData.Role.NORMAL


# ══════════════════════════════════════════════════════════
#  SHOWING SETS (to see the Tiplu)
# ══════════════════════════════════════════════════════════

func show_opening_sets(player_index: int, sets: Array) -> bool:
	if _forward("show_opening_sets", [player_index, sets]): return true
	if not _validate_open_turn(player_index):
		return false

	var player := players[player_index]
	if player.has_opened:
		_status("You have already shown your sets!", true)
		return false

	# RULE: Tunnelas declared at the start count toward the 3 sets
	var tunnela_count : int = player.tunnelas.size()
	var sets_needed   : int = max(0, 3 - tunnela_count)
	if sets.size() < sets_needed:
		_status("Show %d pure sequence(s) / tunnela(s) to see the Tiplu." % sets_needed, true)
		return false

	var validated_sets : Array = []
	var used : Dictionary = {}
	for set_ids in sets:
		var cards := _get_cards_from_hand(player_index, set_ids)
		if cards.size() < 3 or cards.size() != set_ids.size():
			_status("Each set needs at least 3 cards from your hand!", true)
			return false
		for c in cards:
			if used.has(c.unique_id):
				_status("A card can only be used in one set!", true)
				return false
			used[c.unique_id] = true
		if not meld_validator.validate_for_opening(cards).is_valid:
			_status("Only Pure Sequences and Tunnelas can be shown to see the Tiplu.", true)
			return false
		validated_sets.append(cards)

	# RULE: you still need a card left to throw
	if player.hand.size() - used.size() < 1:
		_status("You must keep one card to throw!", true)
		return false

	for set_cards in validated_sets:
		for card in set_cards:
			player.remove_card(card)
		player.open_sets.append(set_cards)

	player.has_opened = true
	players_who_opened.append(player_index)
	emit_signal("player_opened", player_index, player.open_sets)
	_after_open(player_index)
	return true


func show_dublee_opening(player_index: int, dublee_ids: Array) -> bool:
	if _forward("show_dublee_opening", [player_index, dublee_ids]): return true
	if not _validate_open_turn(player_index):
		return false

	var player := players[player_index]
	if player.has_opened:
		_status("You have already shown your sets!", true)
		return false
	if dublee_ids.size() < 7:
		_status("Need 7 Dublees to see the Tiplu with Dublee play!", true)
		return false

	var validated : Array = []
	var used : Dictionary = {}
	for pair_ids in dublee_ids:
		var cards := _get_cards_from_hand(player_index, pair_ids)
		if cards.size() != 2 or not meld_validator.validate_dublee(cards).is_valid:
			_status("Invalid Dublee! Need 2 identical cards (same rank + suit).", true)
			return false
		for c in cards:
			if used.has(c.unique_id):
				_status("A card can only be used in one Dublee!", true)
				return false
			used[c.unique_id] = true
		validated.append(cards)

	for pair in validated:
		for card in pair:
			player.remove_card(card)
		player.dublees.append(pair)

	player.is_dublee_play = true
	player.has_opened     = true
	players_who_opened.append(player_index)

	# RULE: switching to Dublee play forfeits Tunnela bonuses
	if not player.tunnelas.is_empty():
		for tunnela_set in player.tunnelas:
			for card in tunnela_set:
				player.hand.append(card)
		player.tunnelas.clear()
		_status("%s switched to Dublee play — Tunnela bonus forfeited." % player.player_name)
	else:
		_status("%s showed 7 Dublees!" % player.player_name)

	emit_signal("player_opened", player_index, player.dublees)
	_after_open(player_index)
	return true


func _validate_open_turn(player_index: int) -> bool:
	if player_index != current_player:
		_status("It's not your turn!", true)
		return false
	if phase != Phase.DRAW and phase != Phase.PLAY:
		_status("You can't show your sets right now.", true)
		return false
	return true


# After showing:
#  • Tiplu already cut → you simply see it now.
#  • Opened before drawing → cut straight away, then play your turn.
#  • Opened after drawing  → throw a card, then cut.
func _after_open(player_index: int) -> void:
	var player := players[player_index]
	if deck_manager.has_tiplu_been_revealed():
		reveal_tiplu_to_player(player_index)
		emit_signal("turn_changed", current_player)
		return
	cutter_index = player_index
	if phase == Phase.DRAW:
		_status("%s showed! Cut the deck to reveal the Tiplu, then play your turn." % player.player_name)
		_resume_draw_after_cut = true
		_start_cut()
	else:
		_status("%s showed! Throw a card, then cut the deck to reveal the Tiplu." % player.player_name)
		emit_signal("turn_changed", current_player)


# ══════════════════════════════════════════════════════════
#  CUT — reveals the Tiplu
# ══════════════════════════════════════════════════════════

func player_cuts_top(player_index: int) -> bool:
	if _forward("player_cuts_top", [player_index]): return true
	if phase != Phase.CUT_WINDOW or player_index != cutter_index:
		return false
	return deck_manager.choose_top_half() != null


func player_cuts_bottom(player_index: int) -> bool:
	if _forward("player_cuts_bottom", [player_index]): return true
	if phase != Phase.CUT_WINDOW or player_index != cutter_index:
		return false
	return deck_manager.choose_bottom_half() != null


func _on_tiplu_revealed(tiplu_card: CardData) -> void:
	if is_client():
		return
	var all_cards : Array[CardData] = []
	for p in players:
		all_cards.append_array(p.hand)
		for s in p.open_sets: all_cards.append_array(s)
		for s in p.tunnelas:  all_cards.append_array(s)
		for d in p.dublees:   all_cards.append_array(d)
	deck_manager.assign_roles_to_cards(all_cards)

	var cutter : int = cutter_index
	players[cutter].has_seen_tiplu = true
	cutter_index = -1
	emit_signal("tiplu_revealed_to_player", cutter, tiplu_card)
	_status("The Tiplu has been revealed to %s!" % players[cutter].player_name)
	if _resume_draw_after_cut:
		_resume_draw_after_cut = false
		_set_phase(Phase.DRAW)
		emit_signal("turn_changed", current_player)
		_status("%s, now draw a card." % players[current_player].player_name)
	else:
		_advance_turn()


func _on_waiting_for_cut(_top: int, _bottom: int) -> void:
	pass


func reveal_tiplu_to_player(player_index: int) -> void:
	players[player_index].has_seen_tiplu = true
	emit_signal("tiplu_revealed_to_player", player_index, deck_manager.tiplu)
	_status("%s has seen the Tiplu!" % players[player_index].player_name)


func _start_cut() -> void:
	deck_manager.initiate_cut()
	_set_phase(Phase.CUT_WINDOW)
	emit_signal("cut_initiated", cutter_index)


# ══════════════════════════════════════════════════════════
#  THROW (discard)
# ══════════════════════════════════════════════════════════

func discard_card(player_index: int, card_id: String) -> bool:
	if _forward("discard_card", [player_index, card_id]): return true
	if not _validate_turn(player_index, Phase.PLAY):
		return false

	var player := players[player_index]
	var card   := player.find_card_by_id(card_id)
	if not card:
		_status("Card not found in hand!", true)
		return false

	if player.get_meta("picked_up_id", "") == card_id:
		_status("You can't throw the card you just picked up!", true)
		return false

	player.remove_card(card)
	player.set_meta("picked_up_id", "")
	deck_manager.discard_card(card)
	discard_live = true
	emit_signal("card_discarded", player_index, card)
	_status("%s threw %s." % [player.player_name, card.display_name()])

	# Showed this turn and no Tiplu yet → cut now
	if cutter_index == player_index and not deck_manager.has_tiplu_been_revealed():
		_status("%s is cutting the deck to reveal the Tiplu..." % player.player_name)
		_start_cut()
		return true

	_advance_turn()
	return true


# ══════════════════════════════════════════════════════════
#  FINISHING
# ══════════════════════════════════════════════════════════

# final_sets = Array of Arrays of card ids. Every card in hand except
# ONE must be used; that last card is thrown automatically.
func declare_finish_sequence(player_index: int, final_sets: Array) -> bool:
	if _forward("declare_finish_sequence", [player_index, final_sets]): return true
	if not _validate_turn(player_index, Phase.PLAY):
		return false

	var player := players[player_index]
	if player.is_dublee_play:
		_status("You are playing Dublees — finish with your 8th Dublee.", true)
		return false
	if not player.has_opened or not player.has_seen_tiplu:
		_status("You must show your sets and see the Tiplu before finishing!", true)
		return false
	if final_sets.is_empty():
		_status("Group your remaining cards into sets to finish!", true)
		return false

	var validated : Array = []
	var used : Dictionary = {}
	for set_ids in final_sets:
		var cards  := _get_cards_from_hand(player_index, set_ids)
		if cards.size() != set_ids.size() or cards.size() < 3:
			_status("Each set needs at least 3 cards!", true)
			return false
		for c in cards:
			if used.has(c.unique_id):
				_status("A card can only be used in one set!", true)
				return false
			used[c.unique_id] = true
		if not meld_validator.validate(cards, true).is_valid:
			_status("Invalid set: %s" % ", ".join(cards.map(func(c: CardData): return c.display_name())), true)
			return false
		validated.append(cards)

	if player.hand.size() - used.size() != 1:
		_status("Every card except the one you throw must be in a set!", true)
		return false

	for set_cards in validated:
		for card in set_cards:
			player.remove_card(card)
		player.final_sets.append(set_cards)

	var last : CardData = player.hand.pop_back()
	deck_manager.discard_card(last)

	player.has_finished = true
	_finish_game(player_index)
	return true


# RULE: Dublee players finish when they have 8 Dublees in total.
func declare_finish_dublee(player_index: int, final_dublee_ids: Array) -> bool:
	if _forward("declare_finish_dublee", [player_index, final_dublee_ids]): return true
	if not _validate_turn(player_index, Phase.PLAY):
		return false

	var player := players[player_index]
	if not player.is_dublee_play:
		_status("You are not playing Dublees!", true)
		return false
	if not player.has_seen_tiplu:
		_status("You must see the Tiplu before finishing!", true)
		return false

	var cards := _get_cards_from_hand(player_index, final_dublee_ids)
	if cards.size() != 2 or not meld_validator.validate_dublee(cards).is_valid:
		_status("Not a valid Dublee! Need 2 identical cards (same rank + suit).", true)
		return false
	if player.dublees.size() + 1 < 8:
		_status("You need 8 Dublees in total to finish.", true)
		return false

	for card in cards:
		player.remove_card(card)
	player.dublees.append(cards)
	player.has_finished = true
	_finish_game(player_index)
	return true


func _finish_game(p_winner: int) -> void:
	winner_index = p_winner
	_set_phase(Phase.GAME_OVER)
	last_scores = _calculate_all_scores(p_winner)
	emit_signal("game_over", p_winner)
	emit_signal("game_won", p_winner, last_scores)
	emit_signal("scores_calculated", last_scores)
	_status("%s wins!" % players[p_winner].player_name)


# ══════════════════════════════════════════════════════════
#  SCORING — every number is itemised so nobody can argue
#
#  Maal: point cards a SEEN player holds anywhere (hand + sets).
#  T    = total Maal of all players, n = number of players
#  Maal balance = n × own Maal − T          (sums to 0)
#  Game bonus   = each loser pays the winner 3 (seen) or 10 (unseen),
#                 +5 each if the winner finished with Dublees
#  Net          = Maal balance + game bonus (positive = receive)
# ══════════════════════════════════════════════════════════

func _calculate_all_scores(p_winner: int) -> Array:
	var n : int = num_players
	var maal : Array = []   # [{items, total}] per player
	var mode : String = game_mode

	for p in players:
		var m := _maal_breakdown(p)
		if not p.has_seen_tiplu and mode != "normal":
			# Murder / Kidnap: unseen players' Maal is disregarded
			var lost : int = m["total"]
			m = {"items": [["Never saw the Tiplu — Maal disregarded (%s)" % mode.capitalize(), 0]], "total": 0, "lost": lost}
		maal.append(m)

	# Kidnap: unseen players' Maal is given to the winner
	if mode == "kidnap":
		for p in players:
			var lost2 : int = maal[p.player_index].get("lost", 0)
			if p.player_index != p_winner and lost2 > 0:
				maal[p_winner]["items"].append(["Kidnapped from %s" % p.player_name, lost2])
				maal[p_winner]["total"] += lost2

	var total_t : int = 0
	for m2 in maal:
		total_t += m2["total"]

	# Each opponent pays the winner T + w − n×S (negative = winner pays them)
	var dublee_win : bool = players[p_winner].is_dublee_play
	var results : Array = []
	var winner_net : int = 0
	for p in players:
		var s_pts : int = maal[p.player_index]["total"]
		var w : int = 0
		var pays : int = 0
		if p.player_index != p_winner:
			w = GameConfig.BONUS_FROM_SEEN if p.has_seen_tiplu else GameConfig.BONUS_FROM_UNSEEN
			if dublee_win:
				w += GameConfig.BONUS_DUBLEE_WIN
			pays = total_t + w - n * s_pts
			winner_net += pays
		results.append({
			"player_index": p.player_index,
			"player_name":  p.player_name,
			"has_seen":     p.has_seen_tiplu,
			"is_winner":    p.player_index == p_winner,
			"maal_items":   maal[p.player_index]["items"],
			"maal":         s_pts,
			"w":            w,
			"pays_winner":  pays,
			"net":          -pays,
			"total_t":      total_t,
			"n":            n,
			"mode":         mode,
		})
	results[p_winner]["net"] = winner_net

	for r in results:
		r["money"] = r["net"] * rate_per_point
		players[r["player_index"]].card_points = r["maal"]
		players[r["player_index"]].net_payment = r["net"]
		print("[GameState] %s: maal=%d pays_winner=%d net=%d" % [
			r["player_name"], r["maal"], r["pays_winner"], r["net"]])
	return results


# Itemised card points for one player, following the rule book:
#  • Tunnelas (shown at the start) score from the Tunnela table — only if seen.
#  • Marriages are scored first; their cards don't count again.
#  • Remaining Maal cards score single / double / triple by kind.
func _maal_breakdown(p: PlayerData) -> Dictionary:
	var items : Array = []

	# ── Tunnelas ──
	var tun_kinds := {}
	if p.has_seen_tiplu:
		for t in p.tunnelas:
			var kind : String = _tunnela_kind(t)
			tun_kinds[kind] = tun_kinds.get(kind, 0) + 1
		for kind in tun_kinds:
			var qty : int = tun_kinds[kind]
			var label : String = "Three Wild Jokers" if kind == "wild_joker" else GameConfig.CARD_NAMES[kind]
			items.append(["Tunnela — %s × %d" % [label, qty], GameConfig.tiered(GameConfig.TUNNELA_POINTS[kind], qty)])

	# Cards that can still score (tunnela cards already scored as a tunnela)
	var used := {}
	for t in p.tunnelas:
		for c in t:
			used[c.unique_id] = true

	# ── Marriages ──
	var table_m := 0
	var hand_m  := 0
	var in_hand : Array[CardData] = []   # Hand + finishing sets (not laid on the table)
	in_hand.append_array(p.hand)
	for s in p.final_sets:
		in_hand.append_array(s)

	# Table marriage: Jhiplu, Tiplu and Poplu together in one laid opening sequence
	for s in p.open_sets:
		var j_card := _first_role(s, CardData.Role.JHIPLU, used)
		var t_card := _first_role(s, CardData.Role.TIPLU, used)
		var p_card := _first_role(s, CardData.Role.POPLU, used)
		if j_card and t_card and p_card:
			table_m += 1
			used[j_card.unique_id] = true
			used[t_card.unique_id] = true
			used[p_card.unique_id] = true

	# Hand marriage: the Tiplu ends a laid sequence and you hold the next card
	for s in p.open_sets:
		var ends := _sequence_ends(s)
		if ends.is_empty():
			continue
		for e in ends:
			var t_end : CardData = e[0]
			var inner : CardData = e[1]
			if t_end.role != CardData.Role.TIPLU or used.has(t_end.unique_id) or used.has(inner.unique_id):
				continue
			var need : CardData.Role = CardData.Role.JHIPLU if inner.role == CardData.Role.POPLU else CardData.Role.POPLU
			if inner.role != CardData.Role.POPLU and inner.role != CardData.Role.JHIPLU:
				continue
			var held := _first_role(in_hand, need, used)
			if held:
				hand_m += 1
				used[t_end.unique_id] = true
				used[inner.unique_id] = true
				used[held.unique_id] = true
				break

	if table_m > 0:
		items.append(["Marriage on the table × %d" % table_m, GameConfig.tiered(GameConfig.MARRIAGE_TABLE, table_m)])
	if hand_m > 0:
		items.append(["Marriage in hand × %d" % hand_m, GameConfig.tiered(GameConfig.MARRIAGE_HAND, hand_m)])

	# ── Remaining Maal cards ──
	var all_cards : Array[CardData] = []
	all_cards.append_array(in_hand)
	for s in p.open_sets: all_cards.append_array(s)
	for d in p.dublees:   all_cards.append_array(d)
	var count := {}
	for c in all_cards:
		if used.has(c.unique_id):
			continue
		var key := _role_key(c.role)
		if key != "":
			count[key] = count.get(key, 0) + 1
	for key in ["wild_joker", "tiplu", "jhiplu", "poplu", "alter", "ordinary_joker"]:
		var qty2 : int = count.get(key, 0)
		if qty2 > 0:
			items.append(["%s × %d" % [GameConfig.CARD_NAMES[key], qty2], GameConfig.tiered(GameConfig.CARD_POINTS[key], qty2)])

	var total : int = 0
	for it in items:
		total += it[1]
	if items.is_empty():
		items.append(["No Maal cards", 0])
	if not p.has_seen_tiplu and not p.tunnelas.is_empty():
		items.append(["Tunnela doesn't score — never saw the Tiplu", 0])
	return {"items": items, "total": total}


func _role_key(role: CardData.Role) -> String:
	match role:
		CardData.Role.WILD_JOKER:     return "wild_joker"
		CardData.Role.TIPLU:          return "tiplu"
		CardData.Role.JHIPLU:         return "jhiplu"
		CardData.Role.POPLU:          return "poplu"
		CardData.Role.ALTER:          return "alter"
		CardData.Role.ORDINARY_JOKER: return "ordinary_joker"
	return ""


func _tunnela_kind(t: Array) -> String:
	var ref : CardData = t[0]
	var key := _role_key(ref.role)
	if key == "" or key == "tiplu":
		return "normal"
	return key


func _first_role(cards: Array, role: CardData.Role, used: Dictionary) -> CardData:
	for c in cards:
		if c.role == role and not used.has(c.unique_id):
			return c
	return null


# Both ends of a laid pure sequence as [end_card, card_next_to_it]
func _sequence_ends(s: Array) -> Array:
	if s.size() < 3:
		return []
	var cards : Array = s.duplicate()
	var has_king := cards.any(func(c: CardData): return c.rank == CardData.Rank.KING)
	var val := func(c: CardData) -> int:
		return 14 if (c.rank == CardData.Rank.ACE and has_king) else c.rank_value
	cards.sort_custom(func(a, b): return val.call(a) < val.call(b))
	return [[cards[0], cards[1]], [cards[-1], cards[-2]]]


# Live Maal of a player (shown in the Points window during play)
func maal_preview(player_index: int) -> Dictionary:
	return _maal_breakdown(players[player_index])


# ══════════════════════════════════════════════════════════
#  TURN MANAGEMENT
# ══════════════════════════════════════════════════════════

func _advance_turn() -> void:
	current_player = (current_player + 1) % num_players
	turn_number   += 1
	_set_phase(Phase.DRAW)
	emit_signal("turn_changed", current_player)
	_status("%s's turn — draw a card." % players[current_player].player_name)


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	emit_signal("phase_changed", new_phase)


# Online: a player disconnected — a CPU plays their seat from now on.
func convert_seat_to_cpu(seat: int) -> void:
	human_seats.erase(seat)
	if seat < players.size():
		var old_name : String = players[seat].player_name
		players[seat].is_human = false
		players[seat].player_name += " (CPU)"
		players[seat].tunnelas_declared = true
		emit_signal("seat_became_cpu", seat)
		_status("%s left — a CPU takes over." % old_name)
		_check_all_ready()


# ══════════════════════════════════════════════════════════
#  VALIDATION HELPERS
# ══════════════════════════════════════════════════════════

func _validate_turn(player_index: int, expected_phase: Phase, phase_msg: String = "") -> bool:
	if player_index != current_player:
		_status("It's not your turn!", true)
		return false
	if phase != expected_phase:
		if phase_msg != "":
			_status(phase_msg, true)
		elif expected_phase == Phase.DRAW:
			_status("You have already drawn — throw a card.", true)
		else:
			_status("Draw a card first!", true)
		return false
	return true


func _get_cards_from_hand(player_index: int, card_ids: Array) -> Array[CardData]:
	var result : Array[CardData] = []
	var player := players[player_index]
	for uid in card_ids:
		var card := player.find_card_by_id(str(uid))
		if card and not result.has(card):
			result.append(card)
	return result


func _status(message: String, is_error: bool = false) -> void:
	emit_signal("status_message", message, is_error)
	if is_error:
		print("[GameState] (error) " + message)
	else:
		print("[GameState] " + message)


# ══════════════════════════════════════════════════════════
#  ONLINE SNAPSHOTS
#  The host sends each player only what they may see:
#  their own hand, everyone's shown sets, card counts,
#  and the Tiplu only if they have seen it.
# ══════════════════════════════════════════════════════════

func build_snapshot(for_seat: int) -> Dictionary:
	var game_over : bool = phase == Phase.GAME_OVER
	var seen : bool = for_seat < players.size() and players[for_seat].has_seen_tiplu
	var hide : bool = not seen and not game_over
	var ps : Array = []
	for p in players:
		var show_hand : bool = p.player_index == for_seat or game_over
		ps.append({
			"name":       p.player_name,
			"is_human":   p.is_human,
			"opened":     p.has_opened,
			"seen":       p.has_seen_tiplu,
			"dublee":     p.is_dublee_play,
			"finished":   p.has_finished,
			"ready":      p.tunnelas_declared,
			"hand_count": p.hand.size(),
			"hand":       _cards_to_dicts(p.hand, hide) if show_hand else [],
			"open_sets":  _sets_to_dicts(p.open_sets, hide),
			"tunnelas":   _sets_to_dicts(p.tunnelas, hide),
			"dublees":    _sets_to_dicts(p.dublees, hide),
			"final_sets": _sets_to_dicts(p.final_sets, hide),
			"picked":     p.get_meta("picked_up_id", "") if p.player_index == for_seat else "",
		})
	var top := deck_manager.top_discard()
	return {
		"phase":   phase,
		"current": current_player,
		"cutter":  cutter_index,
		"turn":    turn_number,
		"num":     num_players,
		"deck":    deck_manager.deck_count(),
		"top":     top.to_dict(hide) if top else null,
		"tiplu":   deck_manager.tiplu.to_dict() if (deck_manager.tiplu and (seen or game_over)) else null,
		"humans":  human_seats,
		"live":    discard_live,
		"dealer":  dealer_index,
		"players": ps,
		"scores":  last_scores,
		"winner":  winner_index,
	}


func apply_snapshot(snap: Dictionary) -> void:
	phase          = snap["phase"] as Phase
	current_player = snap["current"]
	cutter_index   = snap["cutter"]
	turn_number    = snap["turn"]
	num_players    = snap["num"]
	human_seats    = snap["humans"]
	last_scores    = snap["scores"]
	winner_index   = snap["winner"]
	discard_live   = snap["live"]
	dealer_index   = snap["dealer"]

	players.clear()
	var hidden_idx := 0
	for i in snap["players"].size():
		var d : Dictionary = snap["players"][i]
		var p := PlayerData.new()
		p.player_index      = i
		p.player_name       = d["name"]
		p.is_human          = d["is_human"]
		p.has_opened        = d["opened"]
		p.has_seen_tiplu    = d["seen"]
		p.is_dublee_play    = d["dublee"]
		p.has_finished      = d["finished"]
		p.tunnelas_declared = d["ready"]
		var hand : Array[CardData] = _dicts_to_cards(d["hand"])
		while hand.size() < int(d["hand_count"]):
			hand.append(CardData.hidden(hidden_idx))
			hidden_idx += 1
		p.hand       = hand
		p.open_sets  = _dicts_to_sets(d["open_sets"])
		p.tunnelas   = _dicts_to_sets(d["tunnelas"])
		p.dublees    = _dicts_to_sets(d["dublees"])
		p.final_sets = _dicts_to_sets(d["final_sets"])
		p.set_meta("picked_up_id", d["picked"])
		players.append(p)

	var pile : Array[CardData] = []
	for i in int(snap["deck"]):
		pile.append(CardData.hidden(100000 + i))
	deck_manager.draw_pile = pile
	var disc : Array[CardData] = []
	if snap["top"] != null:
		disc.append(CardData.from_dict(snap["top"]))
	deck_manager.discard_pile = disc
	deck_manager.tiplu = CardData.from_dict(snap["tiplu"]) if snap["tiplu"] != null else null

	emit_signal("state_synced")


func _cards_to_dicts(cards: Array, hide: bool) -> Array:
	return cards.map(func(c: CardData): return c.to_dict(hide))

func _sets_to_dicts(sets: Array, hide: bool) -> Array:
	return sets.map(func(s: Array): return _cards_to_dicts(s, hide))

func _dicts_to_cards(dicts: Array) -> Array[CardData]:
	var out : Array[CardData] = []
	for d in dicts:
		out.append(CardData.from_dict(d))
	return out

func _dicts_to_sets(sets: Array) -> Array:
	var out : Array = []
	for s in sets:
		out.append(_dicts_to_cards(s))
	return out


# ══════════════════════════════════════════════════════════
#  PUBLIC GETTERS
# ══════════════════════════════════════════════════════════

func get_my_hand() -> Array[CardData]:
	return players[local_player].hand

func get_my_player() -> PlayerData:
	return players[local_player]

func is_my_turn() -> bool:
	return current_player == local_player

func get_tiplu() -> CardData:
	return deck_manager.tiplu

func top_discard() -> CardData:
	return deck_manager.top_discard()

func phase_label() -> String:
	match phase:
		Phase.WAITING:        return "Waiting"
		Phase.SETUP:          return "Setup"
		Phase.TUNNELA_WINDOW: return "Declare Tunnelas"
		Phase.DRAW:           return "Draw"
		Phase.PLAY:           return "Show / Throw"
		Phase.CUT_WINDOW:     return "Cut the Deck"
		Phase.GAME_OVER:      return "Game Over"
		_:                    return ""
