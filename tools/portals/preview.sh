#!/bin/bash
# Films the portals' preview video (17 s, silent) from the game itself:
#   GODOT=godot tools/portals/preview.sh <project dir> <out.mp4> <width> <height> [every nth frame]
# <project dir>: a STAGE copy made by build.sh, so the picture has the portal
# builds' content. Four scenes are drawn at a time, on the CPU.
set -e
cd "$(dirname "$0")/../.."
P=$1 OUT=$2 W=$3 H=$4 N=${5:-1}
SCENES=${SCENES:-"storm jungle sewer chase flare boat aliens scare"}
T=${OUT%.mp4}_frames
rm -rf "$T"; mkdir -p "$T" "$P/tests"
cp tests/preview_shots.gd tests/preview_shots.tscn "$P/tests/"
export P T W H N
printf '%s\n' $SCENES | LP_NUM_THREADS=1 xargs -P4 -I{} sh -c '
  xvfb-run -a -s "-screen 0 2000x1700x24" "$GODOT" --rendering-method gl_compatibility --fixed-fps 30 --path "$P" \
    res://tests/preview_shots.tscn -- "$T" {} "$W" "$H" "$N" > "$T/{}.log" 2>&1; echo "{} $(ls "$T/{}" | wc -l)"'
for s in $SCENES; do for f in "$T/$s"/*.jpg; do echo "file '$(realpath "$f")'"; done; done > "$T/list.txt"
# A little brighter: previews are small, and the game is a dark one.
ffmpeg -y -loglevel error -r $((30 / N)) -f concat -safe 0 -i "$T/list.txt" -vf "eq=gamma=1.3:saturation=1.1,format=yuv420p" \
  -r 30 -c:v libx264 -preset slow -crf 17 -maxrate 18M -bufsize 36M -movflags +faststart "$OUT"
ls -l "$OUT"
