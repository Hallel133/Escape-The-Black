#!/bin/bash
# The co-op test: starts a host and a client game on this machine (headless),
# lets them play through tests/net_test.gd together and checks both.
#   GODOT=/path/to/godot tools/run_net_test.sh
GODOT=${GODOT:-godot}
cd "$(dirname "$0")/.." || exit 1
LOG=$(mktemp -d); echo "logs: $LOG"
"$GODOT" --headless --path . res://tests/net_test.tscn -- host > "$LOG/host.log" 2>&1 &
HOST=$!
for _ in $(seq 1 300); do grep -q "^PORT" "$LOG/host.log" && break; sleep 1; done
PORT=$(grep "^PORT" "$LOG/host.log" | awk '{print $2}')
if [ -z "$PORT" ]; then echo "host didn't start"; cat "$LOG/host.log"; kill $HOST; exit 1; fi
"$GODOT" --headless --path . res://tests/net_test.tscn -- client "$PORT" > "$LOG/client.log" 2>&1
CLIENT=$?
wait $HOST
HOSTRC=$?
grep -h "  ok \|  FAIL\|^PASS\|^FAIL\|SCRIPT ERROR" "$LOG/host.log" "$LOG/client.log"
echo "logs: $LOG"
if [ $CLIENT -eq 0 ] && [ $HOSTRC -eq 0 ]; then echo "NET TEST PASS"; exit 0; fi
echo "NET TEST FAIL (host $HOSTRC, client $CLIENT)"
exit 1
