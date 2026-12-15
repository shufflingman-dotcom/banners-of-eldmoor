#!/usr/bin/env bash
# Converts Ollie's cutscene videos (art_src/video/*.mp4) to Ogg Theora, the
# format Godot plays on every platform, the iPhone web build included.
# 960x540 at Theora quality 5 (2-6 MB per 5 s clip; lower bitrates smear
# Ollie's painted detail badly). Existing .ogv files are kept unless FORCE=1.
#
# The 20 second battle scene is the title screen's background instead: it plays
# smaller (854x480), silent and behind a vignette, so 2000 kbit/s keeps it near 5 MB.
set -eu
cd "$(dirname "$0")/../.."
mkdir -p assets/video
for src in art_src/video/*.mp4; do
  name="$(basename "${src%.mp4}")"
  if [ "$name" = battle_scene_20s ]; then
    out=assets/video/title_loop.ogv
    if [ -f "$out" ] && [ "${FORCE:-0}" != 1 ]; then continue; fi
    ffmpeg -loglevel error -y -i "$src" -an -vf scale=854:480 -c:v libtheora -b:v 2000k "$out"
    ls -la "$out"
    continue
  fi
  out="assets/video/$name.ogv"
  if [ -f "$out" ] && [ "${FORCE:-0}" != 1 ]; then continue; fi
  ffmpeg -loglevel error -y -i "$src" -vf scale=960:540 -c:v libtheora -q:v 5 \
    -c:a libvorbis -q:a 3 -ac 1 "$out"
  ls -la "$out"
done
