extends Node

# ═══════════════════════════════════════════════════════
#  ServerMain.gd — the brain of a dedicated (headless) server.
#  Started by NetworkManager when the game is launched with
#  `-- --server`. It has no screen: it runs GameState, plays
#  the CPU seats, and NetworkManager streams the table to
#  every player.
# ═══════════════════════════════════════════════════════

var _cpus : Array = []


func _ready() -> void:
	NetworkManager.server_begin.connect(_on_begin)
	NetworkManager.server_reset.connect(_on_reset)
	GameState.seat_became_cpu.connect(_on_seat_became_cpu)
	GameState.game_won.connect(func(w, _s): print("[Server] Game over — %s wins" % GameState.players[w].player_name))


func _on_begin() -> void:
	_clear_cpus()
	for seat in GameState.num_players:
		if not GameState.is_seat_human(seat):
			_spawn_cpu(seat)
	GameState.start_game(GameState.num_players, true)


func _on_reset() -> void:
	print("[Server] Everyone left — table reset")
	_clear_cpus()
	GameState.players.clear()


func _on_seat_became_cpu(seat: int) -> void:
	var cpu := _spawn_cpu(seat)
	cpu.call("take_over")


func _spawn_cpu(seat: int) -> Node:
	var cpu : Node = load("res://scripts/core/CPUPlayer.gd").new()
	cpu.set("player_index", seat)
	add_child(cpu)
	_cpus.append(cpu)
	return cpu


func _clear_cpus() -> void:
	for c in _cpus:
		if is_instance_valid(c):
			c.queue_free()
	_cpus.clear()
