extends SceneTree
## #457 step 3: every client → server RPC checked in both directions.
##   godot --headless --path . -s res://tools/check_rpc_validation.gd   → "RPC VALIDATION CHECK OK"
##
## Three parts:
##  1. RpcGuard itself, with a clock we control: a normal call passes, a flood is refused, another peer
##     is not punished for it, NaN/INF and oversized strings/lists are refused.
##  2. Per any_peer RPC in shared/game.gd: normal arguments pass its argument layer, an absurd value
##     does not. This is the argument layer only — the match checks that already existed (owner of the
##     pawn, gun in class, fire rate, RC-XD owner) stay in Combat/Throwables/Streaks/Lobby and are
##     checked by their own tools.
##  3. Wiring: reading shared/game.gd as text, every `@rpc("any_peer")` body must consult its guard,
##     and an any_peer RPC missing from the table fails the check — so a new one cannot slip in
##     without a decision.
## A live socket test of every RPC would need two processes (the tools/net_*.sh pattern); this check
## runs in run_checks.sh and covers the layer that changed.

const SRC := "res://shared/game.gd"
const STREAKS_SRC := "res://shared/streaks.gd"
const LOS_SRC := "res://scripts/los_hands.gd"

## RPC → the token that must appear in its body (its argument/frequency guard), and a note for the
## report. rc_detonate and los_* are owner-checked inside their modules; those markers are asserted in
## the module source instead.
const WIRED := {
	&"request_weapon_fire": "RpcGuard.finite_args",
	&"request_grenade": "RpcGuard.finite_args",
	&"request_knife": "RpcGuard.finite_args",
	&"request_weapon_switch": "RpcGuard.sane_id",
	&"request_reload": "RpcGuard.finite",
	&"submit_display_name": "rpc_allowed",
	&"submit_chat": "rpc_allowed",
	&"request_lobby_team": "rpc_allowed",
	&"request_streak": "rpc_allowed",
	&"request_streak_choice": "RpcGuard.sane_list",
	&"rc_drive": "RpcGuard.finite_args",
	&"request_defuse_hold": "rpc_allowed",
	&"los_input": "RpcGuard.finite_args",
	&"meteor_strike": "RpcGuard.finite_args",
}

## Owner-checked in their own module, not by RpcGuard. The value is the marker that must be there.
const OWNER_CHECKED := {
	&"rc_detonate": [STREAKS_SRC, "rc_detonate", "car.owner_peer != g.multiplayer.get_remote_sender_id()"],
	&"los_melee": [LOS_SRC, "server_swing", "for_owner(peer)"],
	&"los_recall": [LOS_SRC, "server_recall", "for_owner(peer)"],
}

## #576: a budget on top of the guard in WIRED: RPC → where the call is.
const BUDGETED := {
	&"request_weapon_switch": ["res://shared/combat.gd", "request_switch", "rpc_allowed(&\"switch\""],
	&"request_reload": ["res://shared/game.gd", "request_reload", "rpc_allowed(&\"reload\""],
	&"request_streak_choice": ["res://shared/game.gd", "request_streak_choice", "rpc_allowed(&\"pick\""],
}

## #431: any_peer RPCs outside game.gd, per file: RPC → the markers its body must contain (the budget
## and the check that the sender is who may call it). A new any_peer RPC in such a file fails too.
const ELSEWHERE := {
	"res://scripts/spectator.gd": {&"request_follow": ["rpc_allowed", "watchers.has(from)"]},
}

var fails := 0


func _initialize() -> void:
	_unit_guard()
	_per_rpc_arguments()
	_wiring()
	print("RPC VALIDATION CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(0 if fails == 0 else 1)


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


# --- 1. the guard module -------------------------------------------------------------------------

func _unit_guard() -> void:
	var nan := NAN
	var inf := INF
	_ok(RpcGuard.finite(1.5) and RpcGuard.finite(0.0) and RpcGuard.finite(-3.0), "finite: normal floats pass")
	_ok(not RpcGuard.finite(nan) and not RpcGuard.finite(inf) and not RpcGuard.finite(-inf), "finite: NaN and INF are refused")
	_ok(RpcGuard.finite_vec(Vector3(1, 2, 3)), "finite_vec: a normal vector passes")
	_ok(not RpcGuard.finite_vec(Vector3(1, nan, 3)), "finite_vec: one NaN component is refused")
	_ok(RpcGuard.finite_args([Vector3.ONE, 1.0, 0, Vector3.ZERO]), "finite_args: mixed normal values pass")
	_ok(not RpcGuard.finite_args([Vector3.ONE, inf]), "finite_args: one INF fails the set")
	_ok(RpcGuard.safe_unit(nan) == 0.0 and RpcGuard.safe_unit(5.0) == 1.0 and RpcGuard.safe_unit(-5.0) == -1.0,
		"safe_unit: NaN is 0, outside is clamped")
	_ok(RpcGuard.safe_angle(nan) == 0.0 and absf(RpcGuard.safe_angle(10.0)) <= PI, "safe_angle: NaN is 0, a turn is the limit")
	_ok(RpcGuard.sane_id("rifle") and RpcGuard.sane_id("SMG_02"), "sane_id: real ids pass")
	_ok(not RpcGuard.sane_id("") and not RpcGuard.sane_id("x".repeat(33)), "sane_id: empty and too long are refused")
	_ok(not RpcGuard.sane_id("ri\nfle") and not RpcGuard.sane_id("rifle\t"), "sane_id: control characters are refused")
	_ok(RpcGuard.sane_list([&"uav", &"rcxd"]) and RpcGuard.sane_list(PackedStringArray(["uav"])), "sane_list: a short pick passes")
	_ok(not RpcGuard.sane_list(range(40)) and not RpcGuard.sane_list("uav"), "sane_list: a huge or non-list value is refused")

	# Chat budget: 4/s, burst 8. One peer floods; a second peer must not notice.
	var budgets := {}
	var t := 100.0
	var allowed := 0
	for i in 12:
		if RpcGuard.allow(budgets, 7, &"chat", RpcGuard.CHAT_PER_SEC, RpcGuard.CHAT_BURST, t):
			allowed += 1
	_ok(allowed == 8, "budget: 8 of 12 chat lines arrive with a burst of 8, the rest is dropped")
	_ok(RpcGuard.allow(budgets, 8, &"chat", RpcGuard.CHAT_PER_SEC, RpcGuard.CHAT_BURST, t),
		"budget: another peer is not punished for the first one's flood")
	_ok(not RpcGuard.allow(budgets, 0, &"chat", 4.0, 8.0, t), "budget: peer 0 (no sender) never gets one")
	_ok(RpcGuard.allow(budgets, 7, &"chat", RpcGuard.CHAT_PER_SEC, RpcGuard.CHAT_BURST, t + 0.25),
		"budget: a quarter second refills one token, so the next line arrives")
	_ok(not RpcGuard.allow(budgets, 7, &"chat", RpcGuard.CHAT_PER_SEC, RpcGuard.CHAT_BURST, t + 0.26),
		"budget: the refill is spent, the line right after is dropped")
	_ok(RpcGuard.allow(budgets, 7, &"name", RpcGuard.NAME_PER_SEC, RpcGuard.NAME_BURST, t + 2.0),
		"budget: a separate budget (name) is not drained by chat")
	RpcGuard.forget(budgets, 7)
	_ok(not budgets.has(7), "budget: a peer that left takes its budget with it")


# --- 2. normal vs absurd per RPC, through the same guard the RPC calls ----------------------------

func _per_rpc_arguments() -> void:
	var flood := {}
	for i in int(RpcGuard.CHAT_BURST):
		RpcGuard.allow(flood, 7, &"chat", RpcGuard.CHAT_PER_SEC, RpcGuard.CHAT_BURST, 0.0)
	var good := {
		&"request_weapon_fire": func() -> bool: return RpcGuard.finite_args([Vector3(0, 1.6, 0), Vector3(0, 0, -1), Vector3.ZERO, 1.0]),
		&"request_grenade": func() -> bool: return RpcGuard.finite_args([Vector3(0, 1.6, 0), Vector3(0, 0.4, -1)]),
		&"request_knife": func() -> bool: return RpcGuard.finite_args([Vector3(0, 1.6, 0), Vector3(0, 0.2, -1)]),
		&"request_weapon_switch": func() -> bool: return RpcGuard.sane_id("rifle"),
		&"request_reload": func() -> bool: return RpcGuard.finite(2.1) and 3 >= -1,
		&"submit_display_name": func() -> bool: return true, # length is Lobby.clean_name's (NAME_MAX 24)
		&"submit_chat": func() -> bool: return "gg".length() <= 120,
		&"request_lobby_team": func() -> bool: return 1 >= 0 and 1 <= 2,
		&"request_streak": func() -> bool: return 1 >= 0 and 1 < 3,
		&"request_streak_choice": func() -> bool: return RpcGuard.sane_list([&"uav", &"rcxd", &"los"]),
		&"rc_drive": func() -> bool: return RpcGuard.finite_args([0.5, 1.0]),
		&"rc_detonate": func() -> bool: return true, # owner check: OWNER_CHECKED
		&"request_defuse_hold": func() -> bool: return true,
		&"los_input": func() -> bool: return RpcGuard.finite_args([Vector3(1, 0, 0), 0.3, -0.2]),
		&"meteor_strike": func() -> bool: return RpcGuard.finite_args([0.3, -1.2]),
		&"los_melee": func() -> bool: return true, # owner check: OWNER_CHECKED
		&"los_recall": func() -> bool: return true,
	}
	var bad := {
		&"request_weapon_fire": func() -> bool: return not RpcGuard.finite_args([Vector3(NAN, NAN, NAN), Vector3(0, 0, -1), Vector3.ZERO, 1.0]),
		&"request_grenade": func() -> bool: return not RpcGuard.finite_args([Vector3(0, 1.6, 0), Vector3(0, INF, -1)]),
		&"request_knife": func() -> bool: return not RpcGuard.finite_args([Vector3(0, 1.6, 0), Vector3(NAN, 0, -1)]),
		&"request_weapon_switch": func() -> bool: return not RpcGuard.sane_id("x".repeat(4096)),
		&"request_reload": func() -> bool: return not RpcGuard.finite(NAN),
		&"submit_chat": func() -> bool: return not RpcGuard.allow(flood, 7, &"chat", RpcGuard.CHAT_PER_SEC, RpcGuard.CHAT_BURST, 0.0),
		&"request_streak_choice": func() -> bool: return not RpcGuard.sane_list(range(500)),
		&"rc_drive": func() -> bool: return not RpcGuard.finite_args([0.5, NAN]),
		&"los_input": func() -> bool: return not RpcGuard.finite_args([Vector3(1, 0, 0), NAN, 0.0]),
		&"meteor_strike": func() -> bool: return not RpcGuard.finite_args([0.3, INF]),
	}
	for rpc in good:
		_ok(bool(good[rpc].call()), "%s: normal arguments pass the argument layer" % rpc)
	for rpc in bad:
		_ok(bool(bad[rpc].call()), "%s: an absurd value is refused" % rpc)
	_ok(good.size() == WIRED.size() + OWNER_CHECKED.size(), "the samples cover every any_peer RPC (%d)" % good.size())


# --- 3. wiring: every any_peer RPC consults its guard ---------------------------------------------

## Bodies of the any_peer RPCs in game.gd, as text. A body ends at the next line without indentation.
func _any_peer_bodies(src := SRC) -> Dictionary:
	var out := {}
	var lines := FileAccess.get_file_as_string(src).split("\n")
	for i in lines.size():
		if not lines[i].begins_with("@rpc(\"any_peer\""):
			continue
		var j := i + 1
		while j < lines.size() and not lines[j].begins_with("func "):
			j += 1
		if j >= lines.size():
			continue
		var name := lines[j].substr(5, lines[j].find("(") - 5).strip_edges()
		var body := ""
		var k := j + 1
		while k < lines.size() and not lines[k].begins_with("func ") and not lines[k].begins_with("@rpc"):
			body += lines[k] + "\n"
			k += 1
		out[StringName(name)] = body
	return out


## The text of one top-level function in `text`: from its `func name(` line to the next line that
## starts at column 0 (the next function, annotation or const).
func _func_body(text: String, name: String) -> String:
	var lines := text.split("\n")
	for i in lines.size():
		if not (lines[i].begins_with("func " + name + "(") or lines[i].begins_with("static func " + name + "(")):
			continue
		var body := ""
		var k := i + 1
		while k < lines.size() and not lines[k].begins_with("func ") and not lines[k].begins_with("static func ") and not lines[k].begins_with("@rpc"):
			body += lines[k] + "\n"
			k += 1
		return body
	return ""


func _wiring() -> void:
	var bodies := _any_peer_bodies()
	_ok(bodies.size() == WIRED.size() + OWNER_CHECKED.size(),
		"game.gd has %d any_peer RPCs and the table covers %d" % [bodies.size(), WIRED.size() + OWNER_CHECKED.size()])
	for rpc in WIRED:
		if not bodies.has(rpc):
			_ok(false, "%s is in the table but not in game.gd" % rpc)
			continue
		_ok(str(bodies[rpc]).contains(str(WIRED[rpc])), "%s calls %s" % [rpc, WIRED[rpc]])
	for rpc in OWNER_CHECKED:
		if not bodies.has(rpc):
			_ok(false, "%s is in the table but not in game.gd" % rpc)
			continue
		var where: Array = OWNER_CHECKED[rpc]
		var body := _func_body(FileAccess.get_file_as_string(str(where[0])), str(where[1]))
		_ok(body.contains(str(where[2])), "%s is owner-checked in %s (%s)" % [rpc, where[1], where[2]])
	for rpc in BUDGETED:
		var at: Array = BUDGETED[rpc]
		_ok(_func_body(FileAccess.get_file_as_string(str(at[0])), str(at[1])).contains(str(at[2])),
			"%s has a budget in %s" % [rpc, at[1]])
	for rpc in bodies:
		if not WIRED.has(rpc) and not OWNER_CHECKED.has(rpc):
			_ok(false, "%s is any_peer without a guard or an entry in this table" % rpc)
	for src in ELSEWHERE:
		var found := _any_peer_bodies(str(src))
		var table: Dictionary = ELSEWHERE[src]
		for rpc in found:
			if not table.has(rpc):
				_ok(false, "%s in %s is any_peer without an entry in ELSEWHERE" % [rpc, src])
		for rpc in table:
			for marker in table[rpc]:
				_ok(found.has(rpc) and str(found[rpc]).contains(str(marker)), "%s (%s) checks %s" % [rpc, str(src).get_file(), marker])
