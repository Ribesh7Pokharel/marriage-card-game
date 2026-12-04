extends Node

# ═══════════════════════════════════════════════════════
#  NetworkManager.gd  (Autoload)
#  Online play: one friend HOSTS, the others JOIN by IP.
#
#  The host runs the real game (GameState). Clients never
#  decide anything themselves — they send actions to the
#  host, the host checks every rule, then sends each player
#  a snapshot of only what that player is allowed to see.
#  That means nobody can cheat by peeking at other hands.
#
#  Same Wi-Fi: join with the host's local IP (shown in the lobby).
#  Over the internet: use Tailscale/ZeroTier (easiest) or
#  forward UDP port 7777 on the host's router.
# ═══════════════════════════════════════════════════════

signal lobby_changed
signal connection_failed(reason: String)
signal joined_lobby

const DEFAULT_PORT : int = 7777
const GAME_SCENE   : String = "res://scenes/screens/GameScene.tscn"
const MENU_SCENE   : String = "res://scenes/screens/MainMenu.tscn"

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
var last_error : String = ""   # Shown on the main menu after a disconnect

# peer_id -> { "name": String, "seat": int }
var lobby : Dictionary = {}

var _peer : ENetMultiplayerPeer = null
var _broadcast_queued : bool = false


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


# ── STATE QUERIES ───────────────────────────────────────
func is_online() -> bool:
	return _peer != null

func is_host() -> bool:
	return is_online() and multiplayer.is_server()

func is_client() -> bool:
	return is_online() and not multiplayer.is_server()

func my_peer_id() -> int:
	return multiplayer.get_unique_id()


# ── HOST / JOIN / LEAVE ─────────────────────────────────
func host_game(player_name: String, port: int = DEFAULT_PORT) -> String:
	leave()
	my_name = _clean_name(player_name)
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, GameConfig.MAX_PLAYERS - 1)
	if err != OK:
		_peer = null
		return "Could not host on port %d (is another game already running?)" % port
	multiplayer.multiplayer_peer = _peer
	lobby = { 1: { "name": my_name, "seat": 0 } }
	in_game = false
	lobby_changed.emit()
	return ""


func join_game(ip: String, player_name: String, port: int = DEFAULT_PORT) -> String:
	leave()
	my_name = _clean_name(player_name)
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(ip.strip_edges(), port)
	if err != OK:
		_peer = null
		return "Could not connect to %s" % ip
	multiplayer.multiplayer_peer = _peer
	return ""


func leave(reason: String = "") -> void:
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	lobby.clear()
	in_game = false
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
	leave()
	connection_failed.emit("Could not reach the host. Check the IP address and that they are hosting.")


func _on_server_disconnected() -> void:
	var was_in_game := in_game
	leave("The host left the game.")
	if was_in_game:
		get_tree().change_scene_to_file(MENU_SCENE)
	else:
		connection_failed.emit("The host closed the lobby.")


func _on_peer_connected(_id: int) -> void:
	pass  # Wait for the peer to register with a name


func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not lobby.has(id):
		return
	var seat : int = lobby[id]["seat"]
	lobby.erase(id)
	if in_game:
		GameState.convert_seat_to_cpu(seat)
	else:
		_send_lobby()


# ── LOBBY ───────────────────────────────────────────────
@rpc("any_peer", "reliable")
func _register(player_name: String) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if in_game:
		_rejected.rpc_id(id, "That game has already started.")
		_kick_later(id)
		return
	var seat := _free_seat()
	if seat < 0:
		_rejected.rpc_id(id, "The table is full.")
		_kick_later(id)
		return
	lobby[id] = { "name": _clean_name(player_name), "seat": seat }
	_send_lobby()


func _free_seat() -> int:
	var taken := {}
	for id in lobby:
		taken[lobby[id]["seat"]] = true
	for s in seat_count:
		if not taken.has(s):
			return s
	return -1


func _kick_later(id: int) -> void:
	await get_tree().create_timer(0.5).timeout
	if _peer:
		_peer.disconnect_peer(id)


@rpc("authority", "reliable")
func _rejected(reason: String) -> void:
	leave()
	connection_failed.emit(reason)


func set_seat_count(n: int) -> void:
	if not is_host():
		return
	seat_count = clampi(n, max(GameConfig.MIN_PLAYERS, lobby.size()), GameConfig.MAX_PLAYERS)
	# Re-pack seats so everyone fits
	var s := 0
	var ids := lobby.keys()
	ids.sort()
	for id in ids:
		lobby[id]["seat"] = s
		s += 1
	_send_lobby()


func update_settings() -> void:
	if is_host():
		_send_lobby()


func _send_lobby() -> void:
	var list : Array = []
	for id in lobby:
		list.append([id, lobby[id]["name"], lobby[id]["seat"]])
	_lobby_update.rpc(list, seat_count, GameConfig.to_dict())
	lobby_changed.emit()


@rpc("authority", "reliable")
func _lobby_update(list: Array, seats: int, cfg: Dictionary) -> void:
	var was_empty := lobby.is_empty()
	lobby.clear()
	for e in list:
		lobby[int(e[0])] = { "name": e[1], "seat": int(e[2]) }
	seat_count = seats
	GameConfig.from_dict(cfg)
	if was_empty:
		joined_lobby.emit()
	lobby_changed.emit()


func seat_label(seat: int) -> String:
	for id in lobby:
		if lobby[id]["seat"] == seat:
			return lobby[id]["name"] + (" (host)" if id == 1 else "")
	return "CPU %d" % seat


# ── START GAME ──────────────────────────────────────────
func start_online_game() -> void:
	if not is_host():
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
