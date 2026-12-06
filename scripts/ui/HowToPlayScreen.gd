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
	t += "• [b]Online:[/b] press Play Online — start a table and share its code, or join a friend's table with their code.\n\n"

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

	t += "[b][color=#f5a623]Quick Play (open tables)[/color][/b]\n"
	t += "• Play Online → type your name → [b]Quick Play[/b]. You're seated at an open table with other people online.\n"
	t += "• The game starts by itself after a short countdown (or sooner when the table fills up). Empty seats are played by CPUs.\n"
	t += "• Open tables are [b]points only — no money[/b], with fixed settings (Murder mode).\n"
	t += "• If you don't play for about a minute, a CPU takes your seat so the others aren't kept waiting.\n"
	t += "• After each game the next one starts automatically — press Menu to leave.\n"
	t += "• [b]Chat[/b] (top right) sends a quick message like \"Good luck!\" — it pops up next to your name for everyone. Turn on [b]Mute[/b] there to hide other players' messages.\n\n"

	t += "[b][color=#f5a623]Playing online with friends[/color][/b]\n"
	t += "• [b]Start a table:[/b] Play Online → type your name, leave the table code empty and press [b]Start a new table[/b]. You get a 4-letter code like [b]K7QM[/b] — press [b]Copy invite[/b] and send it to your friends.\n"
	t += "• [b]Join a friend:[/b] Play Online → type your name and their code, then press [b]Join table[/b]. Many groups can play at the same time, each at their own table.\n"
	t += "• The person who starts the table is its [b]leader[/b]: they choose the seats and settings and press [b]Start Game[/b]. Empty seats are played by CPUs.\n"
	t += "• [b]Same Wi-Fi with the app:[/b] one person presses [b]Host a table[/b] in the Android, Mac or Windows app; others type the address shown in their lobby.\n"
	t += "• If someone disconnects, a CPU takes over their seat so the game can finish.\n"
	t += "• [b]Voice chat[/b] (friend tables, in the browser): on the table page choose [b]Turn on voice[/b] or [b]No thanks[/b]. Your browser asks to use your microphone — tap Allow. Only players at your table who also turned voice on can hear you. In the game, the [b]Mic on[/b] button (top right) lets you mute or leave voice; a player's [b]Voice[/b] tag lights up while they talk.\n"
	return t
