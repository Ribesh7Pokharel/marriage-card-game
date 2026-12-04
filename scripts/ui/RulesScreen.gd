extends Control

# ═══════════════════════════════════════════════════════
#  RulesScreen.gd — the rules of Marriage, following the
#  "Marriage: How to Play" rule book. The points tables are
#  generated from GameConfig, so they always match exactly
#  what the game calculates.
# ═══════════════════════════════════════════════════════

const MENU_SCENE := "res://scenes/screens/MainMenu.tscn"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UIKit.text_page(self, "Rules of Marriage", rules_bbcode(), MENU_SCENE)


static func _h(text: String) -> String:
	return "[b][color=#f5a623]%s[/color][/b]\n" % text


static func rules_bbcode() -> String:
	var t := ""
	t += "Marriage is a Nepali card game for 2–5 players using 3 decks: arrange your 21 cards into sets, reveal the hidden Tiplu, and finish first.\n\n"

	t += _h("Setup")
	t += "• 159 cards: three standard decks plus three Wild Jokers.\n"
	t += "• Seating: everyone blindly picks a card. Highest is the Wild Joker, then A, K, Q … 2. The lowest card is the dealer; identical cards pick again.\n"
	t += "• The dealer deals 21 cards to each player. The rest is the face-down draw pile; one card is turned face up — the [b]choice card[/b] — to start the discard pile.\n"
	t += "• The player after the dealer goes first. The dealer passes one seat after each game.\n\n"

	t += _h("Key terms (example: Tiplu is 4♥)")
	t += "[table=3]"
	t += _row("[b]Term[/b]", "[b]Meaning[/b]", "[b]Example[/b]")
	t += _row("Tiplu", "The trump card cut from the deck; other copies are Tiplus too", "4♥")
	t += _row("Jhiplu", "One rank below the Tiplu, same suit", "3♥")
	t += _row("Poplu", "One rank above the Tiplu, same suit", "5♥")
	t += _row("Alter", "Same rank as the Tiplu, same colour, other suit", "4♦")
	t += _row("Ordinary Joker", "Same rank, other colour — wild but worth 0", "4♠ 4♣")
	t += _row("Wild Joker", "The printed Joker — always wild", "Joker")
	t += "[/table]\n"
	t += "[b]Maal[/b] = the scoring cards: Tiplu, Jhiplu, Poplu, Alters and Wild Jokers.\n\n"

	t += _h("Your turn")
	t += "1. Draw the top card of the pile, or take the top discard.\n"
	t += "2. Lay down sets if you are ready to open.\n"
	t += "3. Discard one card face up to end your turn.\n"
	t += "[b]Pickup rules[/b]\n"
	t += "• Only the latest discard can be taken, and only by the next player. If they draw from the pile instead, that discard is out of the game for good.\n"
	t += "• On the first turn, the first player may take the dealer's choice card, even if it is a joker.\n"
	t += "• You can't discard the card you just took from the discard pile.\n"
	t += "• A discarded joker can only be taken by the next player if they have opened and seen the Tiplu and no other player has opened.\n"
	t += "• If the draw pile runs out, every discard except the latest is shuffled and placed on top of the Tiplu as the new pile.\n\n"

	t += _h("Valid sets")
	t += "[table=3]"
	t += _row("[b]Set[/b]", "[b]Rule[/b]", "[b]Opens the game?[/b]")
	t += _row("Pure sequence", "3+ consecutive cards of one suit, no wildcards. Ace low (A-2-3) or high (Q-K-A), never K-A-2", "Yes")
	t += _row("Dirty sequence", "A sequence where wildcards fill the gaps", "No")
	t += _row("Tunnela", "3 identical cards, one from each deck (three Wild Jokers count too)", "Yes")
	t += _row("Triplet", "3 cards of one rank, all different suits", "No")
	t += _row("Dirty triplet", "2 cards of one rank in different suits + a wildcard", "No")
	t += _row("Dublee", "2 identical cards, no wildcards", "Yes, seven of them")
	t += "[/table]\n\n"

	t += _h("Opening: seeing the Tiplu")
	t += "• [b]Three sets:[/b] any mix of pure sequences and tunnelas. A tunnela shown at the start counts as one of the three.\n"
	t += "• [b]Seven dublees:[/b] seven pairs of identical cards.\n"
	t += "• Tunnelas must be shown right after the deal, before anyone draws. A tunnela shown later scores nothing.\n"
	t += "• Open [b]before drawing[/b] → cut straight away, then play your turn. Open [b]after drawing[/b] → lay your sets, discard, then cut.\n"
	t += "• The cut is blind: pick the left or right pile. That card is the Tiplu; it goes to the bottom of the draw pile. Only you see it — others see it when they open too.\n"
	t += "• Opening with dublees after showing a tunnela puts the tunnela back in your hand; it scores nothing.\n\n"

	t += _h("Wildcards after seeing the Tiplu")
	t += "Wild Joker, Tiplu, Jhiplu, Poplu, Alter and Ordinary Joker can stand in for any missing card in a sequence or triplet. A card keeps its own points when used as a wildcard. Wildcards never count for opening or for dublees.\n\n"

	t += _h("Finishing the game")
	t += "• [b]Sets:[/b] after seeing the Tiplu, make the rest of your hand into valid sets (wildcards allowed) and discard your last card.\n"
	t += "• [b]Dublees:[/b] after opening with seven, make an eighth dublee. The other cards can be anything. You may only take a discard if it completes a dublee.\n"
	t += "• You can finish in one turn: open before drawing, cut, draw, finish.\n\n"

	t += _h("Scoring")
	t += GameConfig.points_table_bbcode()
	t += "\n[b]Example (3 players):[/b] the winner has 5 card points, A has 20 and saw the Tiplu, B has 15 and did not (Normal mode). T = 40.\n"
	t += "• A pays the winner 40 + 3 − (3 × 20) = −17 → the winner pays A 17.\n"
	t += "• B pays the winner 40 + 10 − (3 × 15) = 5.\n"
	t += "• The winner finishes 12 points down.\n\n"

	t += _h("Game modes")
	t += "In every mode the winner still receives 3 from each opponent who saw the Tiplu and 10 from each who did not.\n"
	t += "• [b]Normal:[/b] the scoring above.\n"
	t += "• [b]Murder:[/b] players who never saw the Tiplu have their Maal disregarded.\n"
	t += "• [b]Kidnap:[/b] players who never saw the Tiplu lose their Maal to the winner.\n\n"

	t += "[color=#bbbbbb]Current table settings: %s[/color]\n" % GameConfig.settings_summary()
	return t


static func _row(a: String, b: String, c: String) -> String:
	return "[cell]%s     [/cell][cell]%s     [/cell][cell]%s[/cell]" % [a, b, c]
