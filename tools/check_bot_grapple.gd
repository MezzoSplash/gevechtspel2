extends Node
## #323: bots use the grapple (scripts/bot_grapple.gd), headless, on test geometry far above any map.
## The tunables (Easy never, the wallrun ladder, the characters that leave on a rope), the two anchor
## finders and their refusals, and a real bot pawn in the real tick order: it fires at a found anchor,
## is pulled, lets go on the high ground, publishes MOVE_GRAPPLE / grappling / grapple_at, and keeps
## COOLDOWN (and a cooldown a miss left). Then the rope in a bot's pose on another screen.
##   godot --headless --path . res://tools/check_bot_grapple.tscn   → "BOT GRAPPLE CHECK OK"
var fails := 0
var failed: Array[String] = []
const BASE := Vector3(0, 300, 0)
const ROOF := 6.0 # m: the roof the enemy stands on, above BASE
const LEDGE := 3.0 # m: the platform the escape lands on, above BASE
const NEAR_Z := -3.0 # m: where the HIGH bot stands (12 m short of the face at z = -15)


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1
		failed.append(msg)


func _box(center: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var s := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	s.shape = sh
	b.add_child(s)
	add_child(b)
	b.global_position = center


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _pawn(peer: int, at: Vector3) -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = peer
	p.is_bot = true
	p.position = at
	p.set_physics_process(false)
	p.set_process(false)
	add_child(p)
	p.grenades = 0
	return p


func _ready() -> void:
	_tunables()
	# The street (x -40..40, z -15..40) and, north of it, a building: walls up to ROOF, a roof from z = -15
	# to -35 and a tall block standing on the roof from z = -22 (what stands behind them: the anchor).
	_box(BASE + Vector3(0, -0.5, 12.5), Vector3(80, 1, 55))
	_box(BASE + Vector3(0, ROOF * 0.5 - 0.5, -25), Vector3(30, ROOF + 1.0, 20)) # roof top at ROOF
	_box(BASE + Vector3(0, ROOF + 5.0, -28.5), Vector3(30, 10, 13)) # face at z = -22
	# West of the street: a platform at LEDGE with a tall wall on it (the escape).
	_box(BASE + Vector3(-31, LEDGE * 0.5 - 0.5, 15), Vector3(18, LEDGE + 1.0, 20)) # x -40..-22
	_box(BASE + Vector3(-30.5, LEDGE + 7.0, 15), Vector3(1, 14, 20)) # face at x = -30
	# Far away: a wall standing over nothing (no floor to land on).
	_box(BASE + Vector3(400, 5, 0), Vector3(1, 30, 20))
	await _frames(3)
	await _finders()
	await _drive_high()
	await _pose_sync()
	_done()


## Stand `p` at `at` with is_on_floor() derived (only a move into the floor sets it).
func _place(p: Player, at: Vector3) -> void:
	p.global_position = at + Vector3.UP * 0.05
	p.velocity = Vector3.ZERO
	for i in 4:
		p.velocity = Vector3(0, -1, 0)
		p.move_and_slide()
	p.velocity = Vector3.ZERO


func _tunables() -> void:
	var easy: Dictionary = Game.BOT_PROFILES[Game.BOT_EASY]
	var med: Dictionary = Game.BOT_PROFILES[Game.BOT_MEDIUM]
	var hard: Dictionary = Game.BOT_PROFILES[Game.BOT_HARD]
	_ok(float(easy.grapple) == 0.0 and float(easy.grapple) < float(med.grapple) and float(med.grapple) < float(hard.grapple)
		and float(hard.grapple) <= 1.0, "grapple chance: Easy never, Medium sometimes, Hard most (<= 1)")
	_ok(float(med.grapple) == float(med.trick) and float(hard.grapple) == float(hard.trick),
		"the same chances per difficulty as the wallrun trick")
	var holder := BotStyle.by_id(&"holder")
	var flanker := BotStyle.by_id(&"flanker")
	var aggressive := BotStyle.by_id(&"aggressive")
	_ok(holder.grapple_escape > aggressive.grapple_escape and flanker.grapple_escape > aggressive.grapple_escape,
		"the holder and the flanker leave on a rope more than the brawler (%.1f, %.1f > %.1f)"
		% [holder.grapple_escape, flanker.grapple_escape, aggressive.grapple_escape])
	_ok(BotGrapple.MIN_DIST < Grapple.RANGE and BotGrapple.LAND_MIN_T > Grapple.CUT_GRACE,
		"an anchor fits between MIN_DIST and RANGE; a landing only counts after the lift-off")


func _finders() -> void:
	var p := _pawn(-5, BASE + Vector3(0, 0.2, 0))
	await _frames(2)
	var high := BASE + Vector3(0, ROOF, -18)
	_place(p, BASE + Vector3(0, 0, NEAR_Z))
	var plan := BotGrapple.plan_high(p, high)
	_ok(not plan.is_empty(), "HIGH: an enemy on the roof, %.0f m from the face: an anchor whose flight ends up there" % (-15.0 - NEAR_Z))
	if not plan.is_empty():
		var at: Vector3 = plan.point
		_ok(at.y >= high.y + 0.5 and at.z <= -21.9, "HIGH: the anchor is on what stands behind them, above their floor (+%.1f m)" % (at.y - high.y))
		_ok(float(plan.dist) >= BotGrapple.MIN_DIST and float(plan.dist) <= Grapple.RANGE + 0.01, "HIGH: within rope range (%.1f m)" % float(plan.dist))
	# The predictor is what refuses a flat rope: the lowest aim finds an anchor too, but its flight ends
	# against the face below the lip, so a steeper aim is the one fired.
	var eye := p.global_position + Vector3.UP * Grapple.LINE_FROM
	var low := Grapple.find_anchor(p.get_world_3d().direct_space_state, eye,
		high + Vector3.UP * BotGrapple.HIGH_AIMS[0] - eye, [p.get_rid()])
	if not low.is_empty() and not plan.is_empty():
		var flight := BotGrapple.predict(p.get_world_3d().direct_space_state, p.global_position, p.velocity,
			low.point, p.get_gravity(), p.is_on_floor(), [p.get_rid()])
		var end: Vector3 = flight[flight.size() - 1]
		_ok(end.y < high.y and (plan.point as Vector3).y > (low.point as Vector3).y + 1.0,
			"HIGH: the flat rope (+%.1f m) ends against the face, the steeper one is fired" % ((low.point as Vector3).y - high.y))
	else:
		_ok(false, "HIGH: the lowest aim finds an anchor too")
	_place(p, BASE + Vector3(0, 0, 12))
	_ok(BotGrapple.plan_high(p, high).is_empty(), "HIGH: from across the street the wall is out of rope range: refused")
	_place(p, BASE + Vector3(0, 0, -13))
	_ok(BotGrapple.plan_high(p, high).is_empty(), "HIGH: from under the face every aim hits the wall below the lip: refused")
	_place(p, BASE + Vector3(0, 0, NEAR_Z))
	_ok(BotGrapple.plan_high(p, BASE + Vector3(0, ROOF, 30)).is_empty(), "HIGH: nothing up there to hold on to: refused")

	_place(p, BASE + Vector3(-8, 0, 15))
	var esc := BotGrapple.plan_escape(p, Vector3.LEFT) # the enemy is east, the platform west
	_ok(not esc.is_empty(), "ESCAPE: away from the enemy and up, onto the platform's wall")
	if not esc.is_empty():
		var at: Vector3 = esc.point
		_ok(at.x <= -29.9 and at.y > p.global_position.y + 1.0, "ESCAPE: anchored on the wall, above the feet (x %.1f, +%.1f m)" % [at.x - BASE.x, at.y - p.global_position.y])
	_ok(BotGrapple.plan_escape(p, Vector3(0, 0, 1)).is_empty(), "ESCAPE: away into the open: nothing to hold, refused")
	_ok(BotGrapple.plan_escape(p, Vector3.ZERO).is_empty(), "ESCAPE: no direction: nothing")
	var path := BotGrapple.predict(p.get_world_3d().direct_space_state, BASE + Vector3(385, 10, 0), Vector3.ZERO,
		BASE + Vector3(399.5, 14, 0), p.get_gravity(), false, [p.get_rid()])
	_ok(is_nan(BotGrapple.floor_y(p.get_world_3d().direct_space_state, path[path.size() - 1], [p.get_rid()])),
		"ESCAPE: a wall over a drop ends over nothing (the floor test refuses it)")
	p.queue_free()


## A Hard bot on the street hunting an enemy on the roof, in the order the brain ticks: gravity, the
## tricks (where BotGrapple runs), the move.
func _drive_high() -> void:
	Game.bot_difficulty = Game.BOT_HARD
	var bot := _pawn(-1, BASE + Vector3(0, 0.2, NEAR_Z))
	var foe := _pawn(-2, BASE + Vector3(0, ROOF + 0.2, -18))
	var brain := BotBrain.new()
	brain.setup(bot, null)
	await _frames(4)
	_place(bot, BASE + Vector3(0, 0, NEAR_Z))
	_place(foe, BASE + Vector3(0, ROOF, -18))
	var dt := 1.0 / 60.0

	# A cooldown a miss left (or the last pull's) is kept: no pull while it runs.
	brain._target = foe
	brain.state = BotBrain.State.HUNT_DIRECT
	bot._grapple.cd = Grapple.MISS_COOLDOWN
	brain._grapple_scan = 0.0
	brain._tick_tricks(dt)
	_ok(not bot.is_grappling(), "no pull while the grapple's cooldown runs (%.2f s left)" % bot.grapple_cooldown())

	# Easy never fires, whatever the dice.
	Game.bot_difficulty = Game.BOT_EASY
	var easy_starts := 0
	for i in 40:
		bot._grapple.cd = 0.0
		brain._grapple_scan = 0.0
		brain._tick_tricks(dt)
		if bot.is_grappling():
			easy_starts += 1
			BotGrapple.cancel(brain)
	_ok(easy_starts == 0, "Easy never grapples (%d pulls in 40 looks)" % easy_starts)

	# Hard: the dice come up within a few looks; then the pull runs to the end.
	Game.bot_difficulty = Game.BOT_HARD
	var started := false
	for i in 60:
		bot._grapple.cd = 0.0
		brain._grapple_scan = 0.0
		brain.state = BotBrain.State.HUNT_DIRECT
		brain._tick_tricks(dt)
		if bot.is_grappling():
			started = true
			break
	_ok(started and brain._grapple_why == BotGrapple.Why.HIGH, "a Hard bot hunting someone on the roof fires the grapple (HIGH)")
	var fx_seen := false
	var synced := false
	var ticks := 0
	var top := bot.global_position.y
	var starts := 1
	var was := true
	var cd_at_end := -1.0
	for i in 240:
		if not bot.is_on_floor():
			bot.velocity.y += float(bot.get_gravity().y) * dt
		brain.state = BotBrain.State.HUNT_DIRECT
		brain._tick_tricks(dt)
		bot.move_and_slide()
		if bot.is_grappling():
			ticks += 1
			fx_seen = fx_seen or bot.move_fx == Player.MOVE_GRAPPLE
			synced = synced or (bot.grappling and bot.grapple_at.is_equal_approx(bot._grapple.anchor))
			if not was:
				starts += 1
		elif was and cd_at_end < 0.0:
			cd_at_end = bot.grapple_cooldown()
		was = bot.is_grappling()
		top = maxf(top, bot.global_position.y)
		if i > 100 and bot.is_on_floor() and not bot.is_grappling():
			break
	_ok(ticks >= 20, "the bot is pulled (%.2f s on the rope)" % (ticks * dt))
	_ok(fx_seen, "move_fx is MOVE_GRAPPLE while pulling (the body, the killcam and the style track see it)")
	_ok(synced, "grappling / grapple_at publish the rope")
	_ok(cd_at_end > 0.0, "the pull ended with the cooldown still running (%.2f s left)" % cd_at_end)
	_ok(starts == 1, "no second pull inside COOLDOWN (%d pulls)" % starts)
	_ok(bot.global_position.y >= BASE.y + ROOF - 0.3 and bot.is_on_floor(),
		"it lets go on the high ground (feet at +%.1f m, on the floor)" % (bot.global_position.y - BASE.y))
	_ok(not bot.grappling and bot.move_fx != Player.MOVE_GRAPPLE, "after letting go the rope and MOVE_GRAPPLE are off")

	# A round lock or a lunge drops the rope.
	bot.start_grapple(BASE + Vector3(0, ROOF + 4.0, -22))
	BotGrapple.cancel(brain)
	_ok(not bot.is_grappling() and not bot.grappling, "cancel drops the rope (round lock, lunge)")
	bot.queue_free()
	foe.queue_free()


## On another screen a bot's rope comes from its pose: entries 8 and 9. An older server's eight entries
## leave it alone.
func _pose_sync() -> void:
	var src := _pawn(-3, BASE + Vector3(10, 0.2, 10))
	var dst := _pawn(-4, BASE + Vector3(12, 0.2, 10))
	await _frames(2)
	var anchor := BASE + Vector3(10, ROOF + 4.0, -22)
	src.start_grapple(anchor)
	src.tick_grapple_pull(1.0 / 60.0, true)
	var e := MatchFlow.bot_pose_entry(src, 1000)
	_ok(e.size() == 10 and float(e[8]) > 0.5 and (e[9] as Vector3).is_equal_approx(anchor), "the bot pose carries the rope at 8 and 9")
	e[0] = dst.peer_id
	MatchFlow.apply_bot_poses(Game, [e])
	_ok(dst.grappling and dst.grapple_at.is_equal_approx(anchor), "a client copy of the bot draws the rope to the same anchor")
	var old := e.slice(0, 8)
	old[0] = dst.peer_id
	dst.grappling = false
	MatchFlow.apply_bot_poses(Game, [old])
	_ok(not dst.grappling, "an eight-entry pose (older server) leaves the rope off")
	src.queue_free()
	dst.queue_free()


func _done() -> void:
	print("BOT GRAPPLE CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	for m in failed:
		print("FAILED: %s" % m)
	get_tree().quit(1 if fails > 0 else 0)
