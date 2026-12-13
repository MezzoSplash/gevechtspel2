class_name BotGrapple
extends RefCounted
## #323: bots use the grapple, through the same Grapple object and pull a human's press starts
## (`Player.start_grapple`, `Player.tick_grapple_pull`), so a bot obeys RANGE, COOLDOWN, PULL_TIME and
## the cut line exactly like a player. Raycast-only like BotWall: no per-map data, a new map needs nothing.
##
## Two moments, both rolled against `Game.bot_profile().grapple` (Easy never, the same chances as the
## wallrun trick):
## - HIGH: hunting someone who stands HIGH_DY or more above us. The anchor ray goes at a point above
##   their floor and has to hold above it.
## - ESCAPE: the low-HP break-off (State.RETREAT). A short fan of rays away from the enemy and upward.
##   The holder and the flanker leave this way more often (`BotStyle.grapple_escape`).
## An anchor alone proves little: with gravity at 22 a rope flatter than about 24° cannot lift a body,
## it drags it along the floor until the lip cuts the line. So every anchor is flown first (`predict`,
## the same pull, gravity and cut line the real tick uses, a ray per step for the body) and only a
## flight that ends where the bot wants to be is fired: over their floor for HIGH, over floor that is
## no pit for ESCAPE.
## A pull is held until it ends on its own (arrival, PULL_TIME, a cut line) or the bot lands: a bot that
## is on the floor again has got where it was going.

const SCAN := 0.5 # s between two looks for an anchor
const MIN_DIST := 7.0 # m: an anchor closer than this is a walk, not a grapple
const HIGH_DY := 2.5 # m: an enemy this far above our feet stands on high ground
## m above their floor where the ray is aimed, low first. Higher aims anchor higher on what stands
## behind them, which is the steeper rope a long pull needs.
const HIGH_AIMS: Array[float] = [2.0, 3.5, 5.0, 6.5]
const HIGH_FLOOR_TOL := 1.0 # m: a floor this close to theirs counts as their floor
const HIGH_CLEAR := 0.2 # m: the predicted feet this far over their floor, above it, is up
## Escape fan: yaw off the away direction, and pitch up from flat.
const ESCAPE_YAW: Array[float] = [0.0, -0.45, 0.45]
const ESCAPE_PITCH: Array[float] = [0.45, 0.75]
const ESCAPE_MIN_T := 0.4 # s: a flight shorter than this is no escape (cut, or a wall in the face)
const LAND_MIN_T := 0.25 # s into a pull before touching the floor counts as landed (the lift-off)
## The flight: coarser than the physics tick (it is a plan, not the move), a body ray every step and
## the cut-line ray every LINE_EVERY steps.
const PREDICT_DT := 1.0 / 20.0
const LINE_EVERY := 3
const KNEE := 0.4 # m above the feet: the low body ray (the lip catches knees, not chests)

enum Why { NONE, HIGH, ESCAPE }


## One tick, from BotTricks after the slide, dive and wallrun: pull if a pull runs, else maybe start one.
static func tick(b: BotBrain, delta: float, on_floor: bool) -> void:
	var p := b.pawn
	p._grapple.tick_cooldown(delta)
	if p._grapple.active:
		var landed := on_floor and p._grapple.t >= LAND_MIN_T
		p.tick_grapple_pull(delta, not landed)
		if not p._grapple.active:
			b._grapple_why = Why.NONE
		return
	p.grappling = false
	b._grapple_scan = maxf(b._grapple_scan - delta, 0.0)
	if b._grapple_scan > 0.0 or p._grapple.cd > 0.0 or not can_start(b):
		return
	b._grapple_scan = SCAN
	var chance := float(Game.bot_profile().get("grapple", 0.0))
	if chance <= 0.0:
		return
	var foe := b._target
	if foe == null or not is_instance_valid(foe) or foe.is_dead:
		return
	var plan := {}
	var why := Why.NONE
	if b.state == BotBrain.State.RETREAT:
		plan = plan_escape(p, p.global_position - foe.global_position)
		why = Why.ESCAPE
		chance *= b.style.grapple_escape
	elif b.state == BotBrain.State.HUNT_FLANK or b.state == BotBrain.State.HUNT_DIRECT:
		var at := hunt_point(b, foe)
		if at.y - p.global_position.y >= HIGH_DY:
			plan = plan_high(p, at)
			why = Why.HIGH
	if plan.is_empty():
		return
	# Rolled only for a real anchor, from the bot's own seeded series (#250: a replay stays a replay).
	if b.rng.randf() >= chance:
		return
	p.start_grapple(plan.point, on_floor)
	b._grapple_why = why


## Nothing else is driving the body: no wall trick, slide, dive or roll, and alive.
static func can_start(b: BotBrain) -> bool:
	var p := b.pawn
	return not (p.is_dead or b._trick != BotBrain.Trick.NONE or p._sliding or p._diving or p._roll_t > 0.0
		or p._wallrunning or b._unstick_left > 0.0 or p.is_lunging())


## Where the hunt thinks the enemy is: the real spot for an omniscient bot, else the last known one.
static func hunt_point(b: BotBrain, foe: Player) -> Vector3:
	if b._omniscient() or b._can_see(foe):
		return foe.global_position
	var k: Dictionary = b._known.get(foe.get_instance_id(), {})
	return k.get("pos", foe.global_position)


## A pull for `p` that ends up on the floor `high` stands on, or {}. {"point", "normal", "dist"}.
static func plan_high(p: Player, high: Vector3) -> Dictionary:
	var space := p.get_world_3d().direct_space_state
	var ex: Array[RID] = [p.get_rid()]
	var feet := p.global_position
	var eye := feet + Vector3.UP * Grapple.LINE_FROM
	for aim in HIGH_AIMS:
		var hit := Grapple.find_anchor(space, eye, high + Vector3.UP * aim - eye, ex)
		if hit.is_empty():
			continue
		var at: Vector3 = hit.point
		if at.y < high.y + 0.5 or feet.distance_to(at) < MIN_DIST:
			continue # the face below the lip, or too close to bother
		for f in predict(space, feet, p.velocity, at, p.get_gravity(), p.is_on_floor(), ex):
			var pos: Vector3 = f
			if pos.y >= high.y + HIGH_CLEAR:
				var fy := floor_y(space, pos + Vector3.UP * 0.3, ex)
				if not is_nan(fy) and absf(fy - high.y) <= HIGH_FLOOR_TOL:
					return {"point": at, "normal": hit.normal, "dist": feet.distance_to(at)}
	return {}


## A pull for `p` away from `away` (flat or not) and up that ends over floor, or {}. First fit in fan order.
static func plan_escape(p: Player, away: Vector3) -> Dictionary:
	away.y = 0.0
	if away.length_squared() < 0.01:
		return {}
	away = away.normalized()
	var space := p.get_world_3d().direct_space_state
	var ex: Array[RID] = [p.get_rid()]
	var feet := p.global_position
	var eye := feet + Vector3.UP * Grapple.LINE_FROM
	for yaw in ESCAPE_YAW:
		var flat := away.rotated(Vector3.UP, yaw)
		for pitch in ESCAPE_PITCH:
			var dir := (flat * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
			var hit := Grapple.find_anchor(space, eye, dir, ex)
			if hit.is_empty():
				continue
			var at: Vector3 = hit.point
			if feet.distance_to(at) < MIN_DIST:
				continue
			var path := predict(space, feet, p.velocity, at, p.get_gravity(), p.is_on_floor(), ex)
			if (path.size() - 1) * PREDICT_DT < ESCAPE_MIN_T:
				continue
			var end: Vector3 = path[path.size() - 1]
			var fy := floor_y(space, end + Vector3.UP * 0.3, ex)
			if is_nan(fy) or fy < feet.y - 1.0:
				continue # nothing under the arrival, or a pit below where we stand
			return {"point": at, "normal": hit.normal, "dist": feet.distance_to(at)}
	return {}


## The feet along a pull toward `at`, with the real pull maths, gravity, the lift-off and the cut line.
## Stops where the real pull would stop (arrival, PULL_TIME, the line cut) or the body would hit
## something. The first entry is the start.
static func predict(space: PhysicsDirectSpaceState3D, feet: Vector3, vel: Vector3, at: Vector3, gravity: Vector3,
		on_floor: bool, exclude: Array[RID]) -> Array[Vector3]:
	var out: Array[Vector3] = [feet]
	if on_floor:
		vel.y = maxf(vel.y, Grapple.GROUND_LIFT)
	var t := 0.0
	var step := 0
	while t < Grapple.PULL_TIME:
		vel += gravity * PREDICT_DT
		vel = Grapple.pull(vel, feet + Vector3.UP * Grapple.CHEST, at, PREDICT_DT)
		var nxt := feet + vel * PREDICT_DT
		for h in [KNEE, Grapple.CHEST]:
			if not _ray(space, feet + Vector3.UP * h, nxt + Vector3.UP * h, exclude).is_empty():
				return out # the body runs into something
		feet = nxt
		t += PREDICT_DT
		step += 1
		out.append(feet)
		if (feet + Vector3.UP * Grapple.CHEST).distance_to(at) <= Grapple.ARRIVE:
			return out
		if t >= Grapple.CUT_GRACE and step % LINE_EVERY == 0:
			var from := feet + Vector3.UP * Grapple.LINE_FROM
			var to := at - from
			var d := to.length()
			if d > Grapple.LINE_SLACK and not _ray(space, from, from + to / d * (d - Grapple.LINE_SLACK), exclude).is_empty():
				return out # the line is cut here
	return out


## Height of walkable floor under `pos` within BotWall.FLOOR_DROP, or NAN.
static func floor_y(space: PhysicsDirectSpaceState3D, pos: Vector3, exclude: Array[RID]) -> float:
	var hit := _ray(space, pos, pos + Vector3.DOWN * BotWall.FLOOR_DROP, exclude)
	if hit.is_empty() or (hit.normal as Vector3).y < BotWall.WALKABLE_NY:
		return NAN
	return (hit.position as Vector3).y


static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = Grapple.WORLD_MASK
	q.exclude = exclude
	return space.intersect_ray(q)


## While a pull runs the rope is the plan: no steering. The gun still works on a seen enemy.
static func steer(b: BotBrain, enemy: Player, delta: float) -> void:
	var p := b.pawn
	if enemy != null and BotAim.def(b) != null and not BotAim.def(b).melee and b._can_see(enemy):
		b._acquire_left = maxf(b._acquire_left - delta, 0.0)
		BotAim.tick_aim_wobble(b, enemy, delta)
		BotAim.face(b, enemy)
		if b._acquire_left <= 0.0 and p.global_position.distance_to(enemy.global_position) <= BotAim.fight_range(b) + 4.0:
			BotAim.try_shoot(b, enemy)
	else:
		b._face_travel(p._grapple.anchor - p.global_position)


## Drop the rope (round lock, a lunge): a pull nobody ticks would hang the rope in the air.
static func cancel(b: BotBrain) -> void:
	if b.pawn._grapple.active:
		b.pawn._grapple.release()
	b.pawn.grappling = false
	b._grapple_why = Why.NONE
