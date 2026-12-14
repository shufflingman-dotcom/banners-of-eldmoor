#!/usr/bin/env bash
# Converts Ollie's cutscene videos (art_src/video/*.mp4) to Ogg Theora, the
# format Godot plays on every platform, the iPhone web build included.
# 960x540 at Theora quality 5 keeps a 5 s clip under 2 MB.
set -eu
cd "$(dirname "$0")/../.."
mkdir -p assets/video
for src in art_src/video/*.mp4; do
  out="assets/video/$(basename "${src%.mp4}").ogv"
  ffmpeg -loglevel error -y -i "$src" -vf scale=960:540 -c:v libtheora -q:v 5 \
    -c:a libvorbis -q:a 3 -ac 1 "$out"
  ls -la "$out"
done
