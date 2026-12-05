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
	outer.add_child(UIKit.title("Play Online", 56))
	var sub := UIKit.label("Host a table for your friends, or join theirs", 15, UIKit.MINT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(sub)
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

	_connect_box.add_child(UIKit.label("Table address", 14, UIKit.MINT))
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "Link from your friend, or a host's IP (e.g. 192.168.1.20)"
	_ip_edit.text = _address_from_page_link()
	if _ip_edit.text == "":
		_ip_edit.text = GameConfig.DEFAULT_SERVER
	_connect_box.add_child(_ip_edit)
	var join_btn := UIKit.button("Join table", 19)
	join_btn.custom_minimum_size.y = 50
	join_btn.pressed.connect(_on_join)
	_connect_box.add_child(join_btn)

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

	_info_label = UIKit.label("", 15, UIKit.MINT)
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_box.add_child(_info_label)

	var seats_panel := UIKit.panel()
	_lobby_box.add_child(seats_panel)
	_seats_list = VBoxContainer.new()
	seats_panel.add_child(_seats_list)

	_settings_lbl = UIKit.label("", 13, Color(1, 1, 1, 0.7))
	_settings_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_box.add_child(_settings_lbl)

	_host_tools = VBoxContainer.new()
	_host_tools.add_theme_constant_override("separation", 6)
	_lobby_box.add_child(_host_tools)

	_seat_spin = _spin_row(_host_tools, "Seats at the table", GameConfig.MIN_PLAYERS, GameConfig.MAX_PLAYERS, 4)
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

	var back := UIKit.button("←  Back to menu", 16)
	back.custom_minimum_size = Vector2(220, 0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_on_back)
	outer.add_child(back)

	NetworkManager.lobby_changed.connect(_refresh)
	NetworkManager.joined_lobby.connect(_refresh)
	NetworkManager.connection_failed.connect(_on_failed)
	NetworkManager.connect_progress.connect(func(msg): _info_label.text = msg)

	if NetworkManager.is_online():
		_refresh()   # Came back from a game while still connected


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


func _on_join() -> void:
	_set_error("")
	if _ip_edit.text.strip_edges() == "":
		_set_error("Type the table address first (from your friend's link, or the host's IP).")
		return
	var err := NetworkManager.join_game(_ip_edit.text, _name_edit.text)
	if err != "":
		_set_error(err)
		return
	_connect_box.hide()
	_lobby_box.show()
	_host_tools.hide()
	_seats_list.get_parent().hide()
	_info_label.text = "Connecting to %s..." % _ip_edit.text


func _on_failed(reason: String) -> void:
	_set_error(reason)
	_connect_box.show()
	_lobby_box.hide()


func _on_leave() -> void:
	NetworkManager.leave()
	_connect_box.show()
	_lobby_box.hide()


func _on_back() -> void:
	NetworkManager.leave()
	get_tree().change_scene_to_file(MENU_SCENE)


func _refresh() -> void:
	if not NetworkManager.is_online():
		return
	_connect_box.hide()
	_lobby_box.show()
	_seats_list.get_parent().show()

	for c in _seats_list.get_children():
		c.queue_free()
	for s in NetworkManager.seat_count:
		var txt := "Seat %d:  %s" % [s + 1, NetworkManager.seat_label(s)]
		var me := false
		for id in NetworkManager.lobby:
			if NetworkManager.lobby[id]["seat"] == s and id == NetworkManager.my_peer_id():
				me = true
		var l := UIKit.label(txt + ("   ← you" if me else ""), 16, UIKit.GOLD if me else Color.WHITE)
		_seats_list.add_child(l)

	_settings_lbl.text = GameConfig.settings_summary()
	if NetworkManager.is_host():
		var ips := NetworkManager.local_ips()
		_info_label.text = "You are hosting. Friends join with:  %s   (port %d)" % [
			", ".join(ips) if not ips.is_empty() else "your IP", NetworkManager.DEFAULT_PORT]
	elif NetworkManager.can_manage():
		_info_label.text = "You're the table leader — pick the settings and start when everyone's in."
	else:
		_info_label.text = "Connected! Waiting for %s to start the game..." % _leader_name()
	if NetworkManager.can_manage():
		_host_tools.show()
		_seat_spin.set_value_no_signal(NetworkManager.seat_count)
		_seat_spin.min_value = max(GameConfig.MIN_PLAYERS, NetworkManager.lobby.size())
		_mode_opt.select(GameConfig.mode_index())
		_rate_spin.set_value_no_signal(GameConfig.rate_per_point)
	else:
		_host_tools.hide()


func _leader_name() -> String:
	var l : Dictionary = NetworkManager.lobby.get(NetworkManager.leader_id, {})
	return l.get("name", "the leader")


# In the browser, a shared link looks like  …/index.html?server=my-table.trycloudflare.com
func _address_from_page_link() -> String:
	if not OS.has_feature("web"):
		return ""
	var v : Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('server') || ''", true)
	return str(v) if v != null else ""


func _set_error(msg: String) -> void:
	_error_label.text = msg
	_error_label.visible = msg != ""
