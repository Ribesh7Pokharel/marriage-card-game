extends Node

# ═══════════════════════════════════════════════════════
#  GameHistory.gd  (Autoload)
#  A log of finished ONLINE games, kept on this device
#  (phone, browser or computer) — not on the server, so
#  there's no database to fill up. Each entry has every
#  player's points and money so you can see who owes whom.
#
#  Entries older than RETENTION_DAYS are deleted
#  automatically whenever the log is loaded or saved.
# ═══════════════════════════════════════════════════════

const RETENTION_DAYS : int = 30
const MAX_ENTRIES    : int = 500
const SAVE_PATH      : String = "user://game_history.json"
const DAY            : int = 86400

var entries : Array = []   # Newest first


func _ready() -> void:
	_load()


# Called when an online game finishes
func record(results: Array, my_seat: int, table_code: String, mode: String, rate: int) -> void:
	if results.is_empty() or my_seat < 0 or my_seat >= results.size():
		return
	var players : Array = []
	for r in results:
		players.append({
			"name":   r["player_name"],
			"maal":   r["maal"],
			"net":    r["net"],
			"money":  r["money"],
			"seen":   r["has_seen"],
			"winner": r["is_winner"],
		})
	entries.push_front({
		"time":  int(Time.get_unix_time_from_system()),
		"table": table_code,
		"mode":  mode,
		"rate":  rate,
		"me":    my_seat,
		"players": players,
	})
	_prune()
	_save()


func clear() -> void:
	entries.clear()
	_save()


# Your total points / money over the last `days` days
func totals(days: int) -> Dictionary:
	var since : int = int(Time.get_unix_time_from_system()) - days * DAY
	var games := 0
	var net := 0
	var money := 0
	var wins := 0
	for e in entries:
		if int(e["time"]) < since:
			continue
		var me : Dictionary = e["players"][int(e["me"])]
		games += 1
		net += int(me["net"])
		money += int(me["money"])
		if me["winner"]:
			wins += 1
	return {"games": games, "net": net, "money": money, "wins": wins}


func _prune() -> void:
	var cutoff : int = int(Time.get_unix_time_from_system()) - RETENTION_DAYS * DAY
	entries = entries.filter(func(e): return int(e.get("time", 0)) >= cutoff)
	if entries.size() > MAX_ENTRIES:
		entries.resize(MAX_ENTRIES)


func _load() -> void:
	entries = []
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data : Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Array:
		entries = data
	var before := entries.size()
	_prune()
	if entries.size() != before:
		_save()   # Old games were deleted — write the trimmed log


func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(entries))
		f.close()
