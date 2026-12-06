extends Control

# ═══════════════════════════════════════════════════════
#  MainMenu.gd — title screen.
#  Left: the game's title over a fan of cards.
#  Right: a glass panel with Play buttons, settings and
#  links to the Rules / How to Play pages.
# ═══════════════════════════════════════════════════════

const GAME_SCENE   := "res://scenes/screens/GameScene.tscn"
const RULES_SCENE  := "res://scenes/screens/RulesScreen.tscn"
const HOWTO_SCENE  := "res://scenes/screens/HowToPlayScreen.tscn"
const LOBBY_SCENE  := "res://scenes/screens/LobbyScreen.tscn"
const HISTORY_SCENE := "res://scenes/screens/HistoryScreen.tscn"

var _fan : Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	UIKit.background(self)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	add_child(row)

	row.add_child(_build_title_side())
	row.add_child(_build_menu_side())

	modulate.a = 0.0
	var t := create_tween()
	t.tween_property(self, "modulate:a", 1.0, 0.5)


# ── LEFT: title + card fan ─────────────────────────────
func _build_title_side() -> Control:
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 6)

	var title := UIKit.title("Marriage", 110)
	side.add_child(title)
	var sub := UIKit.label("THE CLASSIC NEPALI CARD GAME", 16, UIKit.MINT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side.add_child(sub)

	_fan = Control.new()
	_fan.custom_minimum_size = Vector2(0, 330)
	_fan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(_fan)
	_fan.resized.connect(_layout_fan)
	_build_fan()

	var foot := UIKit.label("21 cards · 3 decks · 2–5 players · play with friends online", 13, Color(1, 1, 1, 0.5))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side.add_child(foot)
	return side


func _build_fan() -> void:
	var cards := [
		[CardData.Rank.THREE, CardData.Suit.HEARTS],
		[CardData.Rank.FOUR,  CardData.Suit.HEARTS],
		[CardData.Rank.WILD,  CardData.Suit.JOKER],
		[CardData.Rank.FIVE,  CardData.Suit.HEARTS],
		[CardData.Rank.FOUR,  CardData.Suit.DIAMONDS],
	]
	var roles := [CardData.Role.JHIPLU, CardData.Role.TIPLU, CardData.Role.WILD_JOKER,
		CardData.Role.POPLU, CardData.Role.ALTER]
	for i in cards.size():
		var c := CardData.new()
		c.rank = cards[i][0]
		c.suit = cards[i][1]
		c.role = roles[i]
		var v := CardView.make(c, Vector2(130, 186))
		v.show_role = true
		v.pivot_offset = Vector2(65, 330)
		_fan.add_child(v)


func _layout_fan() -> void:
	var n := _fan.get_child_count()
	var cx := _fan.size.x / 2.0
	for i in n:
		var v : Control = _fan.get_child(i)
		var k := float(i) - (n - 1) / 2.0
		v.position = Vector2(cx - 65 + k * 30, 60 + abs(k) * 14)
		v.rotation = deg_to_rad(k * 11.0)
		# Gentle float animation
		if not v.has_meta("anim"):
			v.set_meta("anim", true)
			var t := v.create_tween().set_loops()
			t.tween_property(v, "position:y", v.position.y - 6, 1.6 + i * 0.15).set_trans(Tween.TRANS_SINE)
			t.tween_property(v, "position:y", v.position.y, 1.6 + i * 0.15).set_trans(Tween.TRANS_SINE)


# ── RIGHT: menu panel ───────────────────────────────────
func _build_menu_side() -> Control:
	var wrap := CenterContainer.new()
	wrap.custom_minimum_size = Vector2(560, 0)
	wrap.size_flags_horizontal = Control.SIZE_SHRINK_END

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	wrap.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	if NetworkManager.last_error != "":
		var err := UIKit.label("⚠  " + NetworkManager.last_error, 14, Color(1, 0.55, 0.5))
		err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(err)
		NetworkManager.last_error = ""

	vb.add_child(_section("PLAY AGAINST THE COMPUTER"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for n in [2, 3, 4, 5]:
		var b := UIKit.button("%d Players" % n, 19)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 52
		b.pressed.connect(_start_local.bind(n))
		grid.add_child(b)
	vb.add_child(grid)

	vb.add_child(_section("PLAY WITH FRIENDS"))
	var online := UIKit.button("Play Online", 19)
	online.custom_minimum_size.y = 52
	online.add_theme_color_override("font_color", UIKit.GOLD)
	online.pressed.connect(func(): get_tree().change_scene_to_file(LOBBY_SCENE))
	vb.add_child(online)

	vb.add_child(_section("TABLE SETTINGS"))
	vb.add_child(_option_row("CPU difficulty", ["Easy", "Medium", "Hard"], GameConfig.cpu_difficulty,
		func(i): GameConfig.cpu_difficulty = i))
	vb.add_child(_option_row("Game mode", Array(GameConfig.MODE_LABELS), GameConfig.mode_index(),
		func(i): GameConfig.game_mode = GameConfig.MODES[i]))

	var rate_row := HBoxContainer.new()
	var rate_lbl := UIKit.label("Money per point", 15)
	rate_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rate_row.add_child(rate_lbl)
	var rate := SpinBox.new()
	rate.min_value = 0
	rate.max_value = 1000
	rate.value = GameConfig.rate_per_point
	rate.value_changed.connect(func(v): GameConfig.rate_per_point = int(v))
	rate_row.add_child(rate)
	vb.add_child(rate_row)

	var links := HBoxContainer.new()
	links.add_theme_constant_override("separation", 10)
	for pair in [["Rules", RULES_SCENE], ["How to Play", HOWTO_SCENE], ["History", HISTORY_SCENE]]:
		var b := UIKit.button(pair[0], 16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var scene_path : String = pair[1]
		b.pressed.connect(func(): get_tree().change_scene_to_file(scene_path))
		links.add_child(b)
	vb.add_child(_spacer(4))
	vb.add_child(links)

	var ver := UIKit.label("v0.3.0", 11, Color(1, 1, 1, 0.3))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(ver)
	return wrap


func _section(text: String) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var l := UIKit.label(text, 12, UIKit.GOLD)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	hb.add_child(l)
	var line := ColorRect.new()
	line.color = Color(UIKit.GOLD.r, UIKit.GOLD.g, UIKit.GOLD.b, 0.25)
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(line)
	return hb


func _option_row(text: String, items: Array, selected: int, on_pick: Callable) -> Control:
	var row := HBoxContainer.new()
	var l := UIKit.label(text, 15)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var opt := OptionButton.new()
	for it in items:
		opt.add_item(it)
	opt.select(selected)
	opt.custom_minimum_size.x = 240
	opt.fit_to_longest_item = false
	opt.item_selected.connect(on_pick)
	row.add_child(opt)
	return row


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _start_local(num_players: int) -> void:
	NetworkManager.leave()
	GameState.num_players    = num_players
	GameState.is_multiplayer = false
	GameState.local_player   = 0
	GameState.human_seats    = [0]
	GameState.seat_names     = []
	get_tree().change_scene_to_file(GAME_SCENE)
