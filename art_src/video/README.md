# Video sources

Everything in art_src/ is kept out of every export (`.gdignore` plus the
`art_src/*` exclude filter in export_presets.cfg), so these files never add to
the web download size.

| File | What it is | Used in game? |
|---|---|---|
| `<race>_victory.mp4` | Victory cutscene sources for each race | baked versions only |
| `battle_scene_20s.mp4` | "The 20 sec battle scene": 20 s faction battle trailer, 1280x720 H.264 + AAC, from Ollie (2026-12-15) | Not yet. Ollie hasn't decided where to use it (title screen, trailer, store page...) |

If it goes into the game later, convert a smaller copy into assets/ rather
than pointing at this file, and check the web load size.
