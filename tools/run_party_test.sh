#!/bin/bash
# The four-player test: a host and three clients on this machine (headless)
# play through tests/party_test.gd together.
#   GODOT=/path/to/godot tools/run_party_test.sh
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.." || exit 1
LOG=$(mktemp -d); echo "logs: $LOG"
run() { "$GODOT" --headless --path . res://tests/party_test.tscn -- "$@"; }
run host > "$LOG/0.log" 2>&1 &
PIDS=($!)
for _ in $(seq 1 120); do grep -q "^PORT" "$LOG/0.log" && break; sleep 0.5; done
PORT=$(grep "^PORT" "$LOG/0.log" | awk '{print $2}')
if [ -z "$PORT" ]; then echo "host didn't start"; cat "$LOG/0.log"; kill "${PIDS[0]}"; exit 1; fi
for i in 1 2 3; do run client "$PORT" > "$LOG/$i.log" 2>&1 & PIDS+=($!); done
RC=0
for p in "${PIDS[@]}"; do wait "$p" || RC=1; done
grep -h "  ok \|  FAIL\|^PASS\|^FAIL\|SCRIPT ERROR" "$LOG"/*.log | awk '!seen[$0]++'
echo "logs: $LOG"
if [ $RC -eq 0 ]; then echo "PARTY TEST PASS"; else echo "PARTY TEST FAIL"; fi
exit $RC
