extends "res://tools/_check_base.gd"
## The claim rule, without a network (#141). The two-process `tools/net_claim.sh` proves the whole
## flow, but its failures depend on timing (they only show up under load), so the rule itself gets a
## deterministic check here.
##
## The rule is a distance budget per peer — a token bucket in metres on the server's own clock. It
## fills at the speed cap, holds at most `cap × NET_CLAIM_MAX_DT` (about 13 m), and every accepted claim
## spends the distance it moved. A window per packet could never do this: a client that sends twice as
## often got twice the budget, `MIN_DT` gave every packet 50 ms for free, and a jitter tolerance stacked
## on top of that.


## Move the bucket's clock back, so the check does not have to sleep for its ten seconds.
func _elapse(p: Player, ms: int) -> void:
	p._claim_budget_ms = Time.get_ticks_msec() - ms


## One claim: how far the pawn actually moved (0 when it was refused).
func _claim(p: Player, want: Vector3) -> float:
	var before := p.position
	p._accept_claim(want)
	return before.distance_to(p.position)


func _ready() -> void:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.set_physics_process(false)
	add_child(p)
	p.peer_id = 7
	p.position = Vector3.ZERO
	p.is_dead = false
	_elapse(p, 10000) # a full bucket to start with
	var cap := p.claim_h_cap()
	var bucket := cap * p.NET_CLAIM_MAX_DT

	# 1. Honest running at the cap, 30 Hz for ten seconds: the bucket never runs dry.
	var refusals := 0
	for _i in 300:
		_elapse(p, 33)
		if _claim(p, p.position + Vector3(cap * 0.033, 0.0, 0.0)) < 0.001:
			refusals += 1
	_ok(refusals == 0, "honest running at the cap costs no refusal in 10 s (%d)" % refusals)

	# 2. An honest burst: four packets that arrive in one frame move four real steps.
	p.position = Vector3.ZERO
	_elapse(p, 5000)
	var burst := 0
	for _i in 4:
		if _claim(p, p.position + Vector3(0.4, 0.0, 0.0)) > 0.001:
			burst += 1
	_ok(burst == 4, "an honest burst is accepted (%d of 4)" % burst)

	# 3. 100 claims per second at twice the cap: sending more often buys nothing. Over two seconds the
	# pawn may keep cap × 2 s of travel plus one bucketful, and not a metre more.
	p.position = Vector3.ZERO
	_elapse(p, 10000)
	var accepted := 0.0
	for _i in 200:
		_elapse(p, 10)
		accepted += _claim(p, p.position + Vector3(cap * 0.02, 0.0, 0.0))
	var bound := cap * 2.0 + bucket
	print("  100 Hz at 2x cap: %.1f m accepted of %.1f m claimed in 2 s (bound %.1f m)" % [
		accepted, cap * 0.02 * 200.0, bound])
	_ok(accepted <= bound, "sending more often cannot outrun the cap (%.1f m <= %.1f m)" % [accepted, bound])

	# 4. The same with the sender's stamps blown up per packet: the bucket never reads the clock of the
	# client, so a packet that claims half a second buys nothing.
	p.position = Vector3.ZERO
	p._claim_sent_ms = 0
	_elapse(p, 10000)
	var stamp := 1000
	var hacked := 0.0
	for _i in 60:
		_elapse(p, 33)
		stamp += 500
		hacked += _claim(p, p.position + Vector3(13.0, 0.0, 0.0))
	print("  cheat-clock: %.1f m accepted of %.1f m claimed in 2 s" % [hacked, 13.0 * 60.0])
	_ok(hacked <= cap * 2.0 + bucket, "a client that inflates its stamps cannot outrun the cap (%.1f m)" % hacked)

	# 5. A silence hands out one bucketful, never more.
	p.position = Vector3.ZERO
	_elapse(p, 10000)
	_ok(_claim(p, p.position + Vector3(40.0, 0.0, 0.0)) < 0.001, "a 40 m claim after a long silence is refused")
	var spent := _claim(p, p.position + Vector3(bucket - 0.5, 0.0, 0.0))
	_ok(spent > 0.001, "but one bucketful of honest catch-up still fits (%.1f m)" % bucket)

	# 6. A packet older than the last judged claim is dropped, not judged.
	p._claim_sent_ms = 5000
	var stale_at := p.position
	p._accept_claim(Vector3(50.0, 0.0, 50.0), 4000)
	_ok(p.position.distance_to(stale_at) < 0.01, "a packet older than the last claim is ignored")

	# 7. A LOS snap: for a round trip the client still claims the old spot. Those poses are dropped without
	# a refusal, the first claim from the landing counts, and a client that never follows is judged again.
	p._claim_sent_ms = 0
	var old_spot := Vector3(30.0, 0.0, 0.0)
	p.position = old_spot
	_elapse(p, 10000)
	p.apply_snap(Vector3.ZERO)
	p._claim_dist = -1.0 # only a refused claim writes this
	for i in 6:
		p._accept_claim(old_spot + Vector3(0.3 * i, 0.0, 0.0))
	_ok(p.position.length() < 0.01 and p._claim_dist < 0.0, "after a snap, poses from the old spot neither move the body nor cost a correction")
	p._accept_claim(Vector3(0.4, 0.0, 0.0))
	_ok(absf(p.position.x - 0.4) < 0.01 and p._snap_until == 0, "the first claim from the landing is accepted")
	p.position = old_spot
	p.apply_snap(Vector3.ZERO)
	p._snap_until = Time.get_ticks_msec() - 1
	_elapse(p, 10000)
	p._accept_claim(old_spot)
	_ok(p.position.length() < 0.01 and p._claim_dist > 29.0, "a client that ignores the snap is refused as usual after the wait")

	print("NET CLAIM RULES CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)
