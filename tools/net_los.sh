#!/usr/bin/env bash
# Two-process network check for the LOS chain (#384): a dedicated server that charges every human
# with the LOS streak and keeps its bots still around the client (net_los_server), plus the client half
# that flies at a bot and bashes twice.
#   tools/net_los.sh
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
PORT="${PORT:-$(net_free_port)}"
LOG="$(mktemp "${TMPDIR:-/tmp}/net_los_server.XXXXXX.log")"
CLI="$(mktemp "${TMPDIR:-/tmp}/net_los_client.XXXXXX.log")"
: > "$LOG"
# Its own user:// for both halves: the player's saved streaks, classes and settings must not decide the
# result, and a test must not overwrite them.
DATA="$(mktemp -d)"
XDG_DATA_HOME="$DATA/srv" "$GODOT" --headless --path "$ROOT" res://tools/net_los_server.tscn -- --server --master-server none --port "$PORT" --map quay --mode ffa --bots 4 \
	--bot-difficulty easy --test-los --time 10 > "$LOG" 2>&1 &
SRV=$!
trap 'kill "$SRV" 2>/dev/null; wait "$SRV" 2>/dev/null; rm -rf "$LOG" "$CLI" "$DATA"' EXIT
for _i in $(seq 1 60); do
	grep -q "Server started on port" "$LOG" && break
	sleep 0.5
done
if ! grep -q "Server started on port" "$LOG"; then
	echo "server did not start; see $LOG" >&2
	exit 2
fi
XDG_DATA_HOME="$DATA/cli" timeout 420 "$GODOT" --headless --path "$ROOT" res://tools/check_net_los.tscn -- "port=$PORT" 2>&1 | tee "$CLI"
RC=${PIPESTATUS[0]}
# The body has to come along on both machines, to the same spot, without the claim check refusing it.
echo "server half:"
grep -E "PASS|FAIL|LOS BODY" "$LOG"
if grep -q "  FAIL" "$LOG"; then RC=1; fi
if paste <(grep "^LOS BODY" "$LOG") <(grep "^LOS BODY" "$CLI") | awk '
	{ n++; if (NF != 12 || $3 != $9 || ($4-$10)^2 + ($5-$11)^2 + ($6-$12)^2 > 0.25) bad = 1 } END { exit (bad || n < 2) }'
then echo "  PASS the body landed on the same spot on the server and the client"
else echo "  FAIL server and client disagree on where the body landed"; RC=1; fi
exit $RC
