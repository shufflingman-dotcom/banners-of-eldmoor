#!/usr/bin/env bash
# Writes data/build_info.json (build number = commit count, short commit, UTC date)
# for the version line in the game. CI runs this before exporting; needs full history
# (actions/checkout with fetch-depth: 0).
set -eu
cd "$(dirname "$0")/.."
build=$(git rev-list --count HEAD)
commit=$(git rev-parse --short HEAD)
date=$(date -u +"%-d %b %H:%M")
printf '{"build": "%s", "commit": "%s", "date": "%s"}\n' "$build" "$commit" "$date" > data/build_info.json
cat data/build_info.json
