# Video sources

Everything in art_src/ is kept out of every export (`.gdignore` plus the
`art_src/*` exclude filter in export_presets.cfg), so these files never add to
the web download size.

| File | What it is | Used in game? |
|---|---|---|
| `<race>_victory.mp4` | Victory cutscene sources for each race | baked versions only |
| `castle_captured.mp4` | 5 s film: the player storms a castle (castle province captured) | yes, assets/video/castle_captured.ogv |
| `defeat.mp4` | 5 s film: the player's attack fails, or the player loses the game (before the end screen) | yes, assets/video/defeat.ogv |
| `campaign_intro.mp4` | 8 s intro for "The Broken Crown", before chapter I's briefing | yes, assets/video/campaign_intro.ogv |
| `battle_scene_20s.mp4` | "The 20 sec battle scene": 20 s faction battle trailer, 1280x720 H.264 + AAC, from Ollie (2026-12-15) | Not yet. Ollie hasn't decided where to use it (title screen, trailer, store page...) |

If it goes into the game later, convert a smaller copy into assets/ rather
than pointing at this file, and check the web load size.
