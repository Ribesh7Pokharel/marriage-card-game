extends Node

# ═══════════════════════════════════════════════════════
#  GameConfig.gd  (Autoload)
#  ONE place for every rule option and point value, taken
#  from the "Marriage: How to Play" rule book.
#  The Rules page, the in-game Points window and the scoring
#  code all read from here, so what players see is always
#  exactly what the game calculates.
# ═══════════════════════════════════════════════════════

# ── TABLE SETTINGS (chosen in the menu / lobby) ─────────
# Game mode — what happens to the Maal of players who never saw the Tiplu:
#   "normal": it still counts      "murder": it is disregarded (0)
#   "kidnap": it is given to the winner
var game_mode         : String = "murder"
var rate_per_point    : int    = 1      # Money per point (0 = points only)
var cpu_difficulty    : int    = 1      # 0 Easy, 1 Medium, 2 Hard

const MODES       : Array[String] = ["normal", "murder", "kidnap"]
const MODE_LABELS : Array[String] = [
	"Normal — unseen Maal still counts",
	"Murder — unseen Maal is disregarded",
	"Kidnap — unseen Maal goes to the winner",
]

# ── ONLINE ──────────────────────────────────────────────
# The permanent online server (e.g. your Render service). Players' Join
# box is pre-filled with this, so a friend only types their name.
# Put your server's address here after deploying, e.g.
#   const DEFAULT_SERVER := "marriage-ribesh.onrender.com"
const DEFAULT_SERVER := "marriage-server-nwfu.onrender.com"

# ── DECK ────────────────────────────────────────────────
const NUM_DECKS              : int = 3
const WILD_JOKERS_PER_DECK   : int = 1   # 3 decks → 3 Wild Jokers (159 cards)

# ── CARD POINTS: [single, double, triple]  (-1 = not possible) ──
# "Double / triple" = holding 2 or 3 of the same card.
const CARD_POINTS : Dictionary = {
	"wild_joker":     [5, 15, 25],
	"tiplu":          [3, 8, -1],
	"jhiplu":         [2, 5, 10],
	"poplu":          [2, 5, 10],
	"alter":          [5, 15, 25],
	"ordinary_joker": [0, 0, 0],
}
const MARRIAGE_TABLE : Array[int] = [15, 35]   # Jhiplu-Tiplu-Poplu laid as one sequence
const MARRIAGE_HAND  : Array[int] = [10, 30]   # Tiplu ends a laid sequence + you hold the next card

# ── TUNNELA POINTS (shown at the start, only if you saw the Tiplu) ──
const TUNNELA_POINTS : Dictionary = {
	"normal":         [5, 15, 25],
	"ordinary_joker": [10, 20, 30],
	"jhiplu":         [20, 35, -1],
	"poplu":          [20, 35, -1],
	"alter":          [35, -1, -1],
	"wild_joker":     [35, -1, -1],   # Three Wild Jokers
}

const CARD_NAMES : Dictionary = {
	"wild_joker": "Wild Joker", "tiplu": "Tiplu", "jhiplu": "Jhiplu",
	"poplu": "Poplu", "alter": "Alter", "ordinary_joker": "Ordinary Joker",
	"normal": "Normal",
}

# ── GAME BONUS paid to the winner by each opponent ──────
const BONUS_FROM_SEEN    : int = 3
const BONUS_FROM_UNSEEN  : int = 10
const BONUS_DUBLEE_WIN   : int = 5  # Extra from everyone if winner finished on 8 Dublees

# ── TABLE LIMITS ────────────────────────────────────────
const MIN_PLAYERS : int = 2
const MAX_PLAYERS : int = 5


# Points for holding `qty` of one kind, using a [single, double, triple] row.
# More than the table covers (or a "—" entry) adds single points per extra card.
static func tiered(row: Array, qty: int) -> int:
	if qty <= 0:
		return 0
	var idx : int = min(qty, row.size()) - 1
	while idx > 0 and row[idx] < 0:
		idx -= 1
	return row[idx] + (qty - (idx + 1)) * row[0]


func mode_index() -> int:
	return max(0, MODES.find(game_mode))


func mode_name() -> String:
	return game_mode.capitalize()


func to_dict() -> Dictionary:
	return {
		"game_mode":      game_mode,
		"rate_per_point": rate_per_point,
		"cpu_difficulty": cpu_difficulty,
	}


func from_dict(d: Dictionary) -> void:
	game_mode      = d.get("game_mode", game_mode)
	rate_per_point = d.get("rate_per_point", rate_per_point)
	cpu_difficulty = d.get("cpu_difficulty", cpu_difficulty)


func settings_summary() -> String:
	return "Mode: %s  ·  Rate: %d per point" % [mode_name(), rate_per_point]


func _tier_text(v: int) -> String:
	return "—" if v < 0 else str(v)


# BBCode points tables — used by the Rules page and the in-game Points button
func points_table_bbcode() -> String:
	var t := "[b]Card points (Maal)[/b] — each card counts toward ONE item only, so a marriage replaces its cards' own points.\n"
	t += "[table=4]"
	t += _row4("[b]Card[/b]", "[b]Single[/b]", "[b]Double[/b]", "[b]Triple[/b]")
	for key in ["wild_joker", "tiplu", "jhiplu", "poplu", "alter", "ordinary_joker"]:
		var r : Array = CARD_POINTS[key]
		t += _row4(CARD_NAMES[key], _tier_text(r[0]), _tier_text(r[1]), _tier_text(r[2]))
	t += _row4("Marriage on the table", str(MARRIAGE_TABLE[0]), str(MARRIAGE_TABLE[1]), "—")
	t += _row4("Marriage in hand", str(MARRIAGE_HAND[0]), str(MARRIAGE_HAND[1]), "—")
	t += "[/table]\n"
	t += "[color=#bbbbbb]Table marriage: Jhiplu, Tiplu and Poplu laid as one opening sequence. Hand marriage: the Tiplu ends one of your laid sequences and you hold the next card of that suit.[/color]\n\n"

	t += "[b]Tunnela points[/b] — Tunnelas shown at the start, only if you have also seen the Tiplu. Double / triple = two or three Tunnelas of that kind.\n"
	t += "[table=4]"
	t += _row4("[b]Tunnela of[/b]", "[b]Single[/b]", "[b]Double[/b]", "[b]Triple[/b]")
	for key in ["normal", "ordinary_joker", "jhiplu", "poplu", "alter", "wild_joker"]:
		var r2 : Array = TUNNELA_POINTS[key]
		var label : String = "Three Wild Jokers" if key == "wild_joker" else CARD_NAMES[key]
		t += _row4(label, _tier_text(r2[0]), _tier_text(r2[1]), _tier_text(r2[2]))
	t += "[/table]\n\n"

	t += "[b]Payment[/b]\n"
	t += "Each opponent pays the winner:  [b]T + w − (n × S)[/b]\n"
	t += "• n = number of players, T = everyone's card points added together, S = that opponent's card points.\n"
	t += "• w = %d if they saw the Tiplu, %d if not, +%d if the winner finished on eight Dublees.\n" % [
		BONUS_FROM_SEEN, BONUS_FROM_UNSEEN, BONUS_DUBLEE_WIN]
	t += "• A negative result means the winner pays that opponent.\n"
	t += "• Mode [b]%s[/b]: " % mode_name()
	match game_mode:
		"normal": t += "players who never saw the Tiplu still count their Maal.\n"
		"murder": t += "players who never saw the Tiplu have their Maal disregarded (0).\n"
		"kidnap": t += "players who never saw the Tiplu lose their Maal to the winner.\n"
	if rate_per_point > 0:
		t += "• Money = points × %d.\n" % rate_per_point
	return t


func _row4(a: String, b: String, c: String, d: String) -> String:
	return "[cell]%s     [/cell][cell]%s   [/cell][cell]%s   [/cell][cell]%s[/cell]" % [a, b, c, d]
