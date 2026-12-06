extends Node
## The claim rule, without a network (#141). The two-process `tools/net_claim.sh` proves the whole
## flow, but its failures depend on timing (they only show up under load), so the rule itself gets a
## deterministic check here: how wide the judgment window is, and what one claim may buy.
##
## Found by the flaky net_claim runs on a loaded machine: the window was `now - last claim` with no
## ceiling, so a client that stops sending for 3 s may jump `cap × 3 s` ≈ 40 m in one packet and the
## server ACCEPTS it — the "cheat" is just pausing. The window is now clamped, and this check holds
## the clamp in place.

var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	add_child(p)
	var now := Time.get_ticks_msec()

	# The window: a burst is not a zero window, a stall is not an unbounded one.
	p._net_pos_ms = now - 20
	_ok(absf(PawnNet.claim_window(p, now) - p.NET_CLAIM_MIN_DT) < 0.001,
		"20 ms since the last claim still judges against %s s" % p.NET_CLAIM_MIN_DT)
	p._net_pos_ms = now - 250
	_ok(absf(PawnNet.claim_window(p, now) - 0.25) < 0.001, "250 ms is 0.25 s of window")
	p._net_pos_ms = now - 10000
	_ok(absf(PawnNet.claim_window(p, now) - p.NET_CLAIM_MAX_DT) < 0.001,
		"a 10 s stall is clamped to %s s" % p.NET_CLAIM_MAX_DT)

	# What one claim may buy: normal movement passes, a stalled-link teleport does not.
	p._net_pos_ms = now - 50
	var step := Vector3(0.4, 0.0, 0.0) # walking, one 50 ms packet
	_ok(PawnNet.claim_reachable_delta(p, step, PawnNet.claim_window(p, now)), "one walking step is reachable")
	var sprint := Vector3(0.7, 0.0, 0.0) # a fast step, still one packet
	_ok(PawnNet.claim_reachable_delta(p, sprint, PawnNet.claim_window(p, now)), "one sprint step is reachable")
	var jump := Vector3(40.0, 0.0, 0.0)
	_ok(not PawnNet.claim_reachable_delta(p, jump, PawnNet.claim_window(p, now)),
		"a 40 m claim is refused, however long the link stalled")
	# What a stall may buy is bounded: cap × MAX_DT + slack, whatever the silence lasted.
	p._net_pos_ms = now - 5000
	var max_buy := p.claim_h_cap() * p.NET_CLAIM_MAX_DT + p.NET_CLAIM_SLACK
	_ok(PawnNet.claim_reachable_delta(p, Vector3(max_buy - 0.01, 0.0, 0.0), PawnNet.claim_window(p, now)),
		"one capped window still buys %.1f m of honest catch-up" % max_buy)
	_ok(not PawnNet.claim_reachable_delta(p, Vector3(max_buy + 1.0, 0.0, 0.0), PawnNet.claim_window(p, now)),
		"and not one metre more")

	# A refusal resets the window, so refused budget cannot pile up into a slow teleport.
	p._net_pos_ms = now - 5000
	var w1 := PawnNet.claim_window(p, now)
	p._net_pos_ms = now # the refusal does exactly this
	_ok(PawnNet.claim_window(p, now) < w1, "a refusal shrinks the next window back to the floor")

	# A client that inflates its stamps: +500 ms per packet while it really sends every 33 ms. The
	# sender's clock may space packets, never run ahead of real time, so the budget stays ~one frame.
	p._claim_sent_ms = 0
	p._net_pos_ms = Time.get_ticks_msec()
	p.position = Vector3.ZERO
	var stamp := 1000
	var accepted := 0.0
	var refused := 0
	for _i in 60: # 2 s of real time at 30 Hz
		p._net_pos_ms = Time.get_ticks_msec() - 33
		stamp += 500 # the cheat: half a second of "movement" per packet
		var want := p.position + Vector3(13.0, 0.0, 0.0)
		var before := p.position
		p._accept_claim(want, stamp)
		if p.position.distance_to(before) > 0.5:
			accepted += p.position.distance_to(before)
		else:
			refused += 1
	var bound := p.claim_h_cap() * 2.0 * 1.2
	print("  cheat-clock: %d of 60 claims refused, %.1f m accepted of 780 m claimed (bound %.1f m)" % [
		refused, accepted, bound])
	_ok(accepted <= bound, "a client that inflates its stamps cannot outrun the speed cap (%.1f m <= %.1f m)" % [accepted, bound])

	# An honest burst is not punished: four packets that arrive in one frame still describe 50 ms each.
	p.position = Vector3.ZERO
	p._claim_sent_ms = 0
	var stamp2 := 5000
	var burst_ok := 0
	for _i in 4:
		p._net_pos_ms = Time.get_ticks_msec() - 10 # the frame only just started
		stamp2 += 50
		var burst_step := p.position + Vector3(0.4, 0.0, 0.0)
		var was := p.position
		p._accept_claim(burst_step, stamp2)
		if p.position.distance_to(was) > 0.01:
			burst_ok += 1
	_ok(burst_ok == 4, "an honest burst is accepted (%d of 4)" % burst_ok)

	print("NET CLAIM RULES CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)
