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

## Play with Friends (browser, phone, or app)

### Build everything
```
tools/build_all.sh
```
Creates `build/web/` (browser version), `build/Marriage-Android.apk`,
`build/Marriage-Mac.zip` and `build/Marriage-Windows.zip`.

### Open a table for friends anywhere (no installs for them)
One-time setup on the hosting Mac: `brew install cloudflared` (free, no account).
```
tools/host_online.sh
```
It starts the game server and the browser version on this Mac, creates two
free temporary `trycloudflare.com` links, and prints the one to send:

    https://<something>.trycloudflare.com/?server=<something-else>.trycloudflare.com

Friends open it in any browser — iPhone, Android or computer — type a name and
press **Join table**. The first to join is the **table leader** (picks seats and
settings, presses Start). Empty seats are CPUs; if someone drops, a CPU takes
over. Keep the terminal open while playing; Ctrl+C closes the table. The links
change every time you run the script.

> Browsers only run the game from an `https` address, which is why the tunnel
> is needed for browser players.

### Permanent table: Render server + itch.io page (free)
A fixed link that works any time — your Mac doesn't need to be on.

**1. Deploy the server on Render** (free plan)
1. Merge this work into `main` and push.
2. Sign up at [render.com](https://render.com) with your GitHub account.
3. Dashboard → **New → Blueprint** → choose this repository. Render reads
   `render.yaml` and builds the `Dockerfile` (headless Godot server).
4. When it's live you get an address like `marriage-server-xxxx.onrender.com`.

Opening the server address in a browser shows a small landing page with a
**Play now** button (it links to the itch.io page — change `PLAY_URL` in
`server/front.py` or set it as an environment variable on Render). Game
connections go straight through to the Godot server behind it; `/health`
answers `ok` for Render's health check.

Free plan: the server sleeps after ~15 minutes with nobody playing. The next
player sees "Waking the server up…" for up to a minute — the game keeps
retrying on its own.

**2. Point the game at it**
In `scripts/core/GameConfig.gd` set:
```
const DEFAULT_SERVER := "marriage-server-xxxx.onrender.com"
```
Then run `tools/build_all.sh` (the apps now join that server by default too).

**3. Put the page on itch.io**
1. Run `tools/package_itch.sh` → `build/Marriage-itch.zip`.
2. On [itch.io](https://itch.io): **Upload new project** → Kind of project:
   **HTML** → upload the zip → tick **This file will be played in the browser**.
3. Embed options: viewport **1280 × 720**, tick **Mobile friendly**
   (orientation: landscape), **Fullscreen button**. Leave
   *SharedArrayBuffer support* off (not needed).
4. Save — your link is `https://<you>.itch.io/<game>`. Share that.

**Updating itch.io in one command (butler)**
After installing [butler](https://itch.io/docs/butler/installing.html) and running
`butler login` once:
```
tools/publish_itch.sh          # rebuild + upload the browser version
tools/publish_itch.sh --all    # also upload the Android / Mac / Windows apps
```
It uploads to `duplicate-6919/marriage-card-game` (change with `ITCH_TARGET=`).

**Tables (rooms):** many groups can play at once. In Play Online, leave the
code empty and press **Start a new table** to get a 4-letter code (e.g. `K7QM`),
then **Copy invite** and send it. Friends type the code and press **Join table**.
Each table has its own players, settings, game and CPUs, and closes itself when
everyone leaves (up to 60 tables per server).

**Quick Play (open tables):** press **Quick Play** to be seated with other
people online. Open tables have fixed settings (Murder mode, points only — the
money rate is always 0), 5 seats, and start on their own: 30 s after the first
player sits down, or 4 s after the table fills. Empty seats get CPUs. If the
game waits on one person for 75 s, a CPU replaces them. The next game starts
25 s after each score sheet; new players can join in between.
Open tables have **quick chat**: preset messages only (no free typing with
strangers), at most one every 2.5 s per player, with a Mute switch.

**Voice chat (friend tables, browser version):** each player chooses on the
table page whether to turn voice on; the browser then asks for microphone
permission. Audio goes directly between players' browsers (WebRTC); the server
only passes the short connection messages between players at the same table who
turned voice on. Not available at open tables or in the Android/Mac/Windows apps.
If some players can't connect (strict mobile networks), add a TURN relay server
to `ICE_SERVERS` in `scripts/network/VoiceChat.gd`.

**Game log:** finished online games are saved on each player's device
(History on the main menu) and deleted after 30 days.

### Same Wi-Fi with the apps (no tunnel needed)
Install the Android APK (allow "install unknown apps") or the Mac/Windows app.
One person presses **Host a table**; the others join with the address shown in
the host's lobby, e.g. `192.168.1.20`. Browsers can't host.

### How online play works
The server (or hosting app) runs the real game and is the referee: players only
send their moves, it checks every rule, and sends each player only what they
are allowed to see — nobody can peek at other hands. Online play uses
WebSockets, so the same game works in browsers, on Android and on desktop.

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
