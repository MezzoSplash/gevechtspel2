#!/usr/bin/env bash
# Two-process network check for #141: a dedicated server on a free port plus the client half that claims
# a position it could not have reached. The server must refuse it and correct the client.
#   tools/net_claim.sh
# run_checks.sh does not run this one: the runner has no server of its own, and a check that needs
# one is not a gate.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
source "$(dirname "$0")/net_port.sh"
PORT="$(net_free_port)"
LOG="$(mktemp "${TMPDIR:-/tmp}/net_claim_server.XXXXXX.log")"
KEEP="${TMPDIR:-/tmp}/net_claim_fail_server.log"
SRV=""
for _try in 1 2 3 4 5; do
	"$GODOT" --headless --path "$ROOT" -- --server --port "$PORT" --map quay --mode ffa --bots 0 > "$LOG" 2>&1 &
	SRV=$!
	for _i in $(seq 1 60); do
		grep -q "Server started on port" "$LOG" && break
		grep -q "Could not host on port" "$LOG" && break
		sleep 0.5
	done
	grep -q "Server started on port" "$LOG" && break
	kill "$SRV" 2>/dev/null
	wait "$SRV" 2>/dev/null
	SRV=""
	PORT="$(net_free_port)"
	echo "port busy, retry $_try on $PORT" >&2
	sleep 2
done
trap 'kill "$SRV" 2>/dev/null; [[ "${rc:-0}" -ne 0 ]] && cp "$LOG" "$KEEP" 2>/dev/null; rm -f "$LOG"' EXIT
if ! grep -q "Server started on port" "$LOG"; then
	echo "server did not start; see $LOG" >&2
	exit 2
fi
OUT="$(mktemp)"
"$GODOT" --headless --path "$ROOT" res://tools/check_net_claim.tscn -- "port=$PORT" 2>&1 | tee "$OUT"
rc=${PIPESTATUS[0]}
sleep 0.5 # the server writes its last lines after the client leaves
if grep -qE "SCRIPT ERROR" "$LOG"; then
	echo "FAIL script error on the server"; grep -E "SCRIPT ERROR" "$LOG" | head -3; rc=1
fi
client=$(sed -n 's/^CORRECTIONS total=\([0-9]*\).*/\1/p' "$OUT" | tail -1)
# Server count: every correction line carries its count — `first=1` for a first correction,
# `count=K` for a summary (window rollover or the flush at leave). Sum those.
server=$(grep " correction peer=" "$LOG" | sed -n 's/.*first=1.*/1/p; s/.*count=\([0-9]*\).*/\1/p' | awk '{s+=$1} END{print s+0}')
echo "corrections: client=$client server=$server"
if [[ -z "$client" ]]; then
	echo "FAIL the client did not report its correction count"; rc=1
elif [[ "$client" != "$server" ]]; then
	echo "FAIL client saw $client corrections, the server logged $server"
	rc=1
fi
rm -f "$OUT"
if [[ $rc -eq 0 ]]; then
	echo "NET CLAIM NET CHECK: OK"
else
	echo "NET CLAIM NET CHECK: FAILED"
	cp "$LOG" "$KEEP" 2>/dev/null && echo "server log kept at $KEEP"
fi
exit $rc
