extends Control

# ═══════════════════════════════════════════════════════
#  HowToPlayScreen.gd — how to use this app's controls.
#  (The rules themselves live on the Rules page.)
# ═══════════════════════════════════════════════════════

const MENU_SCENE := "res://scenes/screens/MainMenu.tscn"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UIKit.text_page(self, "How to Play", _text(), MENU_SCENE)


func _text() -> String:
	var t := ""
	t += "[b][color=#f5a623]Starting a game[/color][/b]\n"
	t += "• [b]Offline:[/b] pick 2–5 players on the main menu. You play against CPUs.\n"
	t += "• [b]Settings[/b] on the main menu: CPU difficulty, game mode (Normal / Murder / Kidnap), and money per point.\n"
	t += "• [b]Online:[/b] press Play Online. One friend presses [b]Host[/b], everyone else types the host's IP and presses [b]Join[/b]. Empty seats are filled by CPUs. The host picks the settings and presses Start.\n\n"

	t += "[b][color=#f5a623]Your cards[/color][/b]\n"
	t += "• [b]Tap[/b] a card to select it (it lifts up with a gold glow). Tap again to unselect.\n"
	t += "• [b]Arrange your hand:[/b] drag a card and drop it on another card to move it there. Your order stays as you set it for the whole game — new cards always arrive on the right.\n"
	t += "• [b]Sort by suit[/b] / [b]Sort by number[/b] (above your hand) re-sorts in one go if you want a fresh start.\n"
	t += "• When showing or finishing you can select cards in ANY order — the game works out the sets for you.\n\n"

	t += "[b][color=#f5a623]Your turn, step by step[/color][/b]\n"
	t += "1. [b]Tunnela[/b] (start of game only): if you were dealt 3 identical cards, select them and press [b]Declare Tunnela[/b], then [b]Start Play[/b].\n"
	t += "2. [b]Show Sets[/b] (once, optional): select your 3 pure sequences / Tunnelas — or 14 cards for 7 Dublees — and press [b]Show Sets[/b]. You can do this before drawing (you cut straight away) or after drawing (you throw, then cut).\n"
	t += "3. [b]Draw[/b]: [b]tap the deck[/b], or [b]tap the discard pile[/b] to take the latest discard. The pile you can use glows gold. A discard marked [b](dead)[/b] can't be taken.\n"
	t += "4. [b]Throw[/b]: [b]drag a card onto the discard pile[/b] (it glows green). Or select one card and tap the discard pile.\n"
	t += "5. [b]Cut[/b]: if you were the first to show, pick the Left or Right pile — that reveals the Tiplu.\n"
	t += "6. [b]Finish[/b]: once you've seen the Tiplu, press [b]Finish[/b]. Select the one card you want to throw first, or nothing at all and the game finds the best way for you.\n\n"

	t += "[b][color=#f5a623]Helpful buttons (top right)[/color][/b]\n"
	t += "• [b]Hint[/b] highlights sets in your hand.\n"
	t += "• [b]Points[/b] shows the points table and your current Maal.\n"
	t += "• After you see the Tiplu, special cards get a coloured tag in your hand: TIPLU, JHIPLU, POPLU, ALTER, JOKER, WILD.\n\n"

	t += "[b][color=#f5a623]End of the game[/color][/b]\n"
	t += "• The score sheet shows every player's Maal item by item, the Maal balance, the game bonus and the final amount to pay or receive — with the maths written out, so nobody has to argue.\n\n"

	t += "[b][color=#f5a623]Playing online with friends[/color][/b]\n"
	t += "• [b]From a link:[/b] open the link your friend sent (it works in any phone or computer browser), type your name and press [b]Join table[/b].\n"
	t += "• The first person to join is the [b]table leader[/b]: they choose the seats and settings and press [b]Start Game[/b]. Empty seats are played by CPUs.\n"
	t += "• [b]Same Wi-Fi with the app:[/b] one person presses [b]Host a table[/b] in the Android, Mac or Windows app; others type the address shown in their lobby.\n"
	t += "• If someone disconnects, a CPU takes over their seat so the game can finish.\n"
	return t
