#!/usr/bin/env bash
# Menu state diff (#317): run tools/check_menu_state.tscn in this checkout and in another one, and
# compare the two dumps byte for byte. Equal files mean the move changed nothing the match flow or
# the player sees: every selected value, the row visibilities, the chip states and the map blurb.
# The probe scene is copied into the other checkout for the run and removed again afterwards.
# Usage: tools/menu_state.sh <other-root>   [env: GODOT=...]
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
OTHER="${1:-}"
if [[ -z "$OTHER" ]]; then
	echo "usage: tools/menu_state.sh <other-root>" >&2
	exit 2
fi
OTHER="$(cd "$OTHER" && pwd)"
if [[ -n "${GODOT:-}" ]]; then :
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi

copied=0
for f in tools/check_menu_state.gd tools/check_menu_state.tscn; do
	if [[ ! -e "$OTHER/$f" ]]; then
		cp "$HERE/$f" "$OTHER/$f"
		copied=1
	fi
done
cleanup() {
	if [[ "$copied" == 1 ]]; then
		rm -f "$OTHER/tools/check_menu_state.gd" "$OTHER/tools/check_menu_state.tscn" "$OTHER/tools/check_menu_state.gd.uid"
	fi
}
trap cleanup EXIT

tmp="$(mktemp -d)"
fail=0
run() { # $1 root, $2 out
	local data
	data="$(mktemp -d)"
	XDG_DATA_HOME="$data" "$GODOT" --headless --path "$1" res://tools/check_menu_state.tscn -- "out=$2"
	local rc=$?
	rm -rf "$data"
	return $rc
}
run "$HERE" "$tmp/a.csv" || { echo "probe failed in $HERE" >&2; fail=1; }
run "$OTHER" "$tmp/b.csv" || { echo "probe failed in $OTHER" >&2; fail=1; }
if [[ $fail == 0 ]]; then
	if diff -q "$tmp/a.csv" "$tmp/b.csv" >/dev/null; then
		echo "MENU STATE OK: $(wc -l < "$tmp/a.csv") rows identical"
	else
		echo "MENU STATE DIFFERS ($HERE vs $OTHER):" >&2
		diff "$tmp/a.csv" "$tmp/b.csv" | head -20 >&2
		fail=1
	fi
fi
rm -rf "$tmp"
exit $fail
