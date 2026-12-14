#!/usr/bin/env bash
# Runs tests/phone_check.gd once per device (each needs its own window size).
# Usage: tools/phone_check.sh [godot-binary] [outdir]
set -u
GODOT="${1:-godot}"
OUT="${2:-build/phone_check}"
mkdir -p "$OUT"
SIZES=(667x375 852x393 932x430 1180x820 393x852)
status=0
for i in "${!SIZES[@]}"; do
  xvfb-run -a -s "-screen 0 1400x1000x24" "$GODOT" --rendering-driver opengl3 \
    --resolution "${SIZES[$i]}" -s res://tests/phone_check.gd -- "$OUT" "$i" \
    > "$OUT/log_$i.txt" 2>&1 || status=1
  cat "$OUT/phone_report_$i.txt" 2>/dev/null || { echo "device $i did not report"; tail -20 "$OUT/log_$i.txt"; status=1; }
done
exit $status
