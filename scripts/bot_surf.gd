class_name BotSurf
extends RefCounted
## #150/#270: a bot rides a surf ramp the way a player does. Until now a bot's move skipped the surf
## physics entirely (no ramp contact, no clip to the ramp's plane, no carry, no speed strips), so it
## slid off every 57-degree roof at full gravity and never surfed, not even by accident.
##
## The physics is the player's own (MoveTick.vertical / after_move, the same Player helpers). The
## steering is what the map checks' test surfer does (check_townhouses `_ride`): keep looking along the
## travel and hold only the strafe key into the ramp while sinking faster than SINK_HOLD, let go once it
## stops sinking. Air control is the player's (_air_accelerate), not the bots' old direct BOT_AIR_ACCEL,
## so a bot has no surf a player could not have.
const SINK_HOLD := 3.0 # m/s down: lean into the face (check_townhouses.SINK_HOLD)
const SINK_LET_GO := SINK_HOLD * 0.3
## Sliding off: moving away from the face faster than this. A player who lands near a ramp's low edge
## holds the strafe straight away, or the slope pushes them off before they ever start sinking.
const SLIP_OFF := 1.0 # m/s


## Before move_and_slide: the ramp memory runs out, and on a ramp the velocity is clipped to its plane.
static func before_move(p: Player, delta: float) -> void:
	p._surf_t = maxf(p._surf_t - delta, 0.0)
	if not p.is_on_floor() and p._surf_t > 0.0:
		p.velocity = p.clip_to_plane(p.velocity, p._surf_normal)


## After move_and_slide: note the ramp, start the carry when the ride ends, cash speed strips.
static func after_move(p: Player) -> void:
	p._note_surf_contact()
	var surfing := p.is_surfing()
	if p._was_surfing and not surfing:
		p._begin_carry()
	p._was_surfing = surfing
	p._boost_through_strips()


## On a ramp this replaces the bot's normal steering. Returns false when the pawn is not surfing.
static func steer(b: BotBrain, delta: float) -> bool:
	var p := b.pawn
	if not p.is_surfing():
		b._surf_lean = false
		return false
	var n := p._surf_normal
	var into := Vector3(-n.x, 0.0, -n.z)
	if into.length() < 0.05:
		return false
	into = into.normalized()
	var away := Vector3(p.velocity.x, 0.0, p.velocity.z).dot(-into)
	if p.velocity.y < -SINK_HOLD or away > SLIP_OFF:
		b._surf_lean = true
	elif p.velocity.y > -SINK_LET_GO:
		b._surf_lean = false
	b._wants_move = true
	p.is_sprinting = false
	if not b._surf_lean:
		return true # hands off: the clip to the ramp carries the speed
	var horiz := Vector3(p.velocity.x, 0.0, p.velocity.z)
	# A player looks along the travel and holds A or D: the push is square to the travel. Straight into
	# the face is not, on a ramp that also falls along its length (Townhouses' roofs do): that has a
	# part against the travel and braked the bot to a constant 11.4 m/s where a player speeds up.
	if horiz.length() > 0.5:
		var travel := horiz.normalized()
		into = (into - travel * into.dot(travel))
		if into.length() < 0.05:
			return true
		into = into.normalized()
	horiz = p._air_accelerate(horiz, into, Player.WALK_SPEED, delta)
	p.velocity.x = horiz.x
	p.velocity.z = horiz.z
	return true
