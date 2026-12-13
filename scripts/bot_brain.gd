class_name BotBrain
extends RefCounted
## Server-only AI. Same Player movement helpers. Gun choice changes fight distance.

const ACQUIRE := 0.28
## Only used before a bot has a weapon in hand (a gun's own fight range lives in its .tres).
const NO_GUN_FIGHT := 13.0
const STRAFE_SPEED := 6.2
## One committed sidestep, then a short pause. Re-picking every half second is what made them shimmy.
## How long that commit lasts is per character now (`BotStyle.strafe_hold_min/max`, #267).
const STRAFE_PAUSE_MIN := 0.30
const STRAFE_PAUSE_MAX := 0.55
const STRAFE_PROBE := 1.2 # metres of open space a new sidestep needs
const STRAFE_KEEP := 0.9 # while committed: stop at a wall or a ledge, ignore a crate further out
const STRAFE_FLOOR := 2.0 # down-ray; a miss is a ledge
const MAX_STEP_SLOPE := 46.0 # same cap as the navmesh bake
const SHOT_MASK := 1 | 2
const WORLD_MASK := 1 # arena only; pawns are layer 2 and do not block each other
const MELEE_R := 1.8 # enemy this close (feet to feet) gets bashed instead of shot
## #269: Hard only. An empty gun is walked to a hidden spot inside this radius. One round left
## and the enemy already inside RELOAD_HOLD_R is a bash, not a reload in their face.
const COVER_R := 8.0
const RELOAD_HOLD_R := 6.0
const COVER_SAMPLES := 8
const COVER_REACHES: Array[float] = [3.0, 5.5, 8.0]
const RETARGET := 0.25 # seconds between target picks (each pick costs up to 5 rays)
const SEPARATION_R := 1.3 # push away from any pawn closer than this
const STUCK_CHECK := 1.0
const STUCK_DIST := 0.4
const UNSTICK_TIME := 0.6
const HUNT_REPATH := 0.9 # seconds a hunt path is kept before asking again
const HUNT_SHIFT := 8.0 # enemy moved this far: the old path is about the wrong place
## #150: who just shot us wins over a closer stranger, for a few seconds.
const THREAT_TIME := 3.0
## A hit below the character's own HP limit (BotStyle.retreat_hp, #267) is a break-off, not a
## stand-and-trade. Short on purpose: they sprint away and come back from the other side, they do not
## camp the corner.
const RETREAT_TIME := 0.9
const RETREAT_CD := 5.0
## Step-up clears a curb (0.32 m). Taller than that, up to what JUMP_SPEED actually
## clears under gravity 22, is a jump. A walkable ramp is rejected by its face slope.
const JUMP_CLEAR_MIN := 0.36
const JUMP_CLEAR_MAX := 1.15
## Hand wobble around the aim point (metres at the target), so a correct aim is not an aimbot.
const AIM_WOBBLE_BASE := 0.85
const AIM_WOBBLE_PER_M := 0.012 # wider with distance
const AIM_WOBBLE_PER_SPEED := 0.07 # and when the target moves (per m/s)
const AIM_WOBBLE_FRESH := 1.8 # first moments on a new target
const AIM_WOBBLE_REPICK := 0.3
const AIM_TRACK := 14.0 # how fast the aim catches up with a moving target (1/s)
## Per-gun aim feel (the SMG's wider hand and slower track, the fight ranges, the bursts) lives in
## the gun's own WeaponDef/.tres. Nothing in this file branches on a gun id any more.

var pawn: Player
var agent: NavigationAgent3D
var _acquire_left := ACQUIRE # set from Game.bot_profile() (#90) when a target is picked
## Slide, wallrun and dive run through the same Movement code as a human's. These are the bot's keys:
## crouch is held for the length of a slide, and pressed for a single tick so Movement sees a real press.
const BOT_SLIDE_HOLD := 0.45 # s of crouch hold for one slide
## The slide band is per character now (BotStyle.slide_min_m/slide_max_m, #267 slice 2).
const BOT_DIVE_RANGE := 14.0 # m: falling toward a target inside this range is worth a dive
var _crouch_hold := 0.0
var _crouch_press := false
var _strafe_sign := 1.0
var _strafe_hold := 0.0
var _strafe_pause := 0.0
var _seen_target = null # untyped: may be freed. Last pawn _can_see found, and where (body or head)
var _seen_point := Vector3.ZERO
var _aim_err := Vector2.ZERO # current wobble (sideways, up) in metres, eased toward _aim_err_goal
var _aim_err_goal := Vector2.ZERO
var _aim_err_t := 0.0
var _aim_track := Vector3.ZERO # lagged aim point (world)
var _aim_for = null # untyped: may be freed. Target the wobble was rolled for
var _repath_t := 0.0
var _burst_left := 0
var _burst_pause := 0.4
var _home := Vector3.ZERO
var _target: Player
var _retarget_t := 0.0
var _wants_move := false
var _stuck_t := 0.0
var _stuck_pos := Vector3.ZERO
var _stuck_pulse := false # set for the tick that noticed no progress
var _unstick_left := 0.0
var _unstick_dir := Vector3.ZERO
## What the bot is doing this tick. One value replaces `_in_fight` and the hunt/direct chase, which
## used to be two booleans that could contradict each other, and it is what `_tick_tricks` reads when
## it decides whether closing on the target is worth a slide.
enum State { IDLE, PATROL, OBJECTIVE, HUNT_FLANK, HUNT_DIRECT, FIGHT, RETREAT, COVER, RC }
## Which way the current chase goes. It is only ever read by the hunt, never by what the bot does this
## tick: an interruption on the way (a cover reload, a CTF objective, the RC-XD) leaves it alone, so the
## chase comes back the way it went. A new target, a retreat or a fresh fight puts it back on the flank.
enum Route { FLANK, DIRECT }
var state: State = State.IDLE
var _route: Route = Route.FLANK
## #272: line of sight, answered once per `los_ttl` physics ticks per enemy. See `_can_see()`.
var _los: Dictionary = {} # instance id -> {"vis": bool, "point": Vector3, "frame": int}
## How many physics ticks a line-of-sight answer stays valid. The measured trade-off (16 bots, 120
## ticks, `tools/check_bot_perf`, two runs): 1 tick = 10-15% fewer rays, 2 = 33%, 4 = 50-66%,
## 6 = 53-67%, 9 = 59-77%. Six ticks is 0.1 s at 60 Hz - under the profile's own acquire time
## (0.28 s), so a bot never reacts to a stale answer faster than it reacts to anything, and it keeps
## the >=50% goal out of reach of run-to-run noise.
var los_ttl := 6
## Bounds the cache: a pawn that respawns gets a new instance id, so entries are pruned by size too.
const LOS_CACHE_MAX := 64
## Rays fired by `_can_see()`. Only counted while `count_rays` is on, which is what
## `tools/check_bot_perf` flips: production should not pay for a counter nobody reads.
static var los_rays := 0
static var count_rays := false
var los_cache := true
## #267: this bot's character (aggressive / holder / chaos), from `data/bots/*.tres`. Difficulty is
## how good it is; this is what it wants to do. Set in `setup()`, stable across a respawn.
var style: BotStyle
## #270: the authored route being followed, if any - {"kind", "points"} plus a cursor. A route is a
## plan (a wallrun alley, a slide chain); it is dropped the moment it stops making progress.
var _surf_cd := 0.0 # #150: BotHunt only rolls for a surf ride when this is out
var _surf_lean := false # #150: BotSurf holds the strafe into the ramp while sinking
var _hint: Dictionary = {}
var _hint_i := 0
var _hint_pos := Vector3.ZERO
var _hint_t := 0.0
## A slide route presses crouch exactly once, at the start of the route: every tick would keep the
## bot crouched (slow) without ever gaining the speed that starts the slide.
var _hint_pressed := false
## #267/#250: this bot's own roll series, seeded by slot, so a test run can replay a character.
## Every gameplay draw below comes from this generator, never from the global one. The global
## generator is shared with presentation (gun pitch, camera shake, particles, footsteps), whose draw
## count varies per run — that made bot play non-deterministic run to run (#404) even with a fixed
## seed and a fixed fps.
var rng := RandomNumberGenerator.new()
## How long this character has wanted to shoot but did not have the angle yet (#267 slice 2).
var _flank_wait := 0.0
const FLANK_SIGHT_GRACE := 0.8 # s (#382): a shorter loss of sight keeps the flanker's patience
var _flank_lost := 0.0 # s without sight, so a corner does not wipe the flanker's patience (#382)
var _flank_base := 0.0 # peer slot on the ring; restored when the target changes
var _flank_angle := 0.0 # radians around the enemy; hunt aims here before closing
var _flank_flipped := false # first stuck tries the other side before a direct chase
var _path_live := false # a target has been handed to the agent this chase
var _path_enemy := Vector3.ZERO # where the enemy stood when that path was built
var _force_repath := false
## #267 slice 2: a flanker this close is about to be shanked, so angle or not, it shoots. A ring point
## it has already reached is worth leaving - at a rate of `flank_switch_per_s` per second.
## #270: a route point counts as reached this close, and a route without HINT_STALL_DIST of progress
## inside HINT_STALL seconds is dropped - the issue's 0.6 s, so a broken route never hangs a bot.
const HINT_ARRIVE := 2.0
const HINT_STALL := 0.6
const HINT_STALL_DIST := 0.5
const SURF_ROLL_CD := 8.0 # s between two looks at a surf ride (#150)
const APPROACH_MAX := 14.0 # s to reach a surf route's start before giving it up
const FLANK_ARRIVE := 3.0 # m: close enough to the ring point that standing there is standing still
const FLANK_POINT_BLANK := 2.5
const FLANK_TURN := PI * 0.5
## Grenades: frags at mid range, a cooldown so they do not spam.
const NADE_MIN := 7.0
const NADE_MAX := 21.0
const NADE_COOLDOWN_MIN := 7.0
const NADE_COOLDOWN_MAX := 14.0
## Per character: `BotStyle.nade_chance` (#267). A holder never throws one.
const NADE_CHECK := 0.6
const NADE_ARC_STEPS := 8 # rays along the toss, only when a throw is about to happen
var _nade_cd := 3.0
var _nade_check := 0.0
## Scorestreaks: the same UAV (3) and RC-XD (5) the players earn. The RC is driven from here through
## the car's public input (the same call a remote driver's packets use); rc_xd.gd is unchanged.
const STREAK_USE_DELAY := 1.2 # beat between earning and using, so it reads as a choice
const RC_BLOW_R := 2.6 # detonate this close to an enemy
const RC_LAUNCH_MIN := 12.0 # only send the car at someone this far or farther (or out of sight)
var _streak_wait := 0.0
var _rc_repath := 0.0
var _rc_point := Vector3.ZERO
var _threat = null # untyped: may be freed. Pawn that last damaged us
var _threat_left := 0.0
var _hurt_retreat_left := 0.0
var _retreat_cd := 0.0
## #269: one hide spot for the current reload. Cleared when the mag is full again.
var _cover_live := false
var _cover_point := Vector3.ZERO
var _cover_flee := false
## Awareness (see Game.BOT_PROFILES: omni / memory / hear). A bot that is not omniscient only knows an
## enemy it saw, was shot by, or heard fire close by, and hunts the last place it knew them.
## #354: a shot this many physics ticks old still counts as heard at the next retarget. Simulation time,
## not the wall clock: at 60 Hz this is the old 1200 ms, but a long frame no longer makes a bot deaf and a
## seeded match plays out the same on a slow machine.
const HEAR_TICKS := 72
const HEAR_ERROR := 3.0 # m: where a shot seems to come from is off by up to this much
const SEARCH_ARRIVE := 3.0 # m: at the last known spot and nobody there: forget them
const PATROL_TIME := 10.0 # s: a patrol point is dropped after this long, reached or not
const PATROL_ARRIVE := 3.0
## instance id of an enemy -> {"pos": last known position, "left": seconds until it is forgotten}.
var _known := {}
var _patrol_point := Vector3.ZERO
var _patrol_t := 0.0
## Wall tricks (BotWall finds the wall from raycasts; Game.BOT_PROFILES `trick` is the chance per wall met).
## NONE -> jump toward a wall (AIR) -> wallrun (RUN) -> wall jump off at the end -> NONE.
enum Trick { NONE, AIR, RUN }
const TRICK_SCAN := 0.4 # s between wall scans while running the floor (1 ray fan each, up to 12 rays)
const TRICK_CD := 5.0 # s after a trick ends (done or failed) before the next one
const TRICK_SKIP_CD := 3.0 # s a bot leaves a wall alone after the dice said no (not re-rolled every scan)
const TRICK_MIN_SPEED := 9.0 # m/s flat: 0.82 of it must still reach WALLRUN_MIN_SPEED (6.5) along the wall
const TRICK_AIR_MAX := 0.9 # s in the air without a wallrun starting: give up and land
const TRICK_JUMP_AT := 0.9 # s of wallrun before the wall jump (the run itself lasts WALLRUN_TIME 1.25 s)
var _trick := Trick.NONE
var _trick_t := 0.0
var _trick_cd := 0.0
var _trick_scan_t := 0.0
var _trick_plan := {}
## #323: the grapple (BotGrapple). The rope itself is the pawn's own Grapple; this is only when to look
## for an anchor next and why the running pull was started.
var _grapple_scan := 0.0
var _grapple_why: int = 0 # BotGrapple.Why


func setup(p: Player, nav: NavigationAgent3D) -> void:
	pawn = p
	agent = nav
	style = BotStyle.for_peer(p.peer_id)
	_flank_wait = 0.0 # a new life starts with a clean patience clock
	# #267: one roll series per bot, seeded by slot. Deterministic per slot now; #250 makes it
	# deterministic per match by reseeding this at match start.
	rng.seed = absi(p.peer_id)
	# The name stays off the scoreboard (a player should not read the tactic off it), but a test run
	# has to be able to count characters, so it goes to the server log once per spawn.
	if p.is_bot and (Game.is_offline or Game.multiplayer.is_server()):
		print("[bot] %s is %s" % [p.name, style.display_name])
	_home = p.global_position
	_stuck_pos = p.global_position
	_strafe_sign = -1.0 if rng.randf() < 0.5 else 1.0
	# Stable ring slot so the squad does not file through one door.
	_flank_base = float(absi(p.peer_id) % 8) / 8.0 * TAU
	_flank_angle = _flank_base
	_burst_pause = rng.randf_range(0.25, 0.7)


## Hunt if no LOS, strafe+shoot if visible. Shotgun bots push closer than rifle.
func physics_tick(delta: float) -> void:
	if pawn == null:
		return
	if style == null:
		style = BotStyle.for_peer(pawn.peer_id) # a brain built by hand in a check has no character yet
	pawn.is_sprinting = false
	_retreat_cd = maxf(_retreat_cd - delta, 0.0)
	_threat_left = maxf(_threat_left - delta, 0.0)
	_hurt_retreat_left = maxf(_hurt_retreat_left - delta, 0.0)
	_tick_memory(delta)
	if _threat_left <= 0.0:
		_threat = null
	if pawn.is_dead:
		_known.clear() # a new life starts without knowing where anyone is
		_end_wall_trick() # nor halfway up a wall
		pawn.velocity = Vector3.ZERO
		return
	if Game.play_locked():
		BotGrapple.cancel(self)
		pawn.velocity.x = 0.0
		pawn.velocity.z = 0.0
		if not pawn.is_on_floor():
			pawn.velocity.y += float(pawn.get_gravity().y) * delta
		pawn.move_and_slide()
		return
	if pawn.is_lunging():
		BotGrapple.cancel(self)
		_move(delta)
		return
	_burst_pause = maxf(_burst_pause - delta, 0.0)
	_surf_cd = maxf(_surf_cd - delta, 0.0)
	_nade_cd = maxf(_nade_cd - delta, 0.0)
	if not pawn.is_on_floor():
		pawn.velocity.y += float(pawn.get_gravity().y) * delta
	else:
		pawn.velocity.y = 0.0
	if _drive_rc(delta):
		return
	BotNav.track_stuck(self, delta)
	var enemy := _pick_target(delta)
	_tick_streaks(delta, enemy)
	if pawn.is_grappling(): # #323: the rope is the plan until the pull ends (BotGrapple, in _move)
		BotGrapple.steer(self, enemy, delta)
		_move(delta)
		return
	# #150: low HP after a hit. Sprint out, then the flipped flank brings them back in.
	if _hurt_retreat_left > 0.0 and enemy != null:
		_set_state(State.RETREAT)
		var away := pawn.global_position - enemy.global_position
		away.y = 0.0
		if away.length_squared() < 0.01:
			away = -pawn.transform.basis.z
			away.y = 0.0
		away = away.normalized()
		_face_travel(away)
		_steer_to(pawn.global_position + away * 6.0, Player.SPRINT_SPEED, delta, false)
		_move(delta)
		return
	# #269: empty mag on Hard. Kept even after LOS breaks, or the hunt walks them back into the open
	# while the reload is still running. Easy and Medium fall through and reload where they stand.
	if enemy != null and _should_cover_reload(enemy):
		_set_state(State.COVER)
		_tick_cover_reload(enemy, delta)
		_move(delta)
		return
	_cover_live = false
	if BotDefuse.tick(self, enemy, delta): # #161: planting or defusing, standing still
		_set_state(State.OBJECTIVE)
		_move(delta)
		return
	var goal := CTF.bot_goal(Game, pawn) # #160: Vector3.INF outside CTF
	if goal == Vector3.INF:
		goal = BotDefuse.goal(Game, pawn) # #161: the bomb, the site, or the planted bomb
	if enemy == null or (goal != Vector3.INF and not _can_see(enemy)):
		_acquire_left = float(Game.bot_profile().acquire)
		if _stuck_pulse:
			BotNav.pick_unstick(self)
		if goal != Vector3.INF:
			_set_state(State.OBJECTIVE)
			_go_to_objective(goal, delta)
		elif _omniscient():
			_set_state(State.IDLE)
			_steer_to(_home, Player.WALK_SPEED, delta)
		else:
			_set_state(State.PATROL)
			_patrol(delta) # nobody known: look around instead of standing at the spawn
		_move(delta)
		return
	# Seen but out of weapon range (a shotgun bot at a window, the enemy across the street): sprint the
	# navmesh toward him instead of pushing straight at him into the wall.
	var out_of_range := pawn.global_position.distance_to(enemy.global_position) > BotAim.fight_range(self) + 4.0
	var seen := _can_see(enemy)
	var fighting := seen and not out_of_range
	if style.flank_only:
		_tick_flank_sight(seen, delta)
	if fighting and style.flank_only:
		fighting = _flank_aim_ok(enemy, delta) # #267: the flanker does not open fire from the front
	if fighting:
		_set_state(State.FIGHT)
		_acquire_left = maxf(_acquire_left - delta, 0.0)
		BotAim.fight(self, enemy, delta)
	else:
		_acquire_left = float(Game.bot_profile().acquire)
		# #270: an authored route beats the generic path while it lasts; without one (or when it is
		# dropped) the hunt below is exactly what it always was.
		if _hint.is_empty():
			BotHunt.try_pick_hint(self, enemy)
		if _hint.is_empty():
			BotHunt.hunt(self, enemy, delta)
		else:
			# A route is a hunt: left on FIGHT, the wall trick refused to start on it.
			_set_state(State.HUNT_DIRECT if _route == Route.DIRECT else State.HUNT_FLANK)
			BotHunt.follow_hint(self, enemy, delta)
	_move(delta)


## move_and_slide plus the same small step-up the players get (StepUp), so bots do not stall on a lip.
## Before it moves: slide, wallrun and dive, through the very same Movement code a human runs.
func _move(delta: float) -> void:
	if pawn.is_lunging():
		pawn.consume_lunge(delta)
		if not pawn.is_on_floor():
			pawn.velocity.y += float(pawn.get_gravity().y) * delta
		pawn.move_and_slide()
		return
	_tick_tricks(delta)
	BotSurf.before_move(pawn, delta) # #150: the player's surf physics, which a bot's move used to skip
	var pre := pawn.velocity
	var was_floor := pawn.is_on_floor()
	pawn.move_and_slide()
	StepUp.try_step(pawn, pre, was_floor, delta)
	BotSurf.after_move(pawn)


## The bot's keys for this tick. Sprint whenever it wants to move; crouch only for a slide or a dive.
## Movement reads these off the pawn, which is what lets it run for a bot at all (no keyboard here).
func _set_bot_input() -> void:
	pawn._in_sprint = true
	pawn._in_crouch = _crouch_hold > 0.0 or _crouch_press
	pawn._in_crouch_down = _crouch_press
	_crouch_press = false


## Slide into a fight, wallrun along a wall, dive at a target below. All three go through Movement, so a
## bot obeys exactly the same ranges, cooldowns and physics as the player.
func _tick_tricks(delta: float) -> void:
	BotTricks.tick(self, delta)


## Wall trick, one step per tick. Runs before the slide/dive keys and Movement.tick_wallrun, which do the
## actual wallrun (the same code a human runs); this only decides to jump at a wall, and when to jump off.
func _tick_wall_trick(delta: float, on_floor: bool, has_foe: bool) -> void:
	BotTricks.tick_wall_trick(self, delta, on_floor, has_foe)


## On the floor and sprinting along the path: a wall alongside the heading, and the dice, start a trick.
func _try_start_wall_trick() -> void:
	BotTricks.try_start_wall_trick(self)


## Keeps the horizontal velocity on the entry line (toward the wall) while the bot is in the air.
func _aim_into_wall() -> void:
	BotTricks.aim_into_wall(self)


func _end_wall_trick() -> void:
	BotTricks.end_wall_trick(self)


## Nearest enemy we can actually see; else the nearest one to hunt. Re-picked every RETARGET.
## Closest-only used to lock bots onto someone hidden behind a teammate (issue #1: the pile in the middle).
## #317 slice 7: target picking and the threat live in BotTarget; pawn_vitals and the brain call these.
func _pick_target(delta: float) -> Player:
	return BotTarget.pick(self, delta)


func note_threat(attacker: Player) -> void:
	BotTarget.note_threat(self, attacker)


func _valid_target(p) -> bool:
	return BotTarget.valid(self, p)


## Hard bots know where everyone is, through walls: how every bot played before awareness existed.
func _omniscient() -> bool:
	return BotSight.omniscient(self)


## Does this bot know where `e` is? Untyped like _valid_target: check validity first, the pawn may be freed.
func _knows(e) -> bool:
	return BotSight.knows(self, e)


## Where the bot thinks `e` is: the real spot when omniscient, else the last place it knew them.
## Callers must have checked `_knows(e)` first: with no memory entry this returns the real position, so
## asking about an enemy this bot does not know would read as seeing through walls.
func _goal_pos(e) -> Vector3:
	if not _omniscient():
		var k: Dictionary = _known.get(e.get_instance_id(), {})
		if not k.is_empty():
			return k["pos"] as Vector3
	return e.global_position


## Seen, shot by, or heard: the bot now knows `pos` for `secs` (default: the profile's memory).
func _remember(e, pos: Vector3, secs: float = -1.0) -> void:
	if _omniscient() or not is_instance_valid(e):
		return
	if secs < 0.0:
		secs = float(Game.bot_profile().memory)
	_known[e.get_instance_id()] = {"pos": pos, "left": secs}


## Nobody at the last known spot: drop them and make the next pick start fresh.
func _forget(e) -> void:
	if is_instance_valid(e):
		_known.erase(e.get_instance_id())
	if _target == e:
		_target = null
		_retarget_t = 0.0
		_drop_route()


## Memory fades; a freed pawn is dropped at once.
func _tick_memory(delta: float) -> void:
	for id in _known.keys():
		var k: Dictionary = _known[id]
		k["left"] = float(k["left"]) - delta
		if float(k["left"]) <= 0.0 or not is_instance_valid(instance_from_id(id)):
			_known.erase(id)


## Shots fired within the profile's `hear` radius give the shooter away, with a few metres of error.
func _listen(enemies: Array[Player]) -> void:
	if _omniscient():
		return
	var r := float(Game.bot_profile().hear)
	var now := Engine.get_physics_frames()
	for e in enemies:
		if now - e.last_shot_tick > HEAR_TICKS:
			continue
		if pawn.global_position.distance_to(e.global_position) > r:
			continue
		var err := Vector3(rng.randf_range(-HEAR_ERROR, HEAR_ERROR), 0.0, rng.randf_range(-HEAR_ERROR, HEAR_ERROR))
		_remember(e, e.global_position + err)


## The enemy closest to where we think they are (omniscient bots: the closest one, as before).
func _nearest_known(enemies: Array[Player]) -> Player:
	var best: Player = null
	var best_d := INF
	for e in enemies:
		if not _knows(e):
			continue
		var d := pawn.global_position.distance_squared_to(_goal_pos(e))
		if d < best_d:
			best_d = d
			best = e
	return best


## Nobody known: roam the navmesh. Random points leak nothing about where the enemy is.
func _patrol(delta: float) -> void:
	_patrol_t -= delta
	var here := pawn.global_position
	var flat := Vector2(here.x - _patrol_point.x, here.z - _patrol_point.z).length()
	if _patrol_t <= 0.0 or flat < PATROL_ARRIVE or _stuck_pulse:
		_patrol_t = PATROL_TIME
		_patrol_point = _random_nav_point()
	_go_to_objective(_patrol_point, delta)


## A random walkable point on the bot's navigation map. `Vector3.ZERO` means "the map had none" — a real
## point is never exactly the origin — and the caller then keeps its home.
func _random_nav_point() -> Vector3:
	if agent == null:
		return _home
	var p := NavigationServer3D.map_get_random_point(agent.get_navigation_map(), agent.navigation_layers, true)
	return p if p != Vector3.ZERO else _home


## No progress for STUCK_CHECK while trying to move. The caller decides: a new flank, or a nudge.
## The one place in the bot that writes `state`; the two check fixtures set the field directly.
## It also does the setup the new state needs and clears what belonged to the old one: a fight starts
## on a fresh sidestep with no hunt path left over, and every other state has no strafe commit to keep.
func _set_state(s: State) -> void:
	if s == state:
		return
	_strafe_hold = 0.0
	_strafe_pause = 0.0
	if s == State.FIGHT:
		_unstick_left = 0.0
		_drop_route()
	state = s


## Forget the route of this chase: the flank approach again, and no path from the old one.
## The peer keeps its flank side — a fresh fight does not re-roll it.
func _drop_route() -> void:
	_route = Route.FLANK
	_drop_path()


## No path handed to the agent; the next leg asks the navmesh again.
func _drop_path() -> void:
	_path_live = false
	_force_repath = true


## A whole new chase: the peer's own flank slot, no path, no stuck history.
## #317 slice 2: the hunt lives in BotHunt; bot_wall still asks the brain whether a route is a wallrun.
func _on_wall_route() -> bool:
	return BotHunt.on_wall_route(self)


func _reset_hunt() -> void:
	_flank_wait = 0.0 # a new target has not yet earned a break-off shot
	# A route to the old target says nothing about the new one. A surf ride is the exception (#150):
	# bots re-pick targets far more often than a ride lasts, so it stays and BotHunt checks on every
	# tick that it still leads towards whoever the bot is after now.
	if StringName(_hint.get("kind", &"")) != &"surf":
		BotHunt.clear_hint(self)
	_drop_route()
	_flank_flipped = false
	_flank_angle = _flank_base
	_repath_t = 0.0


## #160: walk the navmesh to a CTF goal (flag, base). Repaths when the goal moves or every HUNT_REPATH.
func _go_to_objective(goal: Vector3, delta: float) -> void:
	_repath_t -= delta
	if agent and (_repath_t <= 0.0 or _path_enemy.distance_squared_to(goal) > 4.0):
		agent.target_position = goal
		_path_enemy = goal
		_repath_t = HUNT_REPATH
	var travel := goal - pawn.global_position
	if agent and not agent.is_navigation_finished():
		travel = agent.get_next_path_position() - pawn.global_position
	_face_travel(travel)
	_steer_to(goal, Player.SPRINT_SPEED, delta, true)


## Hard reloads out of sight. Easy and Medium do not: the flag lives on the difficulty profile.
func _seeks_cover() -> bool:
	return BotCover.seeks_cover(self)


## Empty or already reloading, and not close enough that a bash is the better use of the moment.
func _should_cover_reload(enemy: Player) -> bool:
	return BotCover.should_reload(self, enemy)


## The last round, inside RELOAD_HOLD_R. Shooting it is what would start the reload.
func _hold_last_round(dist: float) -> bool:
	return BotCover.hold_last_round(self, dist)


## Sprint to the hide spot chosen when the reload started. No spot: back to the enemy, same sprint.
func _tick_cover_reload(enemy: Player, delta: float) -> void:
	BotCover.tick_reload(self, enemy, delta)


## Nearest standable spot within COVER_R that the enemy's chest cannot see. The rays run once per
## reload, not per tick. A heading whose first step is a wall is skipped (`_side_open`). INF: flee.
func _pick_cover(enemy: Player) -> Vector3:
	return BotCover.pick(self, enemy)


func _cover_floor(space: PhysicsDirectSpaceState3D, spot: Vector3) -> bool:
	return BotCover.floor_ok(self, space, spot)


## Visible and in range. Sidestep in the open; do not ask the navmesh for a 2 m shuffle.
## Frag at a visible enemy in mid range. The pitch is solved so the arc lands near them before the fuse.
## A pitch whose arc hits the world (a ceiling, a lip, a door head) is refused, and the cooldown
## stays: the bot can try again on the next check instead of bouncing the frag into its own feet.
func _try_grenade(enemy: Player, dist: float, delta: float) -> bool:
	return BotGrenade.try_throw(self, enemy, dist, delta)


## Pitches that land within 2 m of the target, best error first. The +4 m/s is Grenade.initial_velocity.
func _grenade_pitches(from: Vector3, to: Vector3, d: float) -> Array[float]:
	return BotGrenade.pitches(self, from, to, d)


## Throw `pitch` if the arc is clear. False leaves the cooldown alone.
func _throw_pitched(from: Vector3, flat: Vector3, to: Vector3, pitch: float) -> bool:
	return BotGrenade.throw_pitched(self, from, flat, to, pitch)


## Eight rays along origin + v*t + ½gt², out to the target. Grenade.MASK, so a wall, a lip or an
## RC-XD blocks it. Pawns are excluded: the arc is aimed at one, and the fuse is a timer.
func _grenade_arc_clear(origin: Vector3, vel: Vector3, target: Vector3) -> bool:
	return BotGrenade.arc_clear(self, origin, vel, target)


## Banked UAV: use it after a short beat. Banked RC-XD: send it when the target is far or hidden.
## #317 slice 5: the streaks live in BotStreaks; the brain only keeps the state they update.
func _tick_streaks(delta: float, enemy: Player) -> void:
	BotStreaks.tick(self, delta, enemy)


func _drive_rc(delta: float) -> bool:
	return BotStreaks.drive_rc(self, delta)


## #317 slice 5: the flanker's patience and ring point live in BotFlank. The checks and the hunt call
## these three names, so they stay as thin wrappers.
func _tick_flank_sight(seen: bool, delta: float) -> void:
	BotFlank.tick_sight(self, seen, delta)


func _flank_aim_ok(enemy: Player, delta: float) -> bool:
	return BotFlank.aim_ok(self, enemy, delta)


func _flank_point(center: Vector3) -> Vector3:
	return BotFlank.point(self, center)


## Stuck on a hunt path: other side of the enemy, then straight at them, then a short nudge.
## #317 slice 3: stepping and probing live in BotNav; bot_cover and bot_wall still call these two.
func _steer_to(dest: Vector3, speed: float, delta: float, use_nav: bool = true) -> void:
	BotNav.steer_to(self, dest, speed, delta, use_nav)


func _side_open(dir: Vector3, reach: float = STRAFE_PROBE) -> bool:
	return BotNav.side_open(self, dir, reach)


## #317 slice 4: the gun lives in BotAim. bot_cover turns the body along its flee direction and
## bot_hunt keeps the aim warm, so both keep a thin wrapper.
func _face_travel(dir: Vector3) -> void:
	BotAim.face_travel(self, dir)


func _tick_aim_wobble(enemy: Player, delta: float) -> void:
	BotAim.tick_aim_wobble(self, enemy, delta)


## #317 slice 6: the sight probe and its cache live in BotSight; every slice and the checks call
## _can_see, so the name stays as a thin wrapper.
func _can_see(enemy: Player, fresh: bool = false) -> bool:
	return BotSight.can_see(self, enemy, fresh)


func _enemies_by_distance() -> Array[Player]:
	var out: Array[Player] = []
	for p in Game.players(): # #272
		if p == pawn or p.is_dead or p.is_queued_for_deletion():
			continue
		if not Game.is_enemy(p, pawn):
			continue
		out.append(p)
	var here := pawn.global_position
	out.sort_custom(func(a: Player, b: Player) -> bool:
		return here.distance_squared_to(a.global_position) < here.distance_squared_to(b.global_position)
	)
	return out
