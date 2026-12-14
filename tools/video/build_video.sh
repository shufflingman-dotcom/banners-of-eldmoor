#!/usr/bin/env bash
# Converts Ollie's cutscene videos (art_src/video/*.mp4) to Ogg Theora, the
# format Godot plays on every platform, the iPhone web build included.
# 960x540 at Theora quality 5 (2-6 MB per 5 s clip; lower bitrates smear
# Ollie's painted detail badly). Existing .ogv files are kept unless FORCE=1.
set -eu
cd "$(dirname "$0")/../.."
mkdir -p assets/video
for src in art_src/video/*.mp4; do
  out="assets/video/$(basename "${src%.mp4}").ogv"
  if [ -f "$out" ] && [ "${FORCE:-0}" != 1 ]; then continue; fi
  ffmpeg -loglevel error -y -i "$src" -vf scale=960:540 -c:v libtheora -q:v 5 \
    -c:a libvorbis -q:a 3 -ac 1 "$out"
  ls -la "$out"
done
