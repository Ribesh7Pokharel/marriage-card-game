extends Control

# ═══════════════════════════════════════════════════════
#  HistoryScreen.gd — your recent ONLINE games, stored on
#  this device. Shows your totals and every game's result
#  (points and money for each player). Games older than
#  GameHistory.RETENTION_DAYS are removed automatically.
# ═══════════════════════════════════════════════════════

const MENU_SCENE := "res://scenes/screens/MainMenu.tscn"

var _list : VBoxContainer
var _summary : Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	UIKit.background(self)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 90)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	margin.add_child(vb)
	vb.add_child(UIKit.title("Game History", 44))

	_summary = UIKit.label("", 16, UIKit.CREAM)
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_summary)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)

	var note := UIKit.label("Only online games are saved, on this device. Games older than %d days are deleted automatically." % GameHistory.RETENTION_DAYS, 12, Color(1, 1, 1, 0.5))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(note)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	vb.add_child(buttons)
	var back := UIKit.button("←  Back", 16)
	back.custom_minimum_size = Vector2(180, 0)
	back.pressed.connect(func(): get_tree().change_scene_to_file(MENU_SCENE))
	buttons.add_child(back)
	var clear := UIKit.button("Clear history", 16)
	clear.pressed.connect(_confirm_clear)
	buttons.add_child(clear)

	_build()


func _build() -> void:
	for c in _list.get_children():
		c.queue_free()
	var week := GameHistory.totals(7)
	var month := GameHistory.totals(GameHistory.RETENTION_DAYS)
	_summary.text = "Last 7 days: %s     ·     Last %d days: %s" % [
		_total_text(week), GameHistory.RETENTION_DAYS, _total_text(month)]

	if GameHistory.entries.is_empty():
		var empty := UIKit.label("No online games yet. Finish a game in Play Online and it will show up here.", 16, UIKit.MINT)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_list.add_child(empty)
		return
	for e in GameHistory.entries:
		_list.add_child(_entry_card(e))


func _total_text(t: Dictionary) -> String:
	if int(t["games"]) == 0:
		return "no games"
	var s := "%d games, %d won, %s pts" % [t["games"], t["wins"], _signed(int(t["net"]))]
	if int(t["money"]) != int(t["net"]):
		s += " (money %s)" % _signed(int(t["money"]))
	return s


func _entry_card(e: Dictionary) -> Control:
	var card := PanelContainer.new()
	var me_idx : int = int(e["me"])
	var me : Dictionary = e["players"][me_idx]
	var won : bool = me["winner"]
	card.add_theme_stylebox_override("panel", UIKit.style_box(
		Color(0.02, 0.09, 0.05, 0.8), UIKit.GOLD if won else Color(1, 1, 1, 0.12), 2 if won else 1, 14, 16, 10))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var head := HBoxContainer.new()
	var when := Time.get_datetime_string_from_unix_time(int(e["time"]) + _tz_offset(), true)
	var title := UIKit.label("%s   ·   Table %s   ·   %s mode" % [when.substr(0, 16), e.get("table", "?"), str(e.get("mode", "")).capitalize()], 13, UIKit.MINT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(title)
	var net : int = int(me["net"])
	var verdict := ("You won  " if won else "") + ("received %d" % net if net >= 0 else "paid %d" % -net)
	if int(e.get("rate", 0)) > 0:
		verdict += "  (money %s)" % _signed(int(me["money"]))
	var res := UIKit.label(verdict, 15, Color(0.37, 0.83, 0.37) if net >= 0 else Color(1, 0.42, 0.42))
	res.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(res)
	vb.add_child(head)

	var rows := HFlowContainer.new()
	rows.add_theme_constant_override("h_separation", 22)
	for i in e["players"].size():
		var p : Dictionary = e["players"][i]
		var pn : int = int(p["net"])
		var txt := "%s%s  %s" % ["★ " if p["winner"] else "", p["name"], _signed(pn)]
		if int(e.get("rate", 0)) > 0:
			txt += " (%s)" % _signed(int(p["money"]))
		var col : Color = UIKit.GOLD if i == me_idx else UIKit.CREAM
		var l := UIKit.label(txt, 14, col)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		rows.add_child(l)
	vb.add_child(rows)
	return card


func _confirm_clear() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Clear history"
	dlg.dialog_text = "Delete all saved games on this device?"
	dlg.confirmed.connect(func(): GameHistory.clear(); _build())
	add_child(dlg)
	dlg.popup_centered()


func _tz_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


static func _signed(v: int) -> String:
	return ("+%d" % v) if v > 0 else str(v)
