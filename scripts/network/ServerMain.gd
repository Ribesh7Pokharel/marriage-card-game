extends Node

# ═══════════════════════════════════════════════════════
#  ServerMain.gd — stands in for the menu on a dedicated
#  (headless) server. All tables live under NetworkManager;
#  this just logs a short status line now and then.
# ═══════════════════════════════════════════════════════

const STATUS_EVERY : float = 600.0   # seconds


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = STATUS_EVERY
	t.autostart = true
	t.timeout.connect(_status)
	add_child(t)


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
