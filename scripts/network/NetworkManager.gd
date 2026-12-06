extends Node

# ═══════════════════════════════════════════════════════
#  NetworkManager.gd  (Autoload)
#  Online play over WebSockets — works in the browser
#  (phones included), the Android app and desktop.
#
#  TABLES (rooms): a dedicated server can run many tables at
#  once. Each has a short code like "K7QM", its own players,
#  settings, game and CPUs. Join with a code to sit at a
#  friend's table, or leave the code empty to start a new one.
#  The first player at a table is its LEADER (settings + Start).
#
#  OPEN TABLES (Quick Play): anyone can be seated with strangers.
#  They have fixed settings (points only, never money), start on
#  their own after a short countdown with CPUs in empty seats, and
#  players who stop playing are replaced by a CPU.
#
#  Two ways to run tables:
#  • Dedicated server (Render / tools/host_online.sh): headless,
#    no player of its own, any number of tables.
#  • Player host (desktop / Android app, same Wi-Fi): one table
#    hosted by that player; friends join by IP (no code needed).
#
#  The host side runs the real game and is the referee: players
#  only send actions, it checks every rule and sends each player
#  a snapshot of only what they are allowed to see.
# ═══════════════════════════════════════════════════════

signal lobby_changed
signal connection_failed(reason: String)
signal joined_lobby
signal connect_progress(message: String)   # "Waking the server up…" while retrying
signal session_changed   # Running totals at my table were updated
signal chat_received(seat: int, text: String)   # Quick chat at an open table

const DEFAULT_PORT : int = 7777
const GAME_SCENE   : String = "res://scenes/screens/GameScene.tscn"
const MENU_SCENE   : String = "res://scenes/screens/MainMenu.tscn"
const BUFFER_SIZE  : int = 1 << 20   # 1 MB — snapshots are small, but be generous
const MAX_TABLES   : int = 60         # Safety limit for a small free server
const CODE_CHARS   : String = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"   # No 0/O, 1/I/L
const CODE_LENGTH  : int = 4
const HOME_CODE    : String = "HOME"  # The single table of a player host
const QUICK_CODE   : String = "*"     # "Seat me at any open table"

# Open tables (Quick Play)
const OPEN_SEATS      : int   = 5
const OPEN_FIRST_WAIT : float = 30.0   # Seconds to wait for others before the first game
const OPEN_FULL_WAIT  : float = 4.0    # Table filled up → start almost straight away
const OPEN_NEXT_WAIT  : float = 25.0   # Time on the score sheet before the next game
const AWAY_LIMIT      : float = 75.0   # A player who doesn't act this long is replaced by a CPU
# Quick chat at open tables: preset messages only (no free typing with strangers)
const QUICK_CHAT : Array[String] = [
	"Namaste!", "Good luck!", "Nice move!", "Well played!", "Ramro khel!",
	"Oops!", "Thanks!", "Hurry up, please", "Good game!", "One more?", "Sorry, gotta go",
]
const CHAT_GAP_MS : int = 2500   # One message every 2.5 s per player at most
const OPEN_CONFIG : Dictionary = { "game_mode": "murder", "rate_per_point": 0, "cpu_difficulty": 1 }

# Actions a client is allowed to ask the host to perform
const ALLOWED_ACTIONS : Array[String] = [
	"declare_tunnela", "player_ready", "draw_from_deck", "pick_up_discard",
	"show_opening_sets", "show_dublee_opening", "player_cuts_top",
	"player_cuts_bottom", "discard_card", "declare_finish_sequence",
	"declare_finish_dublee",
]

# ── One table on the host side ──────────────────────────
class Table:
	var code       : String = ""
	var gs         : Node = null      # This table's GameState
	var holder     : Node = null      # Owns gs / deck / CPUs (dedicated server only)
	var cpus       : Array = []
	var lobby      : Dictionary = {}  # peer_id -> {name, seat}
	var seat_count : int = 5
	var leader_id  : int = 0
	var in_game    : bool = false
	var config     : Dictionary = {}  # {game_mode, rate_per_point, cpu_difficulty}
	var queued     : bool = false     # A snapshot broadcast is pending
	var session    : Dictionary = {}  # name -> {games, net, money}: running totals at this table
	var conns      : Array = []       # [signal, callable] to undo on close
	var open       : bool = false     # Open table (Quick Play) — strangers welcome
	var start_at   : int = 0          # Open table: msec when the next game starts (0 = no countdown)
	var waiting_on : String = ""      # Open table: who the game is waiting for...
	var waiting_since : int = 0       # ...and since when (msec)
	var voice      : Dictionary = {}  # peer_id -> true: in the table's voice chat


# ── What THIS player sees (their own table) ─────────────
var my_name    : String = "Player"
var seat_count : int    = 5
var in_game    : bool   = false
var dedicated  : bool   = false   # Is the table on a dedicated server?
var leader_id  : int    = 0
var table_code : String = ""
var last_error : String = ""      # Shown on the main menu after a disconnect
var server_port: int    = DEFAULT_PORT
var lobby      : Dictionary = {}  # peer_id -> {name, seat} at my table
var server_address : String = ""  # What the player typed (for invite links)
# Running totals at my table since it was created: [{name, games, net, money}]
var session_totals : Array = []
var table_open : bool = false     # Is my table an open (Quick Play) table?
var start_deadline : int = 0      # Open table: msec (local clock) when the next game starts
var chat_muted : bool = false     # Hide other players' quick-chat messages
var _last_chat : Dictionary = {}  # Host: peer_id -> msec of their last message

# ── Host side ───────────────────────────────────────────
var is_dedicated_server : bool = false
var tables     : Dictionary = {}  # code -> Table
var peer_table : Dictionary = {}  # peer_id -> code

var _peer : WebSocketMultiplayerPeer = null

# Free hosting (e.g. Render) puts the server to sleep when nobody plays;
# the first connection wakes it, which can take about a minute. Retry
# instead of failing straight away.
const MAX_CONNECT_ATTEMPTS : int = 8
const HANDSHAKE_TIMEOUT    : float = 15.0
var _join_url      : String = ""
var _join_code     : String = ""
var _join_attempts : int    = 0


func _ready() -> void:
	randomize()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	# `godot --headless -- --server [--port 7777]` runs a dedicated server
	var args := OS.get_cmdline_user_args()
	if args.has("--server"):
		var i := args.find("--port")
		if i >= 0 and i + 1 < args.size():
			server_port = int(args[i + 1])
		elif OS.get_environment("PORT").is_valid_int():
			server_port = int(OS.get_environment("PORT"))   # Cloud hosts pass the port this way
		_start_dedicated_server.call_deferred()


# ── STATE QUERIES ───────────────────────────────────────
func is_online() -> bool:
	return _peer != null

func is_host() -> bool:
	return is_online() and multiplayer.is_server()

func is_client() -> bool:
	return is_online() and not multiplayer.is_server()

func my_peer_id() -> int:
	return multiplayer.get_unique_id()

# Can this player change settings / start the game?
func can_manage() -> bool:
	if is_host() and not is_dedicated_server:
		return true
	# Only once we're really in the lobby (while connecting, both ids are 0)
	return is_client() and leader_id != 0 and lobby.has(my_peer_id()) and leader_id == my_peer_id()

# Open table: whole seconds until the next game starts (-1 = no countdown)
func seconds_to_start() -> int:
	if start_deadline == 0:
		return -1
	return maxi(0, ceili((start_deadline - Time.get_ticks_msec()) / 1000.0))


func can_host_here() -> bool:
	return not OS.has_feature("web")   # Browsers can't open a server


# The address the Play Online screen asks for "players online"
# (only hosted servers have it — not a host on your Wi-Fi)
static func stats_url(address: String) -> String:
	var url := server_url(address)
	if not url.begins_with("wss://"):
		return ""
	var host := url.substr(6).split("/")[0]
	return "https://%s/stats" % host


# ── HOST / JOIN / LEAVE ─────────────────────────────────
func _new_peer() -> WebSocketMultiplayerPeer:
	var p := WebSocketMultiplayerPeer.new()
	p.inbound_buffer_size = BUFFER_SIZE
	p.outbound_buffer_size = BUFFER_SIZE
	p.max_queued_packets = 4096
	return p


# A player hosts one table from their own app (desktop / Android)
func host_game(player_name: String, port: int = DEFAULT_PORT) -> String:
	leave()
	if not can_host_here():
		return "Browsers can't host — join a table instead."
	my_name = _clean_name(player_name)
	_peer = _new_peer()
	var err := _peer.create_server(port)
	if err != OK:
		_peer = null
		return "Could not host on port %d (is another game already running?)" % port
	multiplayer.multiplayer_peer = _peer
	is_dedicated_server = false
	var t := Table.new()
	t.code = HOME_CODE
	t.gs = GameState                  # The host plays on the normal game screen
	t.config = GameConfig.to_dict()
	t.lobby = { 1: { "name": my_name, "seat": 0 } }
	t.leader_id = 1
	tables[t.code] = t
	peer_table[1] = t.code
	_hook_table(t)
	_send_lobby(t)
	return ""


func _start_dedicated_server() -> void:
	leave()
	_peer = _new_peer()
	var err := _peer.create_server(server_port)
	if err != OK:
		push_error("[Server] Could not listen on port %d" % server_port)
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = _peer
	is_dedicated_server = true
	# Swap the menu for a quiet server node
	var server := load("res://scripts/network/ServerMain.gd").new() as Node
	server.name = "ServerMain"
	get_tree().root.add_child(server)
	var old := get_tree().current_scene
	get_tree().current_scene = server
	if old:
		old.queue_free()
	var tick := Timer.new()
	tick.wait_time = 1.0
	tick.autostart = true
	tick.timeout.connect(_open_tables_tick)
	add_child(tick)
	print("[Server] Marriage server listening on port %d (WebSocket, multi-table)" % server_port)


# address: "192.168.1.20", "192.168.1.20:7777", "my-table.onrender.com",
#          or a full ws:// / wss:// URL.
# code:    a friend's table code, or "" to start a new table.
func join_game(address: String, player_name: String, code: String = "", port: int = DEFAULT_PORT) -> String:
	leave()
	my_name = _clean_name(player_name)
	var url := server_url(address, port)
	if url == "":
		return "Type the server address first."
	server_address = address.strip_edges()
	_join_url = url
	_join_code = QUICK_CODE if code == QUICK_CODE else clean_code(code)
	_join_attempts = 0
	return _try_connect()


func _try_connect() -> String:
	_join_attempts += 1
	_peer = _new_peer()
	_peer.handshake_timeout = HANDSHAKE_TIMEOUT
	var err := _peer.create_client(_join_url)
	if err != OK:
		_peer = null
		return "Could not connect to %s" % _join_url
	multiplayer.multiplayer_peer = _peer
	return ""


static func clean_code(code: String) -> String:
	var out := ""
	for ch in code.strip_edges().to_upper():
		if CODE_CHARS.contains(ch):
			out += ch
	return out


static func server_url(address: String, port: int = DEFAULT_PORT) -> String:
	var a := address.strip_edges()
	if a == "":
		return ""
	if a.begins_with("ws://") or a.begins_with("wss://"):
		return a
	if a.begins_with("https://"):
		return "wss://" + a.substr(8).trim_suffix("/")
	if a.begins_with("http://"):
		return "ws://" + a.substr(7).trim_suffix("/")
	# Plain IP (or IP:port) → local network, no encryption
	var host := a.split(":")[0]
	var is_ip := host.split(".").size() == 4 and host.replace(".", "").is_valid_int()
	if is_ip or host == "localhost":
		return "ws://%s" % a if a.contains(":") else "ws://%s:%d" % [a, port]
	# A domain name (e.g. a hosted server) → secure WebSocket
	return "wss://" + a.trim_suffix("/")


func leave(reason: String = "") -> void:
	_join_url = ""
	for code in tables.keys():
		_close_table(tables[code])
	tables.clear()
	peer_table.clear()
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	lobby.clear()
	in_game = false
	leader_id = 0
	table_code = ""
	session_totals = []
	VoiceChat.reset()
	table_open = false
	start_deadline = 0
	GameState.is_multiplayer = false
	if reason != "":
		last_error = reason


func local_ips() -> Array[String]:
	var out : Array[String] = []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			out.append(ip)
	return out


func _clean_name(n: String) -> String:
	n = n.strip_edges().substr(0, 16)
	return n if n != "" else "Player"


# ── CONNECTION EVENTS ───────────────────────────────────
func _on_connected_to_server() -> void:
	_register.rpc_id(1, my_name, _join_code)


func _on_connection_failed() -> void:
	# Internet servers on free hosting may be asleep — keep trying for a bit
	if _join_url.begins_with("wss://") and _join_attempts < MAX_CONNECT_ATTEMPTS:
		if _peer:
			_peer.close()
		_peer = null
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		connect_progress.emit("Waking the server up — this can take up to a minute... (try %d of %d)" % [
			_join_attempts + 1, MAX_CONNECT_ATTEMPTS])
		await get_tree().create_timer(2.0).timeout
		if _join_url != "" and _peer == null:
			var err := _try_connect()
			if err != "":
				connection_failed.emit(err)
		return
	leave()
	connection_failed.emit("Could not reach the server. Check the address and that the server is running.")


func _on_server_disconnected() -> void:
	var was_in_game := in_game
	leave("The table closed (the host or server stopped).")
	if was_in_game:
		get_tree().change_scene_to_file(MENU_SCENE)
	else:
		connection_failed.emit("The table closed.")


func _on_peer_connected(_id: int) -> void:
	pass  # Wait for the peer to register with a name


func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not peer_table.has(id):
		return
	var t : Table = tables.get(peer_table[id])
	peer_table.erase(id)
	_last_chat.erase(id)
	if t != null:
		t.voice.erase(id)
	if t == null or not t.lobby.has(id):
		return
	var seat : int = t.lobby[id]["seat"]
	var who : String = t.lobby[id]["name"]
	t.lobby.erase(id)
	if is_dedicated_server:
		print("[Server] %s left table %s (%d left there, %d tables)" % [who, t.code, t.lobby.size(), tables.size()])
		if t.lobby.is_empty():
			_close_table(t)
			tables.erase(t.code)
			return
	if t.in_game:
		t.gs.convert_seat_to_cpu(seat)
		_pick_leader(t)
		_send_lobby(t)
	else:
		_repack_seats(t)
		_send_lobby(t)


# ── TABLES (host side) ──────────────────────────────────
func _new_code() -> String:
	for _attempt in 200:
		var c := ""
		for i in CODE_LENGTH:
			c += CODE_CHARS[randi() % CODE_CHARS.length()]
		if not tables.has(c):
			return c
	return ""


func _create_table(open: bool = false) -> Table:
	var t := Table.new()
	t.code = _new_code()
	t.config = GameConfig.to_dict()
	t.open = open
	if open:
		t.config = OPEN_CONFIG.duplicate()
		t.seat_count = OPEN_SEATS
	t.holder = Node.new()
	t.holder.name = "Table_" + t.code
	var deck : Node = load("res://scripts/core/DeckManager.gd").new()
	deck.name = "Deck"
	var gs : Node = load("res://scripts/core/GameState.gd").new()
	gs.name = "Game"
	gs.set("deck_manager", deck)
	t.holder.add_child(deck)
	t.holder.add_child(gs)
	add_child(t.holder)
	t.gs = gs
	tables[t.code] = t
	_hook_table(t)
	print("[Server] %s %s created (%d tables)" % ["Open table" if open else "Table", t.code, tables.size()])
	return t


func _close_table(t: Table) -> void:
	for c in t.conns:
		var sig : Signal = c[0]
		if sig.is_connected(c[1]):
			sig.disconnect(c[1])
	t.conns.clear()
	if t.holder and is_instance_valid(t.holder):
		t.holder.queue_free()
		print("[Server] Table %s closed" % t.code)
	t.holder = null


# Every change in a table's game → send that table fresh snapshots
func _hook_table(t: Table) -> void:
	var gs := t.gs
	var q := _queue_broadcast.bind(t)
	var pairs := [
		[gs.game_started, q],
		[gs.turn_changed, q.unbind(1)],
		[gs.phase_changed, q.unbind(1)],
		[gs.card_discarded, q.unbind(2)],
		[gs.tunnela_declared, q.unbind(2)],
		[gs.player_opened, q.unbind(2)],
		[gs.tiplu_revealed_to_player, q.unbind(2)],
		[gs.cut_initiated, q.unbind(1)],
		[gs.game_won, q.unbind(2)],
		[gs.game_won, _on_table_game_won.bind(t)],
		[gs.seat_became_cpu, _on_seat_became_cpu.bind(t)],
		[gs.card_drawn, _on_card_drawn.bind(t)],
		[gs.status_message, _on_status_message.bind(t)],
	]
	for pr in pairs:
		(pr[0] as Signal).connect(pr[1])
		t.conns.append(pr)


# A game finished at a table: add it to the table's running totals
func _on_table_game_won(_winner: int, scores: Array, t: Table) -> void:
	for r in scores:
		var key : String = str(r["player_name"]).trim_suffix(" (CPU)")
		var e : Dictionary = t.session.get(key, {"games": 0, "net": 0, "money": 0})
		e["games"] += 1
		e["net"] += int(r["net"])
		e["money"] += int(r["money"])
		t.session[key] = e
	var list : Array = []
	for pname in t.session:
		var e2 : Dictionary = t.session[pname]
		list.append({"name": pname, "games": e2["games"], "net": e2["net"], "money": e2["money"]})
	list.sort_custom(func(a, b): return a["net"] > b["net"])
	for id in t.lobby:
		if id == 1:
			_apply_session(list)
		else:
			_session_update.rpc_id(id, list)
	# Between games anyone with the code (or Quick Play) can sit down
	t.in_game = false
	t.waiting_on = ""
	if t.open:
		t.start_at = Time.get_ticks_msec() + int(OPEN_NEXT_WAIT * 1000)
	_send_lobby(t)


@rpc("authority", "reliable")
func _session_update(list: Array) -> void:
	_apply_session(list)


func _apply_session(list: Array) -> void:
	session_totals = list
	session_changed.emit()


func _table_of(peer: int) -> Table:
	return tables.get(peer_table.get(peer, ""), null)


@rpc("any_peer", "reliable")
func _register(player_name: String, code: String) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	var t : Table = null
	code = QUICK_CODE if code == QUICK_CODE else clean_code(code)
	if not is_dedicated_server:
		t = tables.get(HOME_CODE)          # A player host has one table — no code needed
	elif code == QUICK_CODE:
		t = _find_open_table()
		if t == null:
			if tables.size() >= MAX_TABLES:
				_reject(id, "The server is full right now — try again in a bit.")
				return
			t = _create_table(true)
	elif code == "":
		if tables.size() >= MAX_TABLES:
			_reject(id, "The server is full right now — try again in a bit.")
			return
		t = _create_table()
	else:
		t = tables.get(code)
		if t == null:
			_reject(id, "There's no table with the code %s. Check the code with your friend." % code)
			return
	if t == null:
		_reject(id, "That table isn't available.")
		return
	if t.in_game:
		_reject(id, "Table %s is in the middle of a game — try again when it finishes." % t.code)
		return
	var seat := _free_seat(t)
	if seat < 0:
		_reject(id, "Table %s is full." % t.code)
		return
	t.lobby[id] = { "name": _unique_name(t, _clean_name(player_name)), "seat": seat }
	peer_table[id] = t.code
	if is_dedicated_server:
		print("[Server] %s joined table %s (seat %d)" % [t.lobby[id]["name"], t.code, seat + 1])
	_pick_leader(t)
	if t.open:
		_schedule_open_start(t)
	_send_lobby(t)


# Two players can't share a name at one table (the score sheet would be confusing)
func _unique_name(t: Table, n: String) -> String:
	var taken := {}
	for pid in t.lobby:
		taken[t.lobby[pid]["name"]] = true
	if not taken.has(n):
		return n
	for i in range(2, 10):
		var c := "%s %d" % [n.substr(0, 13), i]
		if not taken.has(c):
			return c
	return n


# ── OPEN TABLES (dedicated server) ──────────────────────
# The open table with the most people that still has a free seat
func _find_open_table() -> Table:
	var best : Table = null
	for code in tables:
		var t : Table = tables[code]
		if not t.open or t.in_game or _free_seat(t) < 0:
			continue
		if best == null or t.lobby.size() > best.lobby.size():
			best = t
	return best


func _schedule_open_start(t: Table) -> void:
	if t.in_game:
		return
	var now := Time.get_ticks_msec()
	if t.start_at == 0:
		t.start_at = now + int(OPEN_FIRST_WAIT * 1000)
	if _free_seat(t) < 0:
		t.start_at = mini(t.start_at, now + int(OPEN_FULL_WAIT * 1000))


func _open_tables_tick() -> void:
	var now := Time.get_ticks_msec()
	for code in tables.keys():
		var t : Table = tables.get(code)
		if t == null or not t.open or t.lobby.is_empty():
			continue
		if not t.in_game:
			if t.start_at > 0 and now >= t.start_at:
				t.start_at = 0
				_start_table(t)
		else:
			_check_away(t, now)


# Who is the game waiting for right now? (people only — CPUs never stall)
func _awaited_seats(t: Table) -> Array:
	var gs := t.gs
	var out : Array = []
	match gs.phase:
		GameState.Phase.TUNNELA_WINDOW:
			for s in gs.human_seats:
				if s < gs.players.size() and not gs.players[s].tunnelas_declared:
					out.append(s)
		GameState.Phase.DRAW, GameState.Phase.PLAY:
			if gs.human_seats.has(gs.current_player):
				out.append(gs.current_player)
		GameState.Phase.CUT_WINDOW:
			if gs.human_seats.has(gs.cutter_index):
				out.append(gs.cutter_index)
	return out


# Strangers can't hold a table hostage: if nobody acts for AWAY_LIMIT
# seconds, the players being waited on are replaced by CPUs.
func _check_away(t: Table, now: int) -> void:
	var seats := _awaited_seats(t)
	var key := "%d:%d:%s" % [t.gs.phase, t.gs.current_player, str(seats)]
	if key != t.waiting_on:
		t.waiting_on = key
		t.waiting_since = now
		return
	if seats.is_empty() or now - t.waiting_since < int(AWAY_LIMIT * 1000):
		return
	t.waiting_on = ""
	for seat in seats:
		var id := _peer_for_seat(t, seat)
		if id > 1:
			print("[Server] %s was away too long at table %s" % [t.lobby[id]["name"], t.code])
			_away.rpc_id(id, "You were away too long, so a CPU took your seat. Tap Quick Play to join another table.")
			_kick_later(id)


# ── QUICK CHAT (open tables) ────────────────────────────
func send_chat(index: int) -> void:
	if is_client() and table_open:
		_req_chat.rpc_id(1, index)


@rpc("any_peer", "reliable")
func _req_chat(index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	var t := _table_of(id)
	if not is_host() or t == null or not t.open or not t.lobby.has(id):
		return
	if index < 0 or index >= QUICK_CHAT.size():
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_chat.get(id, -CHAT_GAP_MS)) < CHAT_GAP_MS:
		return   # Too fast — ignore (stops spamming)
	_last_chat[id] = now
	var seat : int = t.lobby[id]["seat"]
	for pid in t.lobby:
		if pid != 1:
			_chat.rpc_id(pid, seat, index)


@rpc("authority", "reliable")
func _chat(seat: int, index: int) -> void:
	if index < 0 or index >= QUICK_CHAT.size():
		return
	var mine := lobby.has(my_peer_id()) and int(lobby[my_peer_id()]["seat"]) == seat
	if chat_muted and not mine:
		return
	chat_received.emit(seat, QUICK_CHAT[index])


@rpc("authority", "reliable")
func _away(reason: String) -> void:
	leave(reason)
	get_tree().change_scene_to_file(MENU_SCENE)


func _reject(id: int, reason: String) -> void:
	_rejected.rpc_id(id, reason)
	_kick_later(id)


func _pick_leader(t: Table) -> void:
	if not is_dedicated_server:
		t.leader_id = 1
		return
	if t.lobby.has(t.leader_id):
		return
	var ids := t.lobby.keys()
	ids.sort()
	t.leader_id = ids[0] if not ids.is_empty() else 0


func _free_seat(t: Table) -> int:
	var taken := {}
	for id in t.lobby:
		taken[t.lobby[id]["seat"]] = true
	for s in t.seat_count:
		if not taken.has(s):
			return s
	return -1


func _repack_seats(t: Table) -> void:
	var s := 0
	var ids := t.lobby.keys()
	ids.sort()
	if ids.has(1):       # A player host always keeps seat 1
		ids.erase(1)
		ids.push_front(1)
	for id in ids:
		t.lobby[id]["seat"] = s
		s += 1


func _kick_later(id: int) -> void:
	await get_tree().create_timer(0.5).timeout
	if _peer:
		_peer.disconnect_peer(id)


@rpc("authority", "reliable")
func _rejected(reason: String) -> void:
	leave()
	connection_failed.emit(reason)


# ── LOBBY SETTINGS (leader / player host) ───────────────
func set_seat_count(n: int) -> void:
	if is_client():
		if can_manage():
			_req_seat_count.rpc_id(1, n)
		return
	var t := _table_of(1)
	if t:
		_set_seat_count(t, n)


func _set_seat_count(t: Table, n: int) -> void:
	if t.in_game or t.open:
		return
	t.seat_count = clampi(n, max(GameConfig.MIN_PLAYERS, t.lobby.size()), GameConfig.MAX_PLAYERS)
	_repack_seats(t)
	_send_lobby(t)


func update_settings() -> void:
	if is_client():
		if can_manage():
			_req_settings.rpc_id(1, GameConfig.to_dict())
		return
	var t := _table_of(1)
	if t:
		t.config = GameConfig.to_dict()
		_send_lobby(t)


@rpc("any_peer", "reliable")
func _req_seat_count(n: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	var t := _table_of(id)
	if is_host() and t and id == t.leader_id:
		_set_seat_count(t, n)


@rpc("any_peer", "reliable")
func _req_settings(cfg: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	var t := _table_of(id)
	if is_host() and t and id == t.leader_id and not t.open:
		for k in ["game_mode", "rate_per_point", "cpu_difficulty"]:
			if cfg.has(k):
				t.config[k] = cfg[k]
		_send_lobby(t)


@rpc("any_peer", "reliable")
func _req_start() -> void:
	var id := multiplayer.get_remote_sender_id()
	var t := _table_of(id)
	if is_host() and t and id == t.leader_id:
		_start_table(t)


func _send_lobby(t: Table) -> void:
	var list : Array = []
	for id in t.lobby:
		list.append([id, t.lobby[id]["name"], t.lobby[id]["seat"]])
	var extra := { "open": t.open, "starts_in": 0.0 }
	if t.open and t.start_at > 0 and not t.in_game:
		extra["starts_in"] = maxf(0.0, (t.start_at - Time.get_ticks_msec()) / 1000.0)
	for id in t.lobby:
		if id == 1:
			# The player host's own screen
			_apply_lobby(list, t.seat_count, t.config, t.leader_id, false, t.code, extra)
		else:
			_lobby_update.rpc_id(id, list, t.seat_count, t.config, t.leader_id, is_dedicated_server, t.code, extra)
	VoiceChat.send_members(t)


@rpc("authority", "reliable")
func _lobby_update(list: Array, seats: int, cfg: Dictionary, leader: int, is_ded: bool, code: String, extra: Dictionary) -> void:
	_apply_lobby(list, seats, cfg, leader, is_ded, code, extra)


func _apply_lobby(list: Array, seats: int, cfg: Dictionary, leader: int, is_ded: bool, code: String, extra: Dictionary = {}) -> void:
	table_open = bool(extra.get("open", false))
	var wait : float = float(extra.get("starts_in", 0.0))
	start_deadline = Time.get_ticks_msec() + int(wait * 1000) if wait > 0.0 else 0
	var was_empty := lobby.is_empty()
	lobby = {}
	for e in list:
		lobby[int(e[0])] = { "name": e[1], "seat": int(e[2]) }
	seat_count = seats
	leader_id = leader
	dedicated = is_ded
	table_code = code
	GameConfig.from_dict(cfg)
	if was_empty:
		joined_lobby.emit()
	lobby_changed.emit()


func seat_label(seat: int) -> String:
	for id in lobby:
		if lobby[id]["seat"] == seat:
			var tag := ""
			if id == leader_id:
				tag = " (leader)" if dedicated else " (host)"
			return lobby[id]["name"] + tag
	return "CPU %d" % seat


# An invite friends can use: the page link (when known) plus the code
func invite_text() -> String:
	var link := ""
	if OS.has_feature("web"):
		var v : Variant = JavaScriptBridge.eval(
			"(function(){try{return (window.top===window)?location.origin+location.pathname:'';}catch(e){return '';}})()", true)
		if v != null and str(v) != "":
			link = "%s?server=%s&room=%s" % [str(v), server_address, table_code]
	if link != "":
		return "Join my Marriage table: %s  (code %s)" % [link, table_code]
	return "Join my Marriage table — open the game, tap Play Online and enter code %s" % table_code


# ── START GAME ──────────────────────────────────────────
func start_online_game() -> void:
	if is_client():
		if can_manage():
			_req_start.rpc_id(1)
		return
	var t := _table_of(1)
	if t:
		_start_table(t)


func _start_table(t: Table) -> void:
	if t.lobby.is_empty() or t.in_game:
		return
	t.start_at = 0
	t.waiting_on = ""
	var names  : Array = []
	var humans : Array = []
	var seat_map : Dictionary = {}
	for s in t.seat_count:
		names.append("CPU %d" % s)
	for id in t.lobby:
		var seat : int = t.lobby[id]["seat"]
		names[seat] = t.lobby[id]["name"]
		humans.append(seat)
		seat_map[id] = seat
	t.in_game = true
	for id in t.lobby:
		if id != 1:
			_begin.rpc_id(id, t.seat_count, names, humans, t.config, seat_map)
	if is_dedicated_server:
		print("[Server] Table %s: starting a %d-seat game (%s)" % [t.code, t.seat_count, ", ".join(names)])
		_run_server_game(t, names, humans)
	elif t.lobby.has(1):
		_begin(t.seat_count, names, humans, t.config, seat_map)   # Player host plays too


# Dedicated server: run the table's game with its own CPUs
func _run_server_game(t: Table, names: Array, humans: Array) -> void:
	_clear_cpus(t)
	var gs := t.gs
	gs.set("seat_names", names)
	gs.set("human_seats", humans.duplicate())
	gs.set("local_player", 0)
	gs.set("rules", t.config.duplicate())
	for seat in t.seat_count:
		if not humans.has(seat):
			_spawn_cpu(t, seat)
	gs.start_game(t.seat_count, true)


func _spawn_cpu(t: Table, seat: int) -> Node:
	var cpu : Node = load("res://scripts/core/CPUPlayer.gd").new()
	cpu.set("player_index", seat)
	cpu.set("game_state_node", t.gs)
	cpu.set("difficulty", int(t.config.get("cpu_difficulty", GameConfig.cpu_difficulty)))
	cpu.set("difficulty_given", true)
	t.holder.add_child(cpu)
	t.cpus.append(cpu)
	return cpu


func _clear_cpus(t: Table) -> void:
	for c in t.cpus:
		if is_instance_valid(c):
			c.queue_free()
	t.cpus.clear()


func _on_seat_became_cpu(seat: int, t: Table) -> void:
	_queue_broadcast(t)
	if is_dedicated_server and t.holder:
		var cpu := _spawn_cpu(t, seat)
		cpu.call("take_over")


@rpc("authority", "reliable")
func _begin(num: int, names: Array, humans: Array, cfg: Dictionary, seat_map: Dictionary) -> void:
	GameConfig.from_dict(cfg)
	GameState.num_players    = num
	GameState.is_multiplayer = true
	GameState.seat_names     = names
	GameState.human_seats    = humans.duplicate()
	GameState.local_player   = int(seat_map.get(my_peer_id(), 0))
	if is_client():
		# Forget the previous game so the new screen doesn't re-show its
		# results (or save them to history twice) before the host's first update
		GameState.players.clear()
		GameState.last_scores = []
		GameState.winner_index = -1
		GameState.phase = GameState.Phase.WAITING
	in_game = true
	get_tree().change_scene_to_file(GAME_SCENE)


# Client's game screen is loaded → ask for the current state
func client_scene_ready() -> void:
	if is_client():
		_client_ready.rpc_id(1)


@rpc("any_peer", "reliable")
func _client_ready() -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	var t := _table_of(id)
	if t and t.lobby.has(id) and not t.gs.players.is_empty():
		_snapshot.rpc_id(id, t.gs.build_snapshot(t.lobby[id]["seat"]))


# ── ACTIONS (client → host) ─────────────────────────────
func send_action(method: String, args: Array) -> void:
	if is_client():
		_action.rpc_id(1, method, args)


@rpc("any_peer", "reliable")
func _action(method: String, args: Array) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	var t := _table_of(id)
	if t == null or not t.in_game or not t.lobby.has(id):
		return
	if not ALLOWED_ACTIONS.has(method) or args.is_empty():
		return
	var seat : int = t.lobby[id]["seat"]
	args[0] = seat   # A player can only ever act for their own seat
	t.gs.acting_seat = seat
	t.gs.callv(method, args)
	t.gs.acting_seat = -1
	_queue_broadcast(t)


# ── SNAPSHOTS & EVENTS (host → clients) ─────────────────
func _queue_broadcast(t: Table) -> void:
	if not is_host() or not t.in_game or t.queued:
		return
	t.queued = true
	_broadcast.call_deferred(t)


func _broadcast(t: Table) -> void:
	t.queued = false
	if not is_host() or t.gs == null or not is_instance_valid(t.gs) or t.gs.players.is_empty():
		return
	for id in t.lobby:
		if id == 1:
			continue
		_snapshot.rpc_id(id, t.gs.build_snapshot(t.lobby[id]["seat"]))


@rpc("authority", "reliable")
func _snapshot(snap: Dictionary) -> void:
	GameState.apply_snapshot(snap)


func _peer_for_seat(t: Table, seat: int) -> int:
	for id in t.lobby:
		if t.lobby[id]["seat"] == seat:
			return id
	return 0


func _on_status_message(msg: String, is_error: bool, t: Table) -> void:
	if not is_host() or not t.in_game:
		return
	if is_error:
		# Errors only go to the player who caused them
		var id := _peer_for_seat(t, t.gs.acting_seat)
		if id > 1:
			_status.rpc_id(id, msg, true)
		return
	for id in t.lobby:
		if id != 1:
			_status.rpc_id(id, msg, false)


func _on_card_drawn(seat: int, card: CardData, t: Table) -> void:
	_queue_broadcast(t)
	if not is_host() or not t.in_game:
		return
	var id := _peer_for_seat(t, seat)
	if id > 1:
		var seen : bool = t.gs.players[seat].has_seen_tiplu
		_drawn.rpc_id(id, card.to_dict(not seen))


@rpc("authority", "reliable")
func _status(msg: String, is_error: bool) -> void:
	GameState.status_message.emit(msg, is_error)


@rpc("authority", "reliable")
func _drawn(card: Dictionary) -> void:
	GameState.card_drawn.emit(GameState.local_player, CardData.from_dict(card))
