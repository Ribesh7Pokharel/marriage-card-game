extends Node

# ═══════════════════════════════════════════════════════
#  ServerMain.gd — stands in for the menu on a dedicated
#  (headless) server. All tables live under NetworkManager;
#  this just logs a short status line now and then.
# ═══════════════════════════════════════════════════════

const STATUS_EVERY : float = 600.0   # seconds
const STATS_EVERY  : float = 3.0     # seconds


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = STATUS_EVERY
	t.autostart = true
	t.timeout.connect(_status)
	add_child(t)
	# Numbers for the "players online" line (served by server/front.py at /stats)
	var st := Timer.new()
	st.wait_time = STATS_EVERY
	st.autostart = true
	st.timeout.connect(_write_stats)
	add_child(st)
	_write_stats()


func _write_stats() -> void:
	var path := OS.get_environment("STATS_FILE")
	if path == "":
		path = "/tmp/marriage_stats.json"
	var players := 0
	var waiting := 0
	for code in NetworkManager.tables:
		var tb = NetworkManager.tables[code]
		players += tb.lobby.size()
		if tb.open and not tb.in_game:
			waiting += tb.lobby.size()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({ "players": players, "open_waiting": waiting, "tables": NetworkManager.tables.size() }))
		f.close()


func _status() -> void:
	var playing := 0
	var players := 0
	var open := 0
	for code in NetworkManager.tables:
		var tb = NetworkManager.tables[code]
		players += tb.lobby.size()
		if tb.in_game:
			playing += 1
		if tb.open:
			open += 1
	print("[Server] %d tables (%d playing, %d open), %d players online" % [NetworkManager.tables.size(), playing, open, players])
