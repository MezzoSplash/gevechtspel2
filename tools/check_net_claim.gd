extends Node
## Client half of the #141 correction test. Start a dedicated server first:
##   godot --headless -- --server --port 7799 --map quay --mode ffa --bots 0
##   godot --headless res://tools/check_net_claim.tscn
## Three phases:
##   1. standing still is not a crime: no correction;
##   2. ONE 40 m jump, then two seconds of normal walking: exactly one correction, and it glides (no
##      cut). A second correction inside the glide would turn the soft correction into a snap, so this
##      is the property under test;
##   3. two jumps inside a second: the repeat rule cuts.
## The server writes one `[net] … correction peer=N` line per correction it sends; tools/net_claim.sh
## compares that count with what the client saw.

var _fails := 0
## #141: the client's own view, sampled every 100 ms. Only printed when a phase fails: a failure log
## without the trajectory says nothing about where a 70 m desync came from.
var _pos_trace: PackedStringArray = []
var _trace_t0 := 0



## #141: the shell script picks a free port for this run (`-- port=NNNN`), so two net checks can run at
## the same time without ever meeting on one port.
func _port(default_port: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			return int(a.substr(5))
	return default_port

func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		_fails += 1


## Normal movement: a walking speed, well inside the claim budget, so the server accepts it.
func _walk(me: Player, secs: float) -> void:
	var dir := Vector3(1.0, 0.0, 0.3).normalized() * 4.0
	var left := secs
	while left > 0.0:
		await get_tree().create_timer(0.05).timeout
		left -= 0.05
		me.velocity = Vector3(dir.x, me.velocity.y, dir.z)


func _sample(me: Player) -> void:
	while is_instance_valid(me):
		await get_tree().create_timer(0.1).timeout
		_pos_trace.append("  [pos] t=%5.1fs pos=(%.1f, %.1f, %.1f) corr=%d hard=%d" % [
			float(Time.get_ticks_msec() - _trace_t0) / 1000.0,
			me.position.x, me.position.y, me.position.z, me.corrections, me.hard_corrections])


func _ready() -> void:
	_trace_t0 = Time.get_ticks_msec()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("127.0.0.1")
	menu.set_host_port(_port(7799))
	menu.connect_pressed.emit()
	var me: Player = null
	for _i in 200:
		await get_tree().create_timer(0.1).timeout
		me = Game.player_for_peer(multiplayer.get_unique_id())
		if me and not me.is_dead and not Game.play_locked():
			break
	if me == null:
		print("NET CLAIM CHECK FAILED (no pawn)")
		get_tree().quit(1)
		return
	_sample(me) # fire and forget: fills _pos_trace for a failure report
	# Let the spawn settle; the first second is not a desync.
	await get_tree().create_timer(1.5).timeout

	# #141: the server counts accepted metres per peer for its whole session, so the flood gets its own
	# pass (GSP_CLAIM_FLOOD_ONLY): then that peer's total IS the flood, and net_claim.sh can hold it
	# against cap x time.
	if OS.has_environment("GSP_CLAIM_FLOOD_ONLY"):
		await _flood(me)
		print("CORRECTIONS total=%d hard=%d" % [me.corrections, me.hard_corrections])
		print("NET CLAIM CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
		get_tree().quit(0 if _fails == 0 else 1)
		return

	# Phase 1: standing still is not a crime.
	var c0 := me.corrections
	await get_tree().create_timer(2.0).timeout
	_ok(me.corrections - c0 == 0, "two idle seconds cost no correction (%d)" % (me.corrections - c0))

	# Phase 2: one claim the pawn could not have reached, then normal movement for two seconds.
	var home := me.position
	var c1 := me.corrections
	var h1 := me.hard_corrections
	me.position = home + Vector3(40.0, 0.0, 0.0)
	await _walk(me, 2.0)
	var got := me.corrections - c1
	var cuts := me.hard_corrections - h1
	_ok(got == 1, "one 40 m claim gives exactly one correction (%d)" % got)
	_ok(cuts == 0, "and it glides, it does not cut (%d cuts)" % cuts)
	_ok(me.position.distance_to(home) < 25.0,
		"the body ends up near the server's copy (%.1f m)" % me.position.distance_to(home))

	# Phase 3: two claims inside a second. The repeat rule cuts the second one.
	var c2 := me.corrections
	var h2 := me.hard_corrections
	me.position = me.position + Vector3(40.0, 0.0, 0.0)
	await get_tree().create_timer(0.35).timeout
	me.position = me.position + Vector3(40.0, 0.0, 0.0)
	await get_tree().create_timer(1.2).timeout
	var repeat := me.corrections - c2
	var repeat_cuts := me.hard_corrections - h2
	_ok(repeat >= 2, "two claims inside a second are both refused (%d)" % repeat)
	_ok(repeat_cuts >= 1, "the repeat is a cut, not a glide (%d cuts)" % repeat_cuts)

	if _fails > 0:
		print("-- client position every 100 ms (the run that failed) --")
		for line in _pos_trace:
			print(line)
	# Phase 5: a client that inflates its own clock (#141). Every packet carries +500 ms while it really
	# sends every 50 ms and claims 13 m of travel (390 m/s). The sender's clock may space packets, never
	# run faster than real time, so the server must refuse these and the body may not run away.
	var c5 := me.corrections
	var cheat_from := me.position
	var cheat_dir := Vector3(1.0, 0.0, 0.0)
	for _i in 40: # 2 s at 20 Hz
		await get_tree().create_timer(0.05).timeout
		me._clock_cheat_ms += 500
		me.position = me.position + cheat_dir * 13.0
	var claimed := 40.0 * 13.0
	await get_tree().create_timer(1.0).timeout
	var cheat_corr := me.corrections - c5
	var cheat_kept := cheat_from.distance_to(me.position)
	print("  cheat-clock: %.0f m claimed in 2 s, %d correction(s), body %.1f m from the start" % [claimed, cheat_corr, cheat_kept])
	_ok(cheat_corr >= 1, "a client that inflates its clock is corrected (%d)" % cheat_corr)
	_ok(cheat_kept < 60.0, "and it cannot keep the 390 m/s (%.1f m)" % cheat_kept)

	print("CORRECTIONS total=%d hard=%d" % [me.corrections, me.hard_corrections])
	print("NET CLAIM CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


## Phase 6 (also its own pass): 100 claims per second at twice the cap (#141). The point is not the
## number of corrections — the quiet window decides that — but how far the SERVER's copy moves, which
## the server logs as `claim_accepted peer=N metres=X` at leave.
func _flood(me: Player) -> void:
	var cap := me.claim_h_cap()
	var flood_from := me.position
	var t0 := Time.get_ticks_msec()
	for _i in 200: # 200 claims of 2% of the cap each
		await get_tree().create_timer(0.01).timeout
		me.position = me.position + Vector3(cap * 0.02, 0.0, 0.0)
	# The REAL duration, not the 2 s nobody can keep: a 10 ms timer fires on frame boundaries, so 200
	# of them take ~3.3 s at 60 fps and ~4 s on a loaded box. The bound must use what actually passed,
	# or a correct bucket looks like a leak.
	var secs := float(Time.get_ticks_msec() - t0) / 1000.0
	await get_tree().create_timer(1.0).timeout
	print("FLOOD secs=%.2f cap=%.2f claimed=%.1f kept=%.1f peer=%d" % [secs, cap, cap * 0.02 * 200.0, flood_from.distance_to(me.position), me.peer_id])
