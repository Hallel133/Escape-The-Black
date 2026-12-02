#!/bin/bash
# Browser co-op test: exports the web build, starts a local signaling server
# (tools/signaling/server.py) and runs two Chromium sessions that host and
# join a room over WebRTC (tools/web/coop_test.js; needs node + playwright).
#   GODOT=/path/to/godot tools/run_web_coop_test.sh
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.." || exit 1
OUT=$(mktemp -d)
mkdir -p "$OUT/web"
"$GODOT" --headless --path . --export-release "Web" "$OUT/web/index.html" >/dev/null 2>&1
python3 tools/signaling/server.py --port 9000 > "$OUT/signaling.log" 2>&1 &
SIG=$!
(cd "$OUT/web" && python3 -m http.server 8771 >/dev/null 2>&1) &
WEB=$!
sleep 2
NODE_PATH=$(npm root -g) node tools/web/coop_test.js 8771 ws://127.0.0.1:9000/peerjs "$OUT" | tee "$OUT/result.log"
kill $SIG $WEB 2>/dev/null
if grep -q "caveman snapshot" "$OUT/result.log" && [ "$(grep -c 'partner pose' "$OUT/result.log")" -ge 2 ]; then
  echo "WEB COOP PASS"; exit 0
fi
echo "WEB COOP FAIL (see $OUT)"; exit 1
