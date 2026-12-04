# Marriage Card Game — Godot 4
> The classic Nepali card game. Built with Godot 4, GDScript, ENet multiplayer.

---

## Quick Start

### 1. Install Godot 4
Download **Godot 4.2+** (Standard version, NOT .NET unless you want C#):
→ https://godotengine.org/download

No installer needed. Extract and run the executable.

### 2. Open the project
- Launch Godot
- Click **Import** → navigate to this folder → select `project.godot`
- Hit **Import & Edit**

### 3. Run the game
Press **F5** or the Play button. The game starts from `MainMenu.tscn`.

---

## Project Structure

```
marriage_card_game/
├── project.godot               ← Godot project config + autoloads
│
├── scripts/
│   ├── core/
│   │   ├── GameState.gd        ← Autoload: all game logic & state
│   │   ├── CardManager.gd      ← Autoload: deck building + meld validation
│   │   ├── CardData.gd         ← Resource: one card's data
│   │   ├── PlayerData.gd       ← Resource: one player's state
│   │   ├── MeldData.gd         ← Resource: a validated meld group
│   │   ├── Card.gd             ← Visual card node (draw, drag, flip)
│   │   ├── HandManager.gd      ← Manages player's hand layout
│   │   └── CPUPlayer.gd        ← AI opponent (Easy/Medium/Hard)
│   ├── ui/
│   │   ├── GameScene.gd        ← Main game scene controller
│   │   ├── MainMenu.gd         ← Main menu screen
│   │   └── AudioManager.gd     ← Autoload: SFX + music
│   └── network/
│       └── NetworkManager.gd   ← Autoload: ENet multiplayer
│
├── scenes/
│   ├── screens/
│   │   ├── MainMenu.tscn       ← Main menu (create in editor)
│   │   ├── GameScene.tscn      ← Main game table (create in editor)
│   │   ├── LobbyScreen.tscn    ← Online lobby
│   │   └── RulesScreen.tscn    ← How to play
│   └── components/
│       ├── Card.tscn           ← Visual card component
│       └── MeldGroup.tscn      ← Visual meld display
│
├── assets/
│   ├── cards/                  ← Card textures (optional, we draw with code)
│   ├── fonts/                  ← .ttf fonts (grab from Google Fonts)
│   ├── sounds/                 ← .ogg sound files
│   └── shaders/                ← .gdshader files
│
└── resources/                  ← Saved .tres resource files
```

---

## Creating Scenes in Godot Editor

### Card.tscn
```
Node2D (Card.gd)
└── Area2D
    └── CollisionShape2D  (RectangleShape2D, 80×112)
```

### GameScene.tscn
```
Node2D (GameScene.gd)
├── Table (Node2D)
│   ├── DeckPile (Area2D)
│   │   └── CollisionShape2D
│   └── DiscardPile (Area2D)
│       ├── CollisionShape2D
│       └── TopCard (Node2D)
├── PlayerHand (HandManager.gd)
└── UI (CanvasLayer)
    ├── TurnLabel (Label)
    ├── ScoreLabel (Label)
    ├── StatusLabel (Label)
    ├── PhaseLabel (Label)
    ├── DeckCount (Label)
    ├── MeldsPanel (PanelContainer)
    │   └── MeldsContainer (HBoxContainer)
    └── ActionBar (HBoxContainer)
        ├── BtnLayMeld (Button)
        ├── BtnDiscard (Button)
        └── BtnHint (Button)
```

### MainMenu.tscn
```
Control (MainMenu.gd)
├── VBox (VBoxContainer)
│   ├── TitleLabel (Label) — "Marriage"
│   ├── BtnPlay2P (Button) — "2 Players"
│   ├── BtnPlay3P (Button) — "3 Players"
│   ├── BtnPlay4P (Button) — "4 Players"
│   ├── DifficultyOption (OptionButton) — Easy/Medium/Hard
│   ├── BtnOnline (Button) — "Play Online"
│   └── BtnRules (Button) — "How to Play"
└── VersionLabel (Label)
```

---

## Game Rules

The full rules and points table are in the game (main menu → **📜 Rules**), and
the controls are explained under **🎮 How to Play**. Every point value and
option lives in one file: `scripts/core/GameConfig.gd` — change a number there
and the Rules page, the in-game Points window and the scoring all update.

Table settings (main menu for offline, lobby for online):
- **Game mode** — Normal (unseen Maal counts), Murder (unseen Maal disregarded,
  default), Kidnap (unseen Maal goes to the winner)
- **Money per point**, **CPU difficulty**

---

## Online Play (with friends)

1. Main menu → **🌐 Play Online**.
2. One person presses **Host a game**. The lobby shows their IP address.
3. Everyone else types that IP and presses **Join**.
4. The host chooses seats (2–5) and settings, then presses **Start Game**.
   Empty seats are played by CPUs; if someone disconnects, a CPU takes over.

- **Same Wi-Fi:** use the local IP shown in the lobby (e.g. `192.168.1.20`).
- **Different houses:** easiest is for everyone to install the free
  [Tailscale](https://tailscale.com) app and use the host's `100.x.x.x` IP.
  Alternatively the host forwards **UDP port 7777** on their router.

The host's game is the referee: friends send their moves to the host, the host
checks every rule and sends each player only what they're allowed to see.

---

## Free Tools & Resources

| Tool | Purpose | Link |
|------|---------|------|
| Godot 4 | Game engine | godotengine.org |
| VS Code + godot-tools | IDE | marketplace.visualstudio.com |
| Inkscape | Vector art | inkscape.org |
| Aseprite (compile from source) | Pixel art | github.com/aseprite/aseprite |
| BFXR | Sound effects | sfxr.me |
| Audacity | Audio editing | audacityteam.org |
| itch.io | Publish & distribute | itch.io |
| Freesound.org | Free SFX | freesound.org |
| Google Fonts | Free fonts | fonts.google.com |

---

## Roadmap

- [x] Core card data model
- [x] 3-deck builder + shuffle
- [x] Full meld validation (Sequence, Dublee, Tunnala)
- [x] Visual Card node with drag/drop
- [x] Hand layout manager
- [x] CPU AI with 3 difficulty levels
- [x] ENet multiplayer skeleton
- [ ] Scene files (.tscn) — build in Godot editor
- [ ] Card textures / custom art
- [ ] Sound effects
- [ ] Lobby + room system
- [ ] Leaderboard (Supabase)
- [ ] Mobile export (Android/iOS)
- [ ] Web export (HTML5)
- [ ] Steam / itch.io release
