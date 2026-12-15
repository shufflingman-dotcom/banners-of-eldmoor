# Credits

## Music and sound effects
All music and sound effects in `assets/audio/` are original to Banners of Eldmoor. They were composed and
synthesised from scratch by `tools/audio/make_audio.py` (sine waves and noise, no samples, no third-party
recordings), so there is nothing to license from anyone else. They are covered by the same terms as the rest
of this project.

| File | What it is |
|---|---|
| `music/realm_theme.ogg` | "The Realm of Eldmoor": calm D dorian theme for the title, setup and map (flute, lute, strings, frame drum). 48 s seamless loop. |
| `music/battle_theme.ogg` | "Steel and Banners": driving D minor battle theme (war drums, galloping low strings, horns). 44 s seamless loop. |
| `sfx/click.ogg` | Button press |
| `sfx/select.ogg` | Selecting a province, previewing the effects volume |
| `sfx/coins.ogg` | Selling goods |
| `sfx/hire.ogg` | Hiring troops |
| `sfx/build.ogg` | Building or upgrading a castle |
| `sfx/march.ogg` | Sending an army to march or attack |
| `sfx/clash.ogg` | Each battle round |
| `sfx/victory.ogg` | Winning a battle or the game |
| `sfx/defeat.ogg` | Losing a battle or the game |
| `sfx/turn.ogg` | Horn call at the start of your season |
| `sfx/error.ogg` | Spare "not allowed" knock for future use |

To change a sound, edit `tools/audio/make_audio.py` and run `python3 tools/audio/make_audio.py` from the repo
root (needs numpy and ffmpeg with libvorbis). If you swap in sounds from elsewhere, use CC0 or another licence
that allows commercial use on Steam and the App Store, and list them here.

## Engine
Made with [Godot Engine](https://godotengine.org) (MIT licence).

## Title screen
The title menu art in `assets/ui/title/` (world map, parchment panel, wooden buttons) and the painted Men
standard come from Ollie's "Banners of Eldmoor" title menu kit. The title lettering is set in
[Gelasio](https://github.com/google/fonts/tree/main/ofl/gelasio) (SIL Open Font Licence, see
`assets/fonts/GELASIO_OFL.txt`).

## Symbols and cutscene
`assets/fonts/EldmoorSymbols.ttf` is a small subset (★ ☆ ⚔ ➜ ♛ ✓ ❄ ✦ ...) of DejaVu Sans, free licence in
`assets/fonts/DEJAVU_LICENSE.txt`. The Dark Elves victory cutscene (`assets/video/dark_elves_victory.ogv`,
source `art_src/video/`) is Ollie's own video, converted by `tools/video/build_video.sh`.
