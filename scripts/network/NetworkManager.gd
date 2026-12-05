extends Node

# ═══════════════════════════════════════════════════════
#  NetworkManager.gd  (Autoload)
#  Online play over WebSockets — works in the browser
#  (phones included), the Android app and desktop.
#
#  Two ways to run a table:
#  • Dedicated server: a headless copy of the game runs on a
#    computer (tools/host_online.sh starts it and makes a
#    shareable link). Nobody "hosts" — the first player to
#    join is the table LEADER who picks settings and starts.
#  • Player host (desktop / Android app only — browsers can't
#    host): one friend presses Host, others join by IP.
#
#  The server/host runs the real game (GameState). Players only
#  send actions; the host checks every rule and sends each player
#  a snapshot of only what they are allowed to see.
# ═══════════════════════════════════════════════════════

signal lobby_changed
signal connection_failed(reason: String)
signal joined_lobby
signal server_begin     # Dedicated server: start a new game now
signal server_reset     # Dedicated server: everyone left mid-game
signal connect_progress(message: String)   # "Waking the server up…" while retrying

const DEFAULT_PORT : int = 7777
const GAME_SCENE   : String = "res://scenes/screens/GameScene.tscn"
const MENU_SCENE   : String = "res://scenes/screens/MainMenu.tscn"
const BUFFER_SIZE  : int = 1 << 20   # 1 MB — snapshots are small, but be generous

# Actions a client is allowed to ask the host to perform
const ALLOWED_ACTIONS : Array[String] = [
	"declare_tunnela", "player_ready", "draw_from_deck", "pick_up_discard",
	"show_opening_sets", "show_dublee_opening", "player_cuts_top",
	"player_cuts_bottom", "discard_card", "declare_finish_sequence",
	"declare_finish_dublee",
]

var my_name    : String = "Player"
var seat_count : int    = 4
var in_game    : bool   = false
var dedicated  : bool   = false   # This process is a headless server with no player
var leader_id  : int    = 0       # Dedicated tables: the player who controls settings / start
var last_error : String = ""      # Shown on the main menu after a disconnect
var server_port: int    = DEFAULT_PORT

# peer_id -> { "name": String, "seat": int }
var lobby : Dictionary = {}

var _peer : WebSocketMultiplayerPeer = null
var _broadcast_queued : bool = false

# Free hosting (e.g. Render) puts the server to sleep when nobody plays;
# the first connection wakes it, which can take about a minute. Retry
# instead of failing straight away.
const MAX_CONNECT_ATTEMPTS : int = 8
const HANDSHAKE_TIMEOUT    : float = 15.0
var _join_url      : String = ""
var _join_attempts : int    = 0


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	# Host: any change to the game → send fresh snapshots
	GameState.game_started.connect(_queue_broadcast)
	GameState.turn_changed.connect(_queue_broadcast.unbind(1))
	GameState.phase_changed.connect(_queue_broadcast.unbind(1))
	GameState.card_discarded.connect(_queue_broadcast.unbind(2))
	GameState.tunnela_declared.connect(_queue_broadcast.unbind(2))
	GameState.player_opened.connect(_queue_broadcast.unbind(2))
	GameState.tiplu_revealed_to_player.connect(_queue_broadcast.unbind(2))
	GameState.cut_initiated.connect(_queue_broadcast.unbind(1))
	GameState.game_won.connect(_queue_broadcast.unbind(2))
	GameState.seat_became_cpu.connect(_queue_broadcast.unbind(1))
	GameState.card_drawn.connect(_on_card_drawn)
	GameState.status_message.connect(_on_status_message)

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
	if is_host() and not dedicated:
		return true
	# Only once we're really in the lobby (while connecting, both ids are 0)
	return is_client() and leader_id != 0 and lobby.has(my_peer_id()) and leader_id == my_peer_id()

func can_host_here() -> bool:
	return not OS.has_feature("web")   # Browsers can't open a server


# ── HOST / JOIN / LEAVE ─────────────────────────────────
func _new_peer() -> WebSocketMultiplayerPeer:
	var p := WebSocketMultiplayerPeer.new()
	p.inbound_buffer_size = BUFFER_SIZE
	p.outbound_buffer_size = BUFFER_SIZE
	p.max_queued_packets = 4096
	return p


# A player hosts from their own app (desktop / Android)
func host_game(player_name: String, port: int = DEFAULT_PORT) -> String:
	leave()
	if not can_host_here():
		return "Browsers can't host — join a server link instead."
	my_name = _clean_name(player_name)
	_peer = _new_peer()
	var err := _peer.create_server(port)
	if err != OK:
		_peer = null
		return "Could not host on port %d (is another game already running?)" % port
	multiplayer.multiplayer_peer = _peer
	dedicated = false
	lobby = { 1: { "name": my_name, "seat": 0 } }
	in_game = false
	lobby_changed.emit()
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
	dedicated = true
	lobby = {}
	in_game = false
	# Swap the menu for the server brain
	var server := load("res://scripts/network/ServerMain.gd").new() as Node
	server.name = "ServerMain"
	get_tree().root.add_child(server)
	var old := get_tree().current_scene
	get_tree().current_scene = server
	if old:
		old.queue_free()
	print("[Server] Marriage server listening on port %d (WebSocket)" % server_port)


# address: "192.168.1.20", "192.168.1.20:7777", "my-table.trycloudflare.com",
#          or a full ws:// / wss:// URL
func join_game(address: String, player_name: String, port: int = DEFAULT_PORT) -> String:
	leave()
	my_name = _clean_name(player_name)
	var url := server_url(address, port)
	if url == "":
		return "Type the server address first."
	_join_url = url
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
	# A domain name (e.g. a tunnel link) → secure WebSocket
	return "wss://" + a.trim_suffix("/")


func leave(reason: String = "") -> void:
	_join_url = ""
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	lobby.clear()
	in_game = false
	leader_id = 0
	_broadcast_queued = false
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
	_register.rpc_id(1, my_name)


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
	connection_failed.emit("Could not reach the table. Check the address and that the server is running.")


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
	if not is_host() or not lobby.has(id):
		return
	var seat : int = lobby[id]["seat"]
	lobby.erase(id)
	if dedicated:
		print("[Server] %d left (%d players remain)" % [id, lobby.size()])
	if in_game:
		if dedicated and lobby.is_empty():
			# Everybody left — reset so a new table can start
			in_game = false
			server_reset.emit()
		else:
			GameState.convert_seat_to_cpu(seat)
			_pick_leader()
			_send_lobby()
	else:
		_repack_seats()
		_send_lobby()


# ── LOBBY ───────────────────────────────────────────────
@rpc("any_peer", "reliable")
func _register(player_name: String) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if in_game:
		_rejected.rpc_id(id, "That table is in the middle of a game — try again when it finishes.")
		_kick_later(id)
		return
	var seat := _free_seat()
	if seat < 0:
		_rejected.rpc_id(id, "The table is full.")
		_kick_later(id)
		return
	lobby[id] = { "name": _clean_name(player_name), "seat": seat }
	if dedicated:
		print("[Server] %s joined (seat %d)" % [lobby[id]["name"], seat + 1])
	_pick_leader()
	_send_lobby()


func _pick_leader() -> void:
	if not dedicated:
		leader_id = 1
		return
	if lobby.has(leader_id):
		return
	var ids := lobby.keys()
	ids.sort()
	leader_id = ids[0] if not ids.is_empty() else 0


func _free_seat() -> int:
	var taken := {}
	for id in lobby:
		taken[lobby[id]["seat"]] = true
	for s in seat_count:
		if not taken.has(s):
			return s
	return -1


func _repack_seats() -> void:
	var s := 0
	var ids := lobby.keys()
	ids.sort()
	for id in ids:
		lobby[id]["seat"] = s
		s += 1


func _kick_later(id: int) -> void:
	await get_tree().create_timer(0.5).timeout
	if _peer:
		_peer.disconnect_peer(id)


@rpc("authority", "reliable")
func _rejected(reason: String) -> void:
	leave()
	connection_failed.emit(reason)


func set_seat_count(n: int) -> void:
	if is_client():
		if can_manage():
			_req_seat_count.rpc_id(1, n)
		return
	if not is_host():
		return
	seat_count = clampi(n, max(GameConfig.MIN_PLAYERS, lobby.size()), GameConfig.MAX_PLAYERS)
	_repack_seats()
	_send_lobby()


func update_settings() -> void:
	if is_client():
		if can_manage():
			_req_settings.rpc_id(1, GameConfig.to_dict())
		return
	if is_host():
		_send_lobby()


@rpc("any_peer", "reliable")
func _req_seat_count(n: int) -> void:
	if is_host() and multiplayer.get_remote_sender_id() == leader_id and not in_game:
		set_seat_count(n)


@rpc("any_peer", "reliable")
func _req_settings(cfg: Dictionary) -> void:
	if is_host() and multiplayer.get_remote_sender_id() == leader_id:
		GameConfig.from_dict(cfg)
		_send_lobby()


@rpc("any_peer", "reliable")
func _req_start() -> void:
	if is_host() and multiplayer.get_remote_sender_id() == leader_id:
		start_online_game()


func _send_lobby() -> void:
	var list : Array = []
	for id in lobby:
		list.append([id, lobby[id]["name"], lobby[id]["seat"]])
	_lobby_update.rpc(list, seat_count, GameConfig.to_dict(), leader_id, dedicated)
	lobby_changed.emit()


@rpc("authority", "reliable")
func _lobby_update(list: Array, seats: int, cfg: Dictionary, leader: int, is_dedicated: bool) -> void:
	var was_empty := lobby.is_empty()
	lobby.clear()
	for e in list:
		lobby[int(e[0])] = { "name": e[1], "seat": int(e[2]) }
	seat_count = seats
	leader_id = leader
	dedicated = is_dedicated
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


# ── START GAME ──────────────────────────────────────────
func start_online_game() -> void:
	if is_client():
		if can_manage():
			_req_start.rpc_id(1)
		return
	if not is_host() or lobby.is_empty():
		return
	var names  : Array = []
	var humans : Array = []
	var seat_map : Dictionary = {}
	for s in seat_count:
		names.append("CPU %d" % s)
	for id in lobby:
		var seat : int = lobby[id]["seat"]
		names[seat] = lobby[id]["name"]
		humans.append(seat)
		seat_map[id] = seat
	_begin.rpc(seat_count, names, humans, GameConfig.to_dict(), seat_map)
	_begin(seat_count, names, humans, GameConfig.to_dict(), seat_map)


@rpc("authority", "reliable")
func _begin(num: int, names: Array, humans: Array, cfg: Dictionary, seat_map: Dictionary) -> void:
	GameConfig.from_dict(cfg)
	GameState.num_players    = num
	GameState.is_multiplayer = true
	GameState.seat_names     = names
	GameState.human_seats    = humans.duplicate()
	GameState.local_player   = int(seat_map.get(my_peer_id(), 0))
	in_game = true
	if dedicated and is_host():
		print("[Server] Starting a %d-seat game: %s" % [num, ", ".join(names)])
		server_begin.emit()   # ServerMain runs the game; no screen to show
	else:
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
	if lobby.has(id) and not GameState.players.is_empty():
		_snapshot.rpc_id(id, GameState.build_snapshot(lobby[id]["seat"]))


# ── ACTIONS (client → host) ─────────────────────────────
func send_action(method: String, args: Array) -> void:
	if is_client():
		_action.rpc_id(1, method, args)


@rpc("any_peer", "reliable")
func _action(method: String, args: Array) -> void:
	if not is_host() or not in_game:
		return
	var id := multiplayer.get_remote_sender_id()
	if not lobby.has(id) or not ALLOWED_ACTIONS.has(method) or args.is_empty():
		return
	var seat : int = lobby[id]["seat"]
	args[0] = seat   # A player can only ever act for their own seat
	GameState.acting_seat = seat
	GameState.callv(method, args)
	GameState.acting_seat = -1
	_queue_broadcast()


# ── SNAPSHOTS & EVENTS (host → clients) ─────────────────
func _queue_broadcast() -> void:
	if not is_host() or not in_game or _broadcast_queued:
		return
	_broadcast_queued = true
	_broadcast.call_deferred()


func _broadcast() -> void:
	_broadcast_queued = false
	if not is_host() or GameState.players.is_empty():
		return
	for id in lobby:
		if id == 1:
			continue
		_snapshot.rpc_id(id, GameState.build_snapshot(lobby[id]["seat"]))


@rpc("authority", "reliable")
func _snapshot(snap: Dictionary) -> void:
	GameState.apply_snapshot(snap)


func _peer_for_seat(seat: int) -> int:
	for id in lobby:
		if lobby[id]["seat"] == seat:
			return id
	return 0


func _on_status_message(msg: String, is_error: bool) -> void:
	if not is_host() or not in_game:
		return
	if is_error:
		# Errors only go to the player who caused them
		var id := _peer_for_seat(GameState.acting_seat)
		if id > 1:
			_status.rpc_id(id, msg, true)
		return
	for id in lobby:
		if id != 1:
			_status.rpc_id(id, msg, false)


func _on_card_drawn(seat: int, card: CardData) -> void:
	_queue_broadcast()
	if not is_host() or not in_game:
		return
	var id := _peer_for_seat(seat)
	if id > 1:
		var seen : bool = GameState.players[seat].has_seen_tiplu
		_drawn.rpc_id(id, card.to_dict(not seen))


@rpc("authority", "reliable")
func _status(msg: String, is_error: bool) -> void:
	GameState.status_message.emit(msg, is_error)


@rpc("authority", "reliable")
func _drawn(card: Dictionary) -> void:
	GameState.card_drawn.emit(GameState.local_player, CardData.from_dict(card))
