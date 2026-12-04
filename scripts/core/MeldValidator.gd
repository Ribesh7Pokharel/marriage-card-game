extends Node

# ═══════════════════════════════════════════════════════
#  MeldValidator.gd
#  What it does: Validates ALL card combinations in Marriage.
#  This is the referee of the game — it decides if a group
#  of cards is a legal combination or not.
#
#  Combinations it validates:
#  - Pure Sequence (same suit, consecutive, no wildcards)
#  - Dirty Sequence (same suit, consecutive, with wildcards)
#  - Tunnela (3 identical — same rank + suit)
#  - Triplet/Trial (3 same rank, ALL different suits)
#  - Dirty Triplet (2 same rank diff suits + wildcard)
#  - Dublee (2 identical — same rank + suit)
#  - Marriage Ground (Jhiplu-Tiplu-Poplu on floor)
#  - Marriage Hand (Tiplu at end of sequence + hand card)
#
#  LEARNING: This is a "pure logic" class — no visuals,
#  no signals, just functions that take cards and return
#  true/false or a result. Easy to test independently!
# ═══════════════════════════════════════════════════════


# ── RESULT CLASS ────────────────────────────────────────
# Instead of just returning true/false, we return a
# ValidationResult that tells us WHAT type it is.
# LEARNING: Inner classes are classes defined inside another
# class. They're only accessible through MeldValidator.

class ValidationResult:
	var is_valid    : bool   = false
	var meld_type   : String = ""    # "pure_sequence", "dirty_sequence", etc.
	var is_marriage : bool   = false
	var marriage_type: String = ""   # "ground" or "hand"
	var points      : int    = 0     # Base points for this meld

	func _init(valid: bool, type: String = "") -> void:
		is_valid  = valid
		meld_type = type

	static func invalid() -> ValidationResult:
		return ValidationResult.new(false, "")

	static func valid(type: String) -> ValidationResult:
		return ValidationResult.new(true, type)


# ── MAIN VALIDATION ENTRY POINT ─────────────────────────
# This is the function GameState will call.
# Pass in cards and whether the player has seen the Tiplu.
# Returns a ValidationResult.
#
# LEARNING: "tiplu_seen" changes what's valid —
# before seeing Tiplu: only Pure Sequence and Tunnela allowed
# after seeing Tiplu: Dirty Sequence, Triplet, Dirty Triplet too

func validate(cards: Array[CardData], tiplu_seen: bool = false) -> ValidationResult:
	if cards.size() < 2:
		return ValidationResult.invalid()

	# Always check pure combinations first (no wildcards)
	var pure_result := _check_pure(cards)
	if pure_result.is_valid:
		return pure_result

	# Dirty combinations only available after seeing Tiplu
	if tiplu_seen:
		var dirty_result := _check_dirty(cards)
		if dirty_result.is_valid:
			return dirty_result

	return ValidationResult.invalid()


# ── VALIDATE FOR OPENING (showing 3 sets) ───────────────
# Stricter rules — only Pure Sequence or Tunnela allowed.
# NO wildcards, NO dirty sequences, NO triplets.

func validate_for_opening(cards: Array[CardData]) -> ValidationResult:
	if cards.size() < 3:
		return ValidationResult.invalid()

	# Check Pure Sequence
	var seq := _check_pure_sequence(cards)
	if seq.is_valid:
		return seq

	# Check Tunnela (3 identical same suit)
	var tun := _check_tunnela(cards)
	if tun.is_valid:
		return tun

	return ValidationResult.invalid()


# ── VALIDATE DUBLEE ─────────────────────────────────────
# Dublee = exactly 2 identical cards (same rank + same suit)
# from different physical decks.
# NO jokers allowed as wildcards for Dublees.

func validate_dublee(cards: Array[CardData]) -> ValidationResult:
	if cards.size() != 2:
		return ValidationResult.invalid()

	var a := cards[0]
	var b := cards[1]

	# Must be same rank and same suit
	if not a.same_face_as(b):
		return ValidationResult.invalid()

	# Must be from different physical decks
	if a.deck_index == b.deck_index:
		return ValidationResult.invalid()

	# No jokers allowed
	if a.is_wild_joker or b.is_wild_joker:
		return ValidationResult.invalid()

	return ValidationResult.valid("dublee")


# ── CHECK MARRIAGE ───────────────────────────────────────
# Marriage Ground: player shows Jhiplu-Tiplu-Poplu as
# one of their opening 3 sets.
#
# Marriage Hand: Tiplu is at EITHER END of a shown sequence
# AND the player holds the extending card in hand.
#
# LEARNING: We pass the tiplu card explicitly so this
# function works without needing access to DeckManager.

func check_ground_marriage(open_sets: Array) -> bool:
	# Look through all shown sets for Jhiplu-Tiplu-Poplu
	for set_cards in open_sets:
		var cards : Array[CardData] = set_cards
		if _is_ground_marriage(cards):
			return true
	return false

func check_hand_marriage(open_sets: Array, hand: Array[CardData]) -> bool:
	# Check each shown set — is Tiplu at either end?
	# And does the hand contain the extending card?
	for set_cards in open_sets:
		var cards : Array[CardData] = set_cards
		if _is_hand_marriage(cards, hand):
			return true
	return false

func _is_ground_marriage(cards: Array[CardData]) -> bool:
	if cards.size() < 3:
		return false
	# A ground marriage set contains Jhiplu + Tiplu + Poplu
	var has_tiplu  := cards.any(func(c: CardData): return c.role == CardData.Role.TIPLU)
	var has_jhiplu := cards.any(func(c: CardData): return c.role == CardData.Role.JHIPLU)
	var has_poplu  := cards.any(func(c: CardData): return c.role == CardData.Role.POPLU)
	return has_tiplu and has_jhiplu and has_poplu

func _is_hand_marriage(set_cards: Array[CardData], hand: Array[CardData]) -> bool:
	if set_cards.is_empty():
		return false

	# Sort the set by rank value
	var sorted := set_cards.duplicate()
	sorted.sort_custom(func(a: CardData, b: CardData): return a.rank_value < b.rank_value)

	var lowest  := sorted.front() as CardData
	var highest := sorted.back()  as CardData

	# Is Tiplu at the LOW end? Then we need Jhiplu in hand
	if lowest.role == CardData.Role.TIPLU:
		return hand.any(func(c: CardData):
			return c.role == CardData.Role.JHIPLU and c.suit == lowest.suit
		)

	# Is Tiplu at the HIGH end? Then we need Poplu in hand
	if highest.role == CardData.Role.TIPLU:
		return hand.any(func(c: CardData):
			return c.role == CardData.Role.POPLU and c.suit == highest.suit
		)

	return false


# ══════════════════════════════════════════════════════════
#  PURE COMBINATION CHECKS (no wildcards)
# ══════════════════════════════════════════════════════════

func _check_pure(cards: Array[CardData]) -> ValidationResult:
	# Check each pure type
	var seq := _check_pure_sequence(cards)
	if seq.is_valid: return seq

	var tun := _check_tunnela(cards)
	if tun.is_valid: return tun

	var tri := _check_triplet(cards)
	if tri.is_valid: return tri

	var dub := validate_dublee(cards)
	if dub.is_valid: return dub

	return ValidationResult.invalid()


# ── PURE SEQUENCE ────────────────────────────────────────
# 3+ consecutive cards of the SAME suit, NO wildcards.
# Ace rule: A-2-3 valid, Q-K-A valid, K-A-2 INVALID.

func _check_pure_sequence(cards: Array[CardData]) -> ValidationResult:
	if cards.size() < 3:
		return ValidationResult.invalid()

	# No wildcards allowed in pure sequence
	if cards.any(func(c: CardData): return c.is_wild_joker):
		return ValidationResult.invalid()

	# All cards must be same suit
	var suit := cards[0].suit
	if suit == CardData.Suit.JOKER:
		return ValidationResult.invalid()

	if not cards.all(func(c: CardData): return c.suit == suit):
		return ValidationResult.invalid()

	var ranks : Array = cards.map(func(c: CardData): return c.rank_value)

	# Ace can be low (A-2-3) or high (Q-K-A), but never wrap (K-A-2)
	var ok := _is_consecutive(ranks)
	if not ok and ranks.has(1):
		ok = _is_consecutive(ranks.map(func(r: int): return 14 if r == 1 else r))

	if not ok:
		return ValidationResult.invalid()

	var result := ValidationResult.valid("pure_sequence")
	if _is_ground_marriage(cards):
		result.is_marriage    = true
		result.marriage_type  = "ground"
	return result


func _is_consecutive(ranks: Array) -> bool:
	var s := ranks.duplicate()
	s.sort()
	for i in range(1, s.size()):
		if s[i] - s[i - 1] != 1:
			return false
	return true


# Number of wildcards needed to fill the gaps between these ranks.
# Returns -1 if there is a duplicate rank (impossible sequence).
func _gaps_needed(ranks: Array) -> int:
	var s := ranks.duplicate()
	s.sort()
	var gaps := 0
	for i in range(1, s.size()):
		var diff : int = s[i] - s[i - 1]
		if diff == 0:
			return -1
		gaps += diff - 1
	return gaps


# ── TUNNELA ──────────────────────────────────────────────
# Exactly 3 cards — same rank AND same suit.
# All 3 must come from different physical decks.
# NO wildcards.

func _check_tunnela(cards: Array[CardData]) -> ValidationResult:
	if cards.size() != 3:
		return ValidationResult.invalid()

	# Special case: 3 Wild Jokers = valid tunnela!
	if cards.all(func(c: CardData): return c.is_wild_joker):
		# Must be from different decks
		var deck_indices_j := cards.map(func(c: CardData): return c.deck_index)
		var unique_decks_j := {}
		for idx in deck_indices_j:
			if unique_decks_j.has(idx):
				return ValidationResult.invalid()
			unique_decks_j[idx] = true
		return ValidationResult.valid("tunnela")

	# No wildcards for normal tunnela
	if cards.any(func(c: CardData): return c.is_wild_joker):
		return ValidationResult.invalid()

	var ref : CardData = cards[0]

	# All must be same rank and same suit
	if not cards.all(func(c: CardData): return c.same_face_as(ref)):
		return ValidationResult.invalid()

	# All must be from different physical decks
	var deck_indices := cards.map(func(c: CardData): return c.deck_index)
	var unique_decks := {}
	for idx in deck_indices:
		if unique_decks.has(idx):
			return ValidationResult.invalid()
		unique_decks[idx] = true

	return ValidationResult.valid("tunnela")


# ── TRIPLET (TRIAL) ──────────────────────────────────────
# Exactly 3 cards — same rank, ALL DIFFERENT suits.
# This is the "Trial" or "Tanela" with different suits.
# NO wildcards.

func _check_triplet(cards: Array[CardData]) -> ValidationResult:
	if cards.size() != 3:
		return ValidationResult.invalid()

	# No wildcards
	if cards.any(func(c: CardData): return c.is_wild_joker):
		return ValidationResult.invalid()

	var ref := cards[0]

	# All must be same rank
	if not cards.all(func(c: CardData): return c.rank == ref.rank):
		return ValidationResult.invalid()

	# All must be DIFFERENT suits
	var suits := cards.map(func(c: CardData): return c.suit)
	var unique_suits := {}
	for s in suits:
		if unique_suits.has(s):
			return ValidationResult.invalid()  # Duplicate suit!
		unique_suits[s] = true

	# No joker suits
	if suits.has(CardData.Suit.JOKER):
		return ValidationResult.invalid()

	return ValidationResult.valid("triplet")


# ══════════════════════════════════════════════════════════
#  DIRTY COMBINATION CHECKS (with wildcards)
#  Only available AFTER seeing the Tiplu
# ══════════════════════════════════════════════════════════

func _check_dirty(cards: Array[CardData]) -> ValidationResult:
	var seq := _check_dirty_sequence(cards)
	if seq.is_valid: return seq

	var tri := _check_dirty_triplet(cards)
	if tri.is_valid: return tri

	return ValidationResult.invalid()


# ── DIRTY SEQUENCE ────────────────────────────────────────
# Consecutive cards same suit WITH wildcards filling gaps.
# Wildcards: Wild Joker, Tiplu, Jhiplu, Poplu, Alter,
#            Ordinary Joker (all can sub for missing cards)

func _check_dirty_sequence(cards: Array[CardData]) -> ValidationResult:
	if cards.size() < 3:
		return ValidationResult.invalid()

	var wildcards  := cards.filter(func(c: CardData): return c.is_wildcard or c.is_wild_joker)
	var non_wilds  := cards.filter(func(c: CardData): return not c.is_wildcard and not c.is_wild_joker)

	# Need at least 1 non-wildcard to determine the suit
	if non_wilds.is_empty():
		return ValidationResult.invalid()

	# All non-wildcards must be same suit
	var suit := (non_wilds[0] as CardData).suit
	if suit == CardData.Suit.JOKER:
		return ValidationResult.invalid()

	if not non_wilds.all(func(c: CardData): return c.suit == suit):
		return ValidationResult.invalid()

	var ranks : Array = non_wilds.map(func(c: CardData): return c.rank_value)
	var gaps_needed : int = _gaps_needed(ranks)
	if ranks.has(1):
		var high := _gaps_needed(ranks.map(func(r: int): return 14 if r == 1 else r))
		if high >= 0 and (gaps_needed < 0 or high < gaps_needed):
			gaps_needed = high
	if gaps_needed < 0:
		return ValidationResult.invalid()  # Duplicate rank

	var wildcards_available : int = wildcards.size()

	if gaps_needed <= wildcards_available:
		var result := ValidationResult.valid("dirty_sequence")
		# Check if this forms a marriage (Jhiplu-Tiplu-Poplu dirty)
		if _is_ground_marriage(cards):
			result.is_marriage   = true
			result.marriage_type = "ground"
		return result

	return ValidationResult.invalid()


# ── DIRTY TRIPLET ────────────────────────────────────────
# 2 cards same rank DIFFERENT suits + 1 wildcard.
# INVALID: 2 cards same rank SAME suit + wildcard.
# INVALID: 2 identical cards + wildcard (same rank + same suit).

func _check_dirty_triplet(cards: Array[CardData]) -> ValidationResult:
	if cards.size() != 3:
		return ValidationResult.invalid()

	var wildcards := cards.filter(func(c: CardData): return c.is_wildcard or c.is_wild_joker)
	var non_wilds := cards.filter(func(c: CardData): return not c.is_wildcard and not c.is_wild_joker)

	# Must have exactly 1 wildcard and 2 non-wildcards
	if wildcards.size() != 1 or non_wilds.size() != 2:
		return ValidationResult.invalid()

	var a := non_wilds[0] as CardData
	var b := non_wilds[1] as CardData

	# Both non-wildcards must be same rank
	if a.rank != b.rank:
		return ValidationResult.invalid()

	# Both non-wildcards must be DIFFERENT suits
	# (This is the critical rule — same suit = invalid!)
	if a.suit == b.suit:
		return ValidationResult.invalid()

	# No joker suits
	if a.suit == CardData.Suit.JOKER or b.suit == CardData.Suit.JOKER:
		return ValidationResult.invalid()

	return ValidationResult.valid("dirty_triplet")


# ══════════════════════════════════════════════════════════
#  HELPER UTILITIES
# ══════════════════════════════════════════════════════════

# Find `count` disjoint 3-card sets in `cards`.
# opening = true  -> only Pure Sequences / Tunnelas (for showing to see Tiplu)
# opening = false -> any valid set (dirty allowed if tiplu_seen)
# Returns an Array of Array[CardData], or [] if not found.
var _budget : int = 0

func find_sets(cards: Array[CardData], count: int, tiplu_seen: bool, opening: bool) -> Array:
	if count <= 0:
		return []
	var cands := _candidate_triples(cards, tiplu_seen, opening)
	var chosen : Array = []
	_budget = 20000
	if _pick_disjoint(cands, 0, count, {}, chosen):
		return chosen
	return []

func _validate_kind(cards: Array[CardData], tiplu_seen: bool, opening: bool) -> bool:
	if opening:
		return validate_for_opening(cards).is_valid
	return validate(cards, tiplu_seen).is_valid

func _is_wild_for(card: CardData, tiplu_seen: bool) -> bool:
	if card.is_wild_joker:
		return true
	return tiplu_seen and card.is_wildcard

func _candidate_triples(cards: Array[CardData], tiplu_seen: bool, opening: bool) -> Array:
	var out : Array = []
	var n := cards.size()
	var use_wilds := tiplu_seen and not opening
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var combo : Array[CardData] = [cards[i], cards[j], cards[k]]
				# Cheap pre-filter: natural cards must share a suit or a rank
				var naturals : Array[CardData] = []
				for c in combo:
					if not (use_wilds and _is_wild_for(c, true)):
						naturals.append(c)
				if naturals.size() >= 2:
					var same_suit := true
					var same_rank := true
					for c in naturals:
						if c.suit != naturals[0].suit: same_suit = false
						if c.rank != naturals[0].rank: same_rank = false
					if not same_suit and not same_rank:
						continue
				if _validate_kind(combo, tiplu_seen, opening):
					out.append(combo)
	return out

func _pick_disjoint(cands: Array, start: int, count: int, used: Dictionary, chosen: Array) -> bool:
	if chosen.size() == count:
		return true
	_budget -= 1
	if _budget <= 0:
		return false
	for idx in range(start, cands.size()):
		var combo : Array = cands[idx]
		var clash := false
		for c in combo:
			if used.has(c.unique_id):
				clash = true
				break
		if clash:
			continue
		for c in combo:
			used[c.unique_id] = true
		chosen.append(combo)
		if _pick_disjoint(cands, idx + 1, count, used, chosen):
			return true
		chosen.pop_back()
		for c in combo:
			used.erase(c.unique_id)
	return false


# Split ALL of `cards` into valid sets (each 3+ cards), in any order.
# target_count >= 0 forces exactly that many sets.
# Returns Array of Array[CardData], or [] if impossible.
func partition_into_sets(cards: Array[CardData], tiplu_seen: bool, opening: bool, target_count: int = -1) -> Array:
	var out : Array = []
	_budget = 30000
	if _partition_rec(cards.duplicate(), tiplu_seen, opening, target_count, out):
		return out
	return []

func _partition_rec(remaining: Array[CardData], tiplu_seen: bool, opening: bool, target: int, out: Array) -> bool:
	if remaining.is_empty():
		return target < 0 or out.size() == target
	if target >= 0 and out.size() >= target:
		return false
	if remaining.size() < 3:
		return false

	var first : CardData = remaining[0]
	var rest  : Array[CardData] = remaining.slice(1)
	for size in range(2, rest.size() + 1):
		var leftover : int = rest.size() - size
		if leftover == 1 or leftover == 2:
			continue  # Can't form a set from 1-2 cards
		for combo in _get_combinations(rest, size):
			_budget -= 1
			if _budget <= 0:
				return false
			var group : Array[CardData] = [first]
			group.append_array(combo)
			if not _validate_kind(group, tiplu_seen, opening):
				continue
			var left : Array[CardData] = []
			for c in rest:
				if not combo.has(c):
					left.append(c)
			out.append(group)
			if _partition_rec(left, tiplu_seen, opening, target, out):
				return true
			out.pop_back()
	return false

# RULE: you may only pick up the top discard if you can use it in a set
# with cards already in your hand.
#   allow_dublee = true -> pairing it with an identical card also counts
func can_use_discard(card: CardData, hand: Array[CardData], tiplu_seen: bool, allow_dublee: bool) -> bool:
	if allow_dublee:
		for h in hand:
			var pair : Array[CardData] = [h, card]
			if validate_dublee(pair).is_valid:
				return true
	for i in hand.size():
		for j in range(i + 1, hand.size()):
			var combo : Array[CardData] = [hand[i], hand[j], card]
			if validate(combo, tiplu_seen).is_valid:
				return true
	return false

# Kept for compatibility: returns [ [set, set, set] ] or []
func find_opening_sets(hand: Array[CardData]) -> Array:
	var sets := find_sets(hand, 3, false, true)
	return [sets] if not sets.is_empty() else []

# Generate all combinations of k cards from array
func _get_combinations(arr: Array[CardData], k: int) -> Array:
	var result : Array = []
	var combo  : Array[CardData] = []
	_combo_helper(arr, k, 0, combo, result)
	return result

func _combo_helper(
	arr    : Array[CardData],
	k      : int,
	start  : int,
	current: Array[CardData],
	result : Array
) -> void:
	if current.size() == k:
		result.append(current.duplicate())
		return
	for i in range(start, arr.size()):
		current.append(arr[i])
		_combo_helper(arr, k, i + 1, current, result)
		current.pop_back()

# Quick check: does this hand have any valid opening sets?
# Used by CPU AI to decide strategy
func has_any_opening_sets(hand: Array[CardData]) -> bool:
	return not find_opening_sets(hand).is_empty()

# Type label for display
func type_label(meld_type: String) -> String:
	match meld_type:
		"pure_sequence":  return "Pure Sequence"
		"dirty_sequence": return "Dirty Sequence"
		"tunnela":        return "Tunnela"
		"triplet":        return "Triplet"
		"dirty_triplet":  return "Dirty Triplet"
		"dublee":         return "Dublee"
		_:                return "Unknown"
