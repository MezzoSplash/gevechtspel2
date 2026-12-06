#!/usr/bin/env bash
# #457 stap 2, twee processen: een dedicated server op 7799 met GSP_IP_LIMIT_TEST_PUBLIC=1 (loopback
# telt dan als één publiek adres, want LAN/tailnet wordt per productbeleid nooit begrensd), en veertien
# echte clients na elkaar. Ze komen binnen tot NetGuard.MAX_ATTEMPTS binnen een minuut; daarna hoort de
# server te weigeren en moet er een reject met "te veel pogingen" in server.log staan.
# Verwacht in server.log: join, leave, en een reject met "te veel pogingen".
#   tools/net_ip_limit.sh
# Zoals de andere net_*-scripts staat dit niet in run_checks: het heeft zijn eigen server nodig.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif [[ -x /workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 ]]; then GODOT=/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
ATTEMPTS="${IP_LIMIT_ATTEMPTS:-14}"
DIR="$(mktemp -d)"
LOG="$DIR/server.log"
trap 'kill "$SRV" 2>/dev/null; rm -rf "$DIR"' EXIT
XDG_DATA_HOME="$DIR/srv" GSP_IP_LIMIT_TEST_PUBLIC=1 "$GODOT" --headless --path "$ROOT" -- --server --port 7799 --map quay --mode tdm --bots 0 > "$LOG" 2>&1 &
SRV=$!
for _i in $(seq 1 60); do
	grep -q "Server started on port" "$LOG" && break
	sleep 0.5
done
if ! grep -q "Server started on port" "$LOG"; then
	echo "server did not start; see $LOG" >&2
	cat "$LOG" >&2
	exit 2
fi

fail=0
joined=0
refused=0
for n in $(seq 1 "$ATTEMPTS"); do
	echo "--- client $n ---"
	"$GODOT" --headless --path "$ROOT" res://tools/net_ip_limit_client.tscn
	rc=$?
	if [[ $rc -eq 0 ]]; then joined=$((joined + 1))
	elif [[ $rc -eq 3 ]]; then refused=$((refused + 1)); echo "  (geweigerd, zoals bedoeld)"
	else echo "  FAIL client $n stopte met $rc"; fail=1; fi
	sleep 0.5
done
sleep 1

echo "--- server.log ---"
joins=$(grep -c " join peer=" "$LOG")
leaves=$(grep -c " leave peer=" "$LOG")
rejects=$(grep -c " reject peer=" "$LOG")
reason=$(grep -m1 " reject peer=" "$LOG" | sed -n 's/.*reason=//p')
echo "joined=$joined refused=$refused joins=$joins leaves=$leaves rejects=$rejects"
[[ -n "$reason" ]] && echo "eerste weigering: $reason"
[[ "$joined" -ge 1 ]] || { echo "FAIL geen enkele client kwam binnen"; fail=1; }
[[ "$refused" -ge 1 ]] || { echo "FAIL geen enkele client werd geweigerd"; fail=1; }
[[ "$joins" -ge 2 ]] || { echo "FAIL te weinig joins in server.log"; fail=1; }
[[ "$leaves" -ge 1 ]] || { echo "FAIL geen leave in server.log"; fail=1; }
[[ "$reason" == *"pogingen"* ]] || { echo "FAIL reject zonder 'te veel pogingen': '$reason'"; fail=1; }
if grep -qE "SCRIPT ERROR|ERROR:" "$LOG"; then
	echo "FAIL fout in server.log"; grep -E "SCRIPT ERROR|ERROR:" "$LOG" | head -3; fail=1
fi
[[ $fail -eq 0 ]] && echo "IP LIMIT NET CHECK: OK" || echo "IP LIMIT NET CHECK: FAILED"
exit $fail
