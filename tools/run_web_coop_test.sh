#!/bin/bash
# Browser co-op test: exports the web build, starts a local signaling server
# (tools/signaling/server.py) and runs Chromium sessions that host and
# join a room over WebRTC (tools/web/coop_test.js; needs node + playwright).
#   GODOT=/path/to/godot tools/run_web_coop_test.sh [players: 2 (default) to 4]
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.." || exit 1
OUT=$(mktemp -d)
N=${1:-2}
mkdir -p "$OUT/web"
"$GODOT" --headless --path . --export-release "Web" "$OUT/web/index.html" >/dev/null 2>&1
python3 tools/signaling/server.py --port 9000 > "$OUT/signaling.log" 2>&1 &
SIG=$!
(cd "$OUT/web" && python3 -m http.server 8771 >/dev/null 2>&1) &
WEB=$!
sleep 2
NODE_PATH=$(npm root -g) node tools/web/coop_test.js 8771 ws://127.0.0.1:9000/peerjs "$OUT" "$N" | tee "$OUT/result.log"
kill $SIG $WEB 2>/dev/null
if [ "$(grep -c "caveman snapshot 1$" "$OUT/result.log")" -eq $((N - 1)) ] && [ "$(grep -c 'partner pose 1 ' "$OUT/result.log")" -eq "$N" ]; then
  echo "WEB COOP PASS"; exit 0
fi
echo "WEB COOP FAIL (see $OUT)"; exit 1
