#!/usr/bin/env bash
# #457 stap 2, twee processen: een dedicated server op 7799 plus echte clients, in twee batches van
# gelijk startende processen. Batch 1 bewijst de gelijktijdige limiet (MAX_PER_IP), batch 2 de
# pogingenlimiet (MAX_ATTEMPTS) — beide redenen moeten in server.log staan.
#
# Waarom batches en een testvenster: veertien Godot-processen na elkaar starten duurt op een drukke
# machine langer dan WINDOW_S (60 s), en dan worden de twaalf pogingen nooit binnen het venster
# gehaald. Het script zet daarom GSP_IP_LIMIT_TEST_WINDOW ruim (alleen deze testserver; een echte
# server houdt WINDOW_S) en start de clients per batch tegelijk. GSP_IP_LIMIT_TEST_PUBLIC laat
# loopback als publiek adres tellen, want LAN en tailnet worden per productbeleid nooit begrensd.
#   tools/net_ip_limit.sh            (env: GODOT, IP_LIMIT_BATCH1=6, IP_LIMIT_BATCH2=8)
# Zoals de andere net_*-scripts staat dit niet in run_checks: het heeft zijn eigen server nodig.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif [[ -x /workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 ]]; then GODOT=/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
BATCH1="${IP_LIMIT_BATCH1:-6}"
BATCH2="${IP_LIMIT_BATCH2:-8}"
source "$(dirname "$0")/net_port.sh"
PORT="$(net_free_port)"
DIR="$(mktemp -d)"
LOG="$DIR/server.log"
trap 'kill "$SRV" 2>/dev/null; [[ $KEEP_DIR == 1 ]] || rm -rf "$DIR"' EXIT
KEEP_DIR=0 # bij een fout blijft de map staan met de logs
XDG_DATA_HOME="$DIR/srv" GSP_IP_LIMIT_TEST_PUBLIC=1 GSP_IP_LIMIT_TEST_WINDOW=600 \
	"$GODOT" --headless --path "$ROOT" -- --server --master-server none --port "$PORT" --map quay --mode tdm --bots 0 > "$LOG" 2>&1 &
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

joined=0
refused=0
failed=0

# Start `n` clients bijna tegelijk (0,2 s ertussen, zodat ze echt om dezelfde slots strijden) en tel
# de uitkomsten: 0 = binnen, 3 = door de server geweigerd, anders een testfout.
batch() { # n, label
	local n="$1" label="$2" i rc
	local pids=()
	for ((i = 0; i < n; i++)); do
		XDG_DATA_HOME="$DIR/cli-$label-$i" GSP_IP_LIMIT_HOLD="${IP_LIMIT_HOLD:-5}" "$GODOT" --headless --path "$ROOT" res://tools/net_ip_limit_client.tscn -- "port=$PORT" >"$DIR/client-$label-$i.log" 2>&1 &
		pids+=("$!")
		sleep 0.4
	done
	for pid in "${pids[@]}"; do
		wait "$pid"
		rc=$?
		if [[ $rc -eq 0 ]]; then joined=$((joined + 1))
		elif [[ $rc -eq 3 ]]; then refused=$((refused + 1))
		else echo "  FAIL client stopte met $rc (zie $DIR/client-$label-*.log)" >&2; failed=1; fi
	done
	echo "--- batch $label klaar: $n clients, totaal joined=$joined refused=$refused"
}

echo "--- batch 1: gelijktijdige limiet"
batch "$BATCH1" 1
sleep 1
echo "--- batch 2: pogingenlimiet"
batch "$BATCH2" 2
sleep 1

echo "--- server.log ---"
joins=$(grep -c " join peer=" "$LOG")
leaves=$(grep -c " leave peer=" "$LOG")
concurrent=$(grep -c "gelijktijdige" "$LOG")
flood=$(grep -c "te veel pogingen" "$LOG")
echo "joined=$joined refused=$refused joins=$joins leaves=$leaves gelijktijdige=$concurrent pogingen=$flood"
grep -m1 "gelijktijdige" "$LOG" | sed -n 's/.*reason=//p' | sed 's/^/eerste gelijktijdige weigering: /'
grep -m1 "te veel pogingen" "$LOG" | sed -n 's/.*reason=//p' | sed 's/^/eerste pogingen-weigering: /'
fail=$failed
[[ "$joined" -ge 1 ]] || { echo "FAIL geen enkele client kwam binnen"; fail=1; }
[[ "$refused" -ge 1 ]] || { echo "FAIL geen enkele client werd geweigerd"; fail=1; }
[[ "$joins" -ge 2 ]] || { echo "FAIL te weinig joins in server.log"; fail=1; }
[[ "$leaves" -ge 1 ]] || { echo "FAIL geen leave in server.log"; fail=1; }
[[ "$concurrent" -ge 1 ]] || { echo "FAIL geen weigering met reden 'gelijktijdige'"; fail=1; }
[[ "$flood" -ge 1 ]] || { echo "FAIL geen weigering met reden 'te veel pogingen'"; fail=1; }
if grep -qE "SCRIPT ERROR|ERROR:" "$LOG"; then
	echo "FAIL fout in server.log"; grep -E "SCRIPT ERROR|ERROR:" "$LOG" | head -3; fail=1
fi
[[ $fail -eq 0 ]] && echo "IP LIMIT NET CHECK: OK" || { echo "IP LIMIT NET CHECK: FAILED"; echo "logs: $DIR"; KEEP_DIR=1; }
exit $fail
