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

	t += "[b][color=#f5a623]Selecting cards[/color][/b]\n"
	t += "• Click cards in your hand to select them (they get a gold border). Click again to unselect.\n"
	t += "• You can select cards in ANY order — the game works out the sets for you.\n\n"

	t += "[b][color=#f5a623]Your turn, step by step[/color][/b]\n"
	t += "1. [b]Tunnela[/b] (start of game only): if you were dealt 3 identical cards, select them and press [b]Declare Tunnela[/b], then [b]Start Play[/b].\n"
	t += "2. [b]Show Sets[/b] (once, optional): select your 3 pure sequences / Tunnelas — or 14 cards for 7 Dublees — and press [b]📋 Show Sets[/b]. You can do this before drawing (you cut straight away) or after drawing (you throw, then cut).\n"
	t += "3. [b]Draw[/b]: press [b]Draw[/b] on the deck, or [b]Pick Up[/b] to take the latest discard. A discard marked [b](dead)[/b] can't be taken.\n"
	t += "4. [b]Throw[/b]: select one card and press [b]✕ Discard[/b].\n"
	t += "5. [b]Cut[/b]: if you were the first to show, pick the Left or Right pile — that reveals the Tiplu.\n"
	t += "6. [b]Finish[/b]: once you've seen the Tiplu, press [b]🏆 Finish[/b]. Select the one card you want to throw first, or nothing at all and the game finds the best way for you.\n\n"

	t += "[b][color=#f5a623]Helpful buttons[/color][/b]\n"
	t += "• [b]💡 Hint[/b] highlights sets in your hand.\n"
	t += "• [b]📊 Points[/b] shows the points table and your current Maal.\n"
	t += "• After you see the Tiplu, special cards are labelled in your hand: [Tiplu], [Jhiplu], [Poplu], [Alter], [Ord.Joker].\n\n"

	t += "[b][color=#f5a623]End of the game[/color][/b]\n"
	t += "• The score sheet shows every player's Maal item by item, the Maal balance, the game bonus and the final amount to pay or receive — with the maths written out, so nobody has to argue.\n\n"

	t += "[b][color=#f5a623]Playing online with friends[/color][/b]\n"
	t += "• [b]Same Wi-Fi:[/b] join using the IP shown in the host's lobby (e.g. 192.168.1.20).\n"
	t += "• [b]Different places:[/b] the easiest way is for everyone to install the free app [b]Tailscale[/b] and join using the host's Tailscale IP (100.x.x.x). Or the host can forward UDP port 7777 on their router and share their public IP.\n"
	t += "• If someone disconnects, a CPU takes over their seat so the game can finish.\n"
	return t
