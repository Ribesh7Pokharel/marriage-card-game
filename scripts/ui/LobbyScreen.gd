extends Control

# ═══════════════════════════════════════════════════════
#  LobbyScreen.gd — host or join an online game.
#  Host: share the IP shown here, choose seats + settings,
#        press Start. Empty seats are played by CPUs.
#  Join: type the host's IP and press Join.
# ═══════════════════════════════════════════════════════

const MENU_SCENE := "res://scenes/screens/MainMenu.tscn"

var _name_edit   : LineEdit
var _ip_edit     : LineEdit
var _connect_box : VBoxContainer
var _lobby_box   : VBoxContainer
var _seats_list  : VBoxContainer
var _info_label  : Label
var _error_label : Label
var _host_tools  : VBoxContainer
var _seat_spin   : SpinBox
var _mode_opt    : OptionButton
var _rate_spin   : SpinBox
var _start_btn   : Button
var _settings_lbl: Label
var _code_edit   : LineEdit
var _join_btn    : Button
var _code_box    : HBoxContainer
var _code_label  : Label
var _back_btn    : Button
var _subtitle    : Label
var _quick_btn   : Button
var _open_note   : Label
var _online_lbl  : Label
var _title       : Label
var _voice_box   : PanelContainer
var _stats_req   : HTTPRequest
var _stats_busy  : bool = false
const STATS_EVERY : float = 15.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	UIKit.background(self)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 18)
	center.add_child(outer)
	_title = UIKit.title("Play Online", 56)
	outer.add_child(_title)
	var sub := UIKit.label("Quick Play with anyone online, or start a table for your friends", 15, UIKit.MINT)
	_subtitle = sub
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(sub)
	# "● 7 players online" — from the server's /stats page
	_online_lbl = UIKit.label("", 15, UIKit.GOLD)
	_online_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_online_lbl.hide()
	outer.add_child(_online_lbl)
	var card := PanelContainer.new()
	outer.add_child(card)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(520, 0)
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)
	_error_label = UIKit.label("", 15, Color(1, 0.45, 0.45))
	_error_label.visible = false
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_error_label)

	# ── CONNECT VIEW ──
	_connect_box = VBoxContainer.new()
	_connect_box.add_theme_constant_override("separation", 10)
	vb.add_child(_connect_box)

	_connect_box.add_child(UIKit.label("Your name", 14, UIKit.MINT))
	_name_edit = LineEdit.new()
	_name_edit.text = NetworkManager.my_name if NetworkManager.my_name != "Player" else ""
	_name_edit.placeholder_text = "e.g. Ribesh"
	_name_edit.max_length = 16
	_connect_box.add_child(_name_edit)

	# Quick Play: sit down with anyone who's online
	_quick_btn = UIKit.button("Quick Play  —  join an open table", 19)
	_quick_btn.custom_minimum_size.y = 52
	_quick_btn.add_theme_color_override("font_color", UIKit.GOLD)
	_quick_btn.pressed.connect(_on_quick_play)
	_connect_box.add_child(_quick_btn)
	var quick_note := UIKit.label("Play with other people online. Points only — no money. CPUs fill empty seats.", 12, Color(1, 1, 1, 0.6))
	quick_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_connect_box.add_child(quick_note)
	var friends_lbl := UIKit.label("— or play with friends —", 13, UIKit.MINT)
	friends_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_connect_box.add_child(friends_lbl)

	_connect_box.add_child(UIKit.label("Table code  (leave empty to start a new table)", 14, UIKit.MINT))
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "e.g. K7QM — ask the friend who started the table"
	_code_edit.max_length = NetworkManager.CODE_LENGTH
	_code_edit.text = NetworkManager.clean_code(_param_from_page_link("room"))
	_code_edit.text_changed.connect(func(_t): _update_join_button())
	_connect_box.add_child(_code_edit)

	_join_btn = UIKit.button("", 19)
	_join_btn.custom_minimum_size.y = 50
	_join_btn.pressed.connect(_on_join)
	_connect_box.add_child(_join_btn)

	# Server address — pre-filled; only needed for your own server / same Wi-Fi
	var addr_lbl := UIKit.label("Server", 12, Color(1, 1, 1, 0.55))
	_connect_box.add_child(addr_lbl)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "Server address, or a host's IP on your Wi-Fi (e.g. 192.168.1.20)"
	_ip_edit.text = _param_from_page_link("server")
	if _ip_edit.text == "":
		_ip_edit.text = GameConfig.DEFAULT_SERVER
	_ip_edit.add_theme_font_size_override("font_size", 13)
	_connect_box.add_child(_ip_edit)
	_update_join_button()

	# Browsers can't host; the desktop / Android app can (same Wi-Fi)
	if NetworkManager.can_host_here():
		var or_lbl := UIKit.label("— or host a table on this device (same Wi-Fi) —", 13, UIKit.MINT)
		or_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_connect_box.add_child(or_lbl)
		var host_btn := UIKit.button("Host a table", 17)
		host_btn.custom_minimum_size.y = 46
		host_btn.pressed.connect(_on_host)
		_connect_box.add_child(host_btn)

	# ── LOBBY VIEW ──
	_lobby_box = VBoxContainer.new()
	_lobby_box.add_theme_constant_override("separation", 10)
	_lobby_box.hide()
	vb.add_child(_lobby_box)

	# Big table code + copy-invite button
	_code_box = HBoxContainer.new()
	_code_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_code_box.add_theme_constant_override("separation", 14)
	var code_cap := UIKit.label("TABLE CODE", 13, UIKit.MINT)
	code_cap.autowrap_mode = TextServer.AUTOWRAP_OFF
	code_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_code_box.add_child(code_cap)
	_code_label = UIKit.title("", 40)
	_code_box.add_child(_code_label)
	var copy_btn := UIKit.button("Copy invite", 14)
	copy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set(NetworkManager.invite_text())
		copy_btn.text = "Copied!"
		get_tree().create_timer(1.5).timeout.connect(func(): copy_btn.text = "Copy invite"))
	_code_box.add_child(copy_btn)
	_code_box.hide()
	_lobby_box.add_child(_code_box)

	# Voice chat: every player decides for themselves (friend tables, browser)
	_voice_box = PanelContainer.new()
	_voice_box.add_theme_stylebox_override("panel", UIKit.style_box(Color(0.1, 0.2, 0.13, 0.9), Color(0.55, 0.85, 0.65, 0.5), 1, 12, 14, 8))
	_voice_box.hide()
	_lobby_box.add_child(_voice_box)

	_info_label = UIKit.label("", 15, UIKit.MINT)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_box.add_child(_info_label)

	var seats_panel := UIKit.panel()
	_lobby_box.add_child(seats_panel)
	_seats_list = VBoxContainer.new()
	seats_panel.add_child(_seats_list)

	_open_note = UIKit.label("Open table: points only — no money. Players who stop playing are replaced by a CPU.", 12, Color(1, 1, 1, 0.6))
	_open_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_open_note.hide()
	_lobby_box.add_child(_open_note)

	_settings_lbl = UIKit.label("", 13, Color(1, 1, 1, 0.7))
	_settings_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_box.add_child(_settings_lbl)

	_host_tools = VBoxContainer.new()
	_host_tools.add_theme_constant_override("separation", 6)
	_lobby_box.add_child(_host_tools)

	_seat_spin = _spin_row(_host_tools, "Seats at the table", GameConfig.MIN_PLAYERS, GameConfig.MAX_PLAYERS, GameConfig.MAX_PLAYERS)
	_seat_spin.value_changed.connect(func(v): NetworkManager.set_seat_count(int(v)))
	var mode_row := HBoxContainer.new()
	var mode_lbl := UIKit.label("Game mode", 15)
	mode_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(mode_lbl)
	_mode_opt = OptionButton.new()
	for m in GameConfig.MODE_LABELS:
		_mode_opt.add_item(m)
	_mode_opt.select(GameConfig.mode_index())
	_mode_opt.item_selected.connect(func(i): GameConfig.game_mode = GameConfig.MODES[i]; NetworkManager.update_settings())
	mode_row.add_child(_mode_opt)
	_host_tools.add_child(mode_row)
	_rate_spin = _spin_row(_host_tools, "Money per point", 0, 1000, GameConfig.rate_per_point)
	_rate_spin.value_changed.connect(func(v): GameConfig.rate_per_point = int(v); NetworkManager.update_settings())

	_start_btn = UIKit.button("Start Game  ▶", 20)
	_start_btn.custom_minimum_size.y = 52
	_start_btn.add_theme_color_override("font_color", UIKit.GOLD)
	_start_btn.pressed.connect(func(): NetworkManager.start_online_game())
	_host_tools.add_child(_start_btn)

	var leave_btn := UIKit.button("Leave")
	leave_btn.pressed.connect(_on_leave)
	_lobby_box.add_child(leave_btn)

	_back_btn = UIKit.button("←  Back to menu", 16)
	_back_btn.custom_minimum_size = Vector2(220, 0)
	_back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back_btn.pressed.connect(_on_back)
	outer.add_child(_back_btn)

	UIKit.mobile_friendly_inputs(self)   # Phone keyboard: close + re-fit after typing
	NetworkManager.lobby_changed.connect(_refresh)
	NetworkManager.joined_lobby.connect(_refresh)
	NetworkManager.connection_failed.connect(_on_failed)
	NetworkManager.connect_progress.connect(func(msg): _info_label.text = msg)
	VoiceChat.state_changed.connect(_refresh)

	_stats_req = HTTPRequest.new()
	_stats_req.timeout = 70.0   # A sleeping free server can take a minute to wake
	_stats_req.request_completed.connect(_on_stats)
	add_child(_stats_req)
	var poll := Timer.new()
	poll.wait_time = STATS_EVERY
	poll.autostart = true
	poll.timeout.connect(_fetch_stats)
	add_child(poll)
	_ip_edit.text_submitted.connect(func(_t): _fetch_stats())
	_ip_edit.focus_exited.connect(_fetch_stats)
	_fetch_stats()

	if NetworkManager.is_online():
		_refresh()   # Came back from a game while still connected


# ── PLAYERS ONLINE ──────────────────────────────────────
func _fetch_stats() -> void:
	if _stats_busy or not _connect_box.visible:
		return
	var url := NetworkManager.stats_url(_ip_edit.text)
	if url == "":
		_set_online_visible(false)   # A host on your Wi-Fi has no /stats
		return
	if not _online_lbl.visible:
		_online_lbl.text = "Checking who's online..."
		_set_online_visible(true)
	_stats_busy = _stats_req.request(url) == OK


func _on_stats(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_stats_busy = false
	var data : Variant = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	if not data is Dictionary:
		_set_online_visible(false)
		return
	var n := int(data.get("players", 0))
	var waiting := int(data.get("open_waiting", 0))
	if n == 0:
		_online_lbl.text = "●  Nobody's online right now — Quick Play starts a table with CPUs"
	else:
		_online_lbl.text = "●  %d %s online" % [n, "player" if n == 1 else "players"]
		if waiting > 0:
			_online_lbl.text += "  ·  %d waiting at an open table — tap Quick Play!" % waiting
	_set_online_visible(true)


# The online line takes the subtitle's place (saves room on small screens)
func _set_online_visible(on: bool) -> void:
	if _connect_box.visible:
		_online_lbl.visible = on
		_subtitle.visible = not on


func _spin_row(parent: Control, text: String, lo: int, hi: int, val: int) -> SpinBox:
	var row := HBoxContainer.new()
	var l := UIKit.label(text, 15)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.value = val
	row.add_child(sp)
	parent.add_child(row)
	return sp


func _check_row(parent: Control, text: String, on: bool) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = text
	cb.button_pressed = on
	cb.add_theme_font_size_override("font_size", 15)
	parent.add_child(cb)
	return cb


func _on_host() -> void:
	_set_error("")
	var err := NetworkManager.host_game(_name_edit.text)
	if err != "":
		_set_error(err)
		return
	NetworkManager.set_seat_count(int(_seat_spin.value))
	_refresh()


func _on_quick_play() -> void:
	_set_error("")
	if _ip_edit.text.strip_edges() == "":
		_ip_edit.text = GameConfig.DEFAULT_SERVER
	var err := NetworkManager.join_game(_ip_edit.text, _name_edit.text, NetworkManager.QUICK_CODE)
	if err != "":
		_set_error(err)
		return
	_show_lobby_view(true)
	_host_tools.hide()
	_code_box.hide()
	_open_note.hide()
	_seats_list.get_parent().hide()
	_info_label.text = "Finding an open table..."


# Open tables count down to the next game
func _process(_delta: float) -> void:
	if _lobby_box.visible and NetworkManager.table_open and NetworkManager.is_online():
		_info_label.text = _open_info()


func _open_info() -> String:
	var secs := NetworkManager.seconds_to_start()
	var people := NetworkManager.lobby.size()
	var who := "Just you so far" if people == 1 else "%d people here" % people
	if secs < 0:
		return "Open table — %s. Waiting to start..." % who
	if secs == 0:
		return "Open table — starting now!"
	return "Open table — %s. The game starts in %ds; empty seats get CPUs." % [who, secs]


func _on_join() -> void:
	_set_error("")
	if _ip_edit.text.strip_edges() == "":
		_set_error("Type the table address first (from your friend's link, or the host's IP).")
		return
	var code := NetworkManager.clean_code(_code_edit.text)
	var err := NetworkManager.join_game(_ip_edit.text, _name_edit.text, code)
	if err != "":
		_set_error(err)
		return
	_show_lobby_view(true)
	_host_tools.hide()
	_code_box.hide()
	_seats_list.get_parent().hide()
	_info_label.text = ("Joining table %s..." % code) if code != "" else "Starting a new table..."


# In the lobby, Leave replaces Back (and saves room on phone screens)
func _show_lobby_view(on: bool) -> void:
	_connect_box.visible = not on
	_lobby_box.visible = on
	_back_btn.visible = not on
	_subtitle.visible = not on
	_title.visible = not on   # The big table code is the heading in the lobby
	if on:
		_online_lbl.hide()
	else:
		_online_lbl.hide()
		_fetch_stats()


func _update_join_button() -> void:
	var code := NetworkManager.clean_code(_code_edit.text)
	_join_btn.text = ("Join table %s" % code) if code != "" else "Start a new table"


func _on_failed(reason: String) -> void:
	_set_error(reason)
	_show_lobby_view(false)


func _on_leave() -> void:
	NetworkManager.leave()
	_show_lobby_view(false)


func _on_back() -> void:
	NetworkManager.leave()
	get_tree().change_scene_to_file(MENU_SCENE)


func _refresh() -> void:
	if not NetworkManager.is_online():
		return
	_show_lobby_view(true)
	_seats_list.get_parent().show()

	for c in _seats_list.get_children():
		c.queue_free()
	for s in NetworkManager.seat_count:
		var txt := "Seat %d:  %s" % [s + 1, NetworkManager.seat_label(s)]
		var me := false
		for id in NetworkManager.lobby:
			if NetworkManager.lobby[id]["seat"] == s and id == NetworkManager.my_peer_id():
				me = true
		for id in NetworkManager.lobby:
			if NetworkManager.lobby[id]["seat"] == s and VoiceChat.is_member(id):
				txt += "   · in voice"
		var l := UIKit.label(txt + ("   ← you" if me else ""), 16, UIKit.GOLD if me else Color.WHITE)
		_seats_list.add_child(l)
	_refresh_voice()

	_settings_lbl.text = GameConfig.settings_summary()
	if NetworkManager.table_open:
		_settings_lbl.text = "Mode: %s  ·  Points only" % GameConfig.MODE_LABELS[GameConfig.mode_index()]
	# Show the code to share (a same-Wi-Fi host table doesn't need one)
	var show_code : bool = NetworkManager.table_code != "" and NetworkManager.table_code != NetworkManager.HOME_CODE
	_code_box.visible = show_code
	_code_label.text = NetworkManager.table_code
	_open_note.visible = NetworkManager.table_open
	if NetworkManager.table_open:
		_info_label.text = _open_info()
	elif NetworkManager.is_host():
		var ips := NetworkManager.local_ips()
		_info_label.text = "You are hosting. Friends join with:  %s   (port %d)" % [
			", ".join(ips) if not ips.is_empty() else "your IP", NetworkManager.DEFAULT_PORT]
	elif NetworkManager.can_manage():
		_info_label.text = "Share the code with your friends. You're the table leader — pick the settings and start when everyone's in."
	else:
		_info_label.text = "Connected! Waiting for %s to start the game..." % _leader_name()
	if NetworkManager.table_open:
		# Fixed settings; the leader can only skip the wait
		_host_tools.visible = NetworkManager.can_manage()
		for c in _host_tools.get_children():
			c.visible = c == _start_btn
		_start_btn.text = "Start now  ▶"
	elif NetworkManager.can_manage():
		_host_tools.show()
		for c in _host_tools.get_children():
			c.visible = true
		_start_btn.text = "Start Game  ▶"
		_seat_spin.set_value_no_signal(NetworkManager.seat_count)
		_seat_spin.min_value = max(GameConfig.MIN_PLAYERS, NetworkManager.lobby.size())
		_mode_opt.select(GameConfig.mode_index())
		_rate_spin.set_value_no_signal(GameConfig.rate_per_point)
	else:
		_host_tools.hide()


func _leader_name() -> String:
	var l : Dictionary = NetworkManager.lobby.get(NetworkManager.leader_id, {})
	return l.get("name", "the leader")


# In the browser, a shared link looks like  …/index.html?server=…&room=K7QM
func _param_from_page_link(key: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var v : Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('%s') || ''" % key, true)
	return str(v) if v != null else ""


func _set_error(msg: String) -> void:
	_error_label.text = msg
	_error_label.visible = msg != ""


# ── VOICE CHAT CHOICE ───────────────────────────────────
func _refresh_voice() -> void:
	for c in _voice_box.get_children():
		c.queue_free()
	if not VoiceChat.available():
		_voice_box.hide()
		return
	_voice_box.show()
	# Said yes earlier (e.g. at another table) → join this table's voice too
	if VoiceChat.supported() and VoiceChat.choice == "yes" and not VoiceChat.joined \
			and not VoiceChat.asking and VoiceChat.error == "":
		VoiceChat.turn_on.call_deferred()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_voice_box.add_child(vb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var head := UIKit.label("", 15, UIKit.CREAM)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(head)
	var note := UIKit.label("", 12, Color(1, 1, 1, 0.65))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(note)

	if not VoiceChat.supported():
		head.text = "Voice chat"
		note.text = "Voice chat works in the browser version of the game (itch.io page)."
		return
	if VoiceChat.joined:
		var n := VoiceChat.members.size()
		head.text = "Voice on%s  ·  %d in voice" % ["  (muted)" if VoiceChat.muted else "", n]
		row.add_child(_voice_btn("Unmute" if VoiceChat.muted else "Mute", func(): VoiceChat.set_muted(not VoiceChat.muted)))
		row.add_child(_voice_btn("Leave voice", VoiceChat.turn_off))
		note.text = "Only players at this table who turned voice on can hear you."
	elif VoiceChat.asking:
		head.text = "Waiting for your microphone..."
		note.text = "Your browser is asking to use the microphone — tap Allow."
		row.add_child(_voice_btn("Cancel", VoiceChat.turn_off))
	elif VoiceChat.error != "":
		head.text = "Voice chat didn't start"
		note.text = VoiceChat.error
		row.add_child(_voice_btn("Try again", VoiceChat.turn_on))
		row.add_child(_voice_btn("No thanks", VoiceChat.turn_off))
	elif VoiceChat.choice == "no":
		head.text = "Voice chat is off"
		note.text = "Others at the table can't hear you, and you can't hear them."
		row.add_child(_voice_btn("Turn on voice", VoiceChat.turn_on))
	else:
		head.text = "Talk with your table while you play?"
		note.text = "Voice chat uses your microphone — your browser will ask for permission. Only players at this table who also turn it on can hear you. You can mute or leave any time."
		row.add_child(_voice_btn("Turn on voice", VoiceChat.turn_on, true))
		row.add_child(_voice_btn("No thanks", VoiceChat.turn_off))


func _voice_btn(text: String, cb: Callable, gold: bool = false) -> Button:
	var b := UIKit.button(text, 14)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if gold:
		b.add_theme_color_override("font_color", UIKit.GOLD)
	b.pressed.connect(cb)
	return b
