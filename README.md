# Banners of Eldmoor

An original fantasy conquest strategy game for Godot 4 (built and tested on 4.3; opens in newer 4.x).
Raise armies, sell your harvest, build castles, and conquer the 128 provinces of Eldmoor.

## Run it
1. Install Godot 4.3 or newer (standard build, not .NET): https://godotengine.org/download
2. Open Godot, click **Import**, choose this folder's `project.godot`.
3. Press **F5** (Play).

## How to play
- **Setup:** up to 6 lords. Each slot can be Human, Computer or Off, and picks a race:
  Men of the West, High Elves, Dark Elves, Goblin Hordes or Barbarian Clans. Each race has 5 unique units
  and its own strengths (see `scripts/data.gd`). Several humans = hot-seat on one device.
- **Map:** drag to pan, mouse wheel / pinch to zoom, tap a province to select it.
- **Your province card:** Sell (food, wood, stone, iron for gold), Hire (troops cost gold, some need iron,
  and they come from the population), Build (Palisade → Keep → Citadel), March (tap a glowing neighbour
  to move or attack; each army marches once per season).
- **Seasons:** each lord's turn is a season. Harvests are big in autumn and poor in winter. Every soldier eats;
  if your granaries run dry, troops desert.
- **Battles:** ranged units shoot first, then melee. Spears beat cavalry, cavalry beats archers, castles and
  rough terrain help defenders. You can fight round by round, auto-fight, or retreat.
- **Win:** destroy every rival, or rule two thirds of the realm (85 provinces).
- **Heroes:** every lord starts with a named hero of their race (15 in all, see `data/heroes.json`). A hero leads
  the army they stand with, gives it +5% per level plus a trait bonus (Warlord, Marksman, Horse Lord, Warden, Raider,
  Steward), gains renown and levels by winning, and can be slain or flee when their army loses. Summon up to 3 from the
  Heroes button; they appear at your capital. When marching, tap the hero button to choose whether they go along.
- **Random events:** each season a lord may be hit by plague, bandits, floods, a bitter winter, a bumper harvest,
  an iron strike, sellswords or a wandering champion (some let you choose). All defined in `data/events.json`.
- **Campaign: The Broken Crown:** five linked story chapters (`data/campaign.json`) with their own goals and deadlines.
  Ser Edric Vale and the heroes who join him keep their levels from chapter to chapter.

## Project layout
```
scenes/main.tscn          entry scene (everything else is built in code)
scripts/game.gd           autoload "Game": state, rules, turns, save/load
scripts/data.gd           ALL balance data: races, units, terrain, castles, prices
scripts/battle.gd         round-by-round battle resolver
scripts/ai.gd             computer lords
scripts/audio/sound.gd    autoload "Sound": music per screen, button clicks, effects, volume settings
scripts/map/              map view (pan/zoom/tap) and overlay (castles, banners, counts)
scripts/ui/               title, setup, HUD, battle screen, widgets, theme
shaders/map.gdshader      owner tint, borders and highlights from the province id map
assets/map/               terrain.png + province_ids.png (generated)
data/provinces.json       province names, terrain, neighbours (generated)
tools/mapgen/gen.py       regenerates the map (python3 + numpy, scipy, pillow)
assets/audio/             music and sound effects (generated, see CREDITS.md)
tools/audio/make_audio.py regenerates all music and sound effects (python3 + numpy, ffmpeg)
tests/sim.gd              headless smoke test: godot --headless -s res://tests/sim.gd
tests/content.gd          heroes / events / campaign test: godot --headless -s res://tests/content.gd
data/heroes.json          hero roster and traits
data/events.json          random events (weights, filters, effects, choices)
data/campaign.json        story chapters
scripts/heroes.gd, events.gd, campaign.gd   the rules for the above
tests/balance.gd          race win rates over many all-computer games:
                          godot --headless -s res://tests/balance.gd -- 100
```

## Balance and AI
- Armies are big: `Data.SCALE` (10) multiplies population, harvests, gold, castle costs and armies, so
  a lord fields thousands of men. Battles and balance don't depend on it.
- Computer lords war-game each attack before launching it, defend threatened borders, recruit troops that
  counter what their neighbours field, combine several armies against a strong target, and gang up on
  whoever is winning. Easy lords guess instead of war-gaming and never combine armies.
- After tuning, each race wins 15-23% of 160 five-lord computer games on Normal (an even split is 20%).

## Tutorial
A new player's first game opens a short guided first turn (select your castle, hire, march, end the turn).
Skip it any time; replay it from Menu → Show Tutorial.

## Play in a browser
Every push to `main` runs `.github/workflows/web.yml`, which smoke-tests the game, exports the **Web** preset and
publishes it to GitHub Pages (Settings → Pages → Source: GitHub Actions). It runs in desktop browsers and Safari on
iPhone; on iPhone use Share → Add to Home Screen for a full-screen, app-like version.

## Exporting
- **Steam (Windows/macOS/Linux):** Project → Export uses the presets in `export_presets.cfg`. Install export
  templates first (Editor → Manage Export Templates). Steam integration (achievements, overlay) can be added
  later with the GodotSteam plugin.
- **iPhone:** needs a Mac with Xcode and an Apple Developer account. Fill in your Team ID and a real bundle id
  in the iOS preset, export, then build/sign in Xcode. The UI is touch-first, landscape, and uses the Mobile renderer.

## Art and audio
The map is procedurally generated (tools/mapgen) and castles, villages and unit portraits are drawn in code.
Painted art lives in `art_src/` (ignored by Godot) and is baked into `assets/` by `python3 tools/art/build_art.py`
(needs `pip install cairosvg pillow`):

- `art_src/banners/anim/`: painted wind-loop sprite sheets (6x4 frames, 12 fps) for Goblins, Elves, Barbarians
  and Dark Elves. These play on the map and in menus. Men of the West wave `art_src/banners/men.svg` in code.
- `art_src/sidebar/`: the in-game sidebar kit, recoloured per race (panel, buttons, crest).

Music and sound effects are original and generated by `tools/audio/make_audio.py` (see `CREDITS.md`). Music
follows the screen automatically (realm theme on the map, battle theme in battles) and every button clicks.
For a new event sound, drop `name.ogg` into `assets/audio/sfx/` and call `Sound.play("name")`.
Players set music and effects volume, or mute everything, from **Sound** on the title screen or the in-game
**Menu**; the choice is saved in `user://settings.cfg`. In browsers, sound starts after the first tap or click
(a browser rule).

## Store builds

Settings menu, achievements, Steam support, phone layout checks and desktop/iOS builds: see [docs/STORE_PREP.md](docs/STORE_PREP.md).
