#!/usr/bin/env bash
# Installs the GodotSteam GDExtension into addons/godotsteam so desktop builds
# can talk to Steam (achievements, cloud saves). Only needed for Steam builds:
# the web, iPhone and plain desktop builds run without it.
#
# Do NOT commit addons/godotsteam: it is in .gitignore, CI installs it fresh.
#
# Usage: tools/steam/install_godotsteam.sh [zip-url]
#   default: the GodotSteam GDExtension build for Godot 4.4 and newer from the
#   Godot Asset Library (asset 2445). The project is on Godot 4.8. The older
#   4.1-4.3 line is asset 3866: GODOTSTEAM_ASSET=3866 tools/steam/install_godotsteam.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
ASSET="${GODOTSTEAM_ASSET:-2445}"
URL="${1:-}"
if [ -z "$URL" ]; then
  URL=$(curl -fsSL "https://godotengine.org/asset-library/api/asset/${ASSET}" \
    | python3 -c 'import json,sys; print(json.load(sys.stdin)["download_url"])')
fi
echo "Downloading GodotSteam from $URL"
TMP=$(mktemp -d)
curl -fsSL "$URL" -o "$TMP/godotsteam.zip"
unzip -q "$TMP/godotsteam.zip" -d "$TMP/x"
SRC=$(find "$TMP/x" -type d -path "*addons/godotsteam" | head -1)
if [ -z "$SRC" ]; then
  echo "Could not find addons/godotsteam inside the download" >&2
  exit 1
fi
rm -rf addons/godotsteam
mkdir -p addons
cp -r "$SRC" addons/godotsteam
rm -rf "$TMP"
echo "Installed addons/godotsteam:"
ls addons/godotsteam
