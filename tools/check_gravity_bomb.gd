extends "res://tools/_check_base.gd"
## Gravity Bomb (#620): thrown along the look, held by the first floor, pulls enemies with a free line in
## for 2 s and goes off. Never the thrower or a teammate, nothing through a wall, gone in the void.
##   godot --headless --path . res://tools/check_gravity_bomb.tscn
const PAWN := preload("res://scenes/player.tscn")
const SPOT := Vector3(0, 0, -10)

var _me: Player
var _foe: Player
var _shy: Player # behind the wall; -5 is a bot that brings the Gravity Bomb
var _far: Player # out of reach


func _ready() -> void:
	Game.is_offline = true
	Game.round_frozen = false
	Game.mode = Game.MODE_FFA
	await get_tree().physics_frame
	_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	_box(Vector3(3, 2, -10), Vector3(0.6, 4, 12)) # a wall east of the spot
	_me = _pawn(1, Vector3(0, 0.02, 10))
	_foe = _pawn(-1, Vector3(-5, 0.02, -10))
	_shy = _pawn(-5, Vector3(4.5, 0.02, -10))
	_far = _pawn(-3, Vector3(-7.6, 0.02, -10))
	await _ticks(3)
	Game.streak_choices[1] = [&"uav", &"gravity", &"los"]

	await _throw()
	await _pull()
	await _blast()
	await _sides()
	await _stand_or_run()
	await _over()
	await _bots()
	_names()
	print("GRAVITY BOMB CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


func _throw() -> void:
	Game.round_frozen = true
	_ok(not _fire() and _bomb() == null, "a frozen round: no throw, and the charge stays")
	Game.round_frozen = false
	_me._yaw = 0.0
	_me._pitch = -0.1
	await _ticks(2)
	_ok(_fire(), "the key throws it and spends the charge")
	var b := _bomb()
	var from := b.global_position
	await _ticks(10)
	var way := b.global_position - from
	_ok(way.z < -1.5 and absf(way.x) < 0.1, "along the look (%s)" % way)
	_ok(b.phase == GravityBomb.Phase.FLY and _foe.global_position.x < -4.99, "nothing pulls while it flies")
	await _landed(b)
	_ok(b.phase == GravityBomb.Phase.PULL and absf(b.global_position.y) < 0.05, "the first floor holds it (%s)" % b.global_position)
	Game.clear_radar()
	# Against the wall: it comes back and lands on this side.
	b = _put(1, Vector3(1, 1.5, -10), Vector3(14, 2, 0))
	await _landed(b)
	_ok(b.phase == GravityBomb.Phase.PULL and b.global_position.x < 2.7, "a wall sends it back (%s)" % b.global_position)
	Game.clear_radar()
	# Next to the map: gone, no blast.
	b = _put(1, Vector3(60, 1, 60), Vector3(1, 0, 0))
	_heal()
	for _i in 400:
		if _bomb() == null:
			break
		await get_tree().physics_frame
	_ok(_bomb() == null and Game.hp_of(_foe) == Player.MAX_HP, "in the void it disappears without a blast")


func _pull() -> void:
	_heal()
	_me.global_position = SPOT + Vector3(0, 0.02, 5) # the thrower stands in reach
	await _ticks(2)
	_ok(GravityBomb.claim_extra(_foe) == 0.0, "no extra room before it")
	_down()
	await _ticks(10)
	_ok(_foe.global_position.x > -4.9 and _foe.global_position.x < -4.2, "it comes on softly (%.2f m)" % _foe.global_position.distance_to(SPOT))
	await _ticks(75)
	_ok(_foe.global_position.distance_to(SPOT) < 0.7, "an enemy at 5 m is in the middle (%.2f m)" % _foe.global_position.distance_to(SPOT))
	_ok(_shy.global_position.x > 4.45, "one behind the wall stays (%.2f)" % _shy.global_position.x)
	_ok(_far.global_position.x < -7.55, "one at 7.6 m stays (%.2f)" % _far.global_position.x)
	_ok(absf(_me.global_position.z + 5.0) < 0.05, "the thrower stays (%.2f)" % _me.global_position.z)


func _blast() -> void:
	_heal()
	await _gone()
	_ok(_foe.is_dead, "2 s after the landing an enemy in the middle dies")
	_ok(Game.hp_of(_shy) == Player.MAX_HP, "the wall also stops the blast")
	_ok(not _me.is_dead and Game.hp_of(_me) < Player.MAX_HP, "the own blast does hurt the thrower (%.0f)" % Game.hp_of(_me))
	_foe.queue_free() # its respawn would come in the middle of the next one
	await get_tree().process_frame
	_foe = _pawn(-4, Vector3(-5, 0.02, -10))
	_me.global_position = Vector3(0, 0.02, 10)


func _sides() -> void:
	Game.mode = Game.MODE_TDM
	_me.team_id = 0
	_foe.team_id = 0
	_heal()
	_down()
	await _ticks(60)
	_ok(_foe.global_position.x < -4.95, "a teammate is not pulled")
	_foe.team_id = 1
	await _ticks(30)
	_ok(_foe.global_position.x > -4.5, "an enemy in the same spot is")
	Game.clear_radar()
	Game.mode = Game.MODE_FFA


## The other way round: the bot throws, I am in it, on the open side.
func _stand_or_run() -> void:
	_foe.global_position = Vector3(-20, 0.02, 20)
	_shy.global_position = Vector3(20, 0.02, 20)
	for run in [false, true]:
		_heal()
		_me.global_position = Vector3(-10, 0.02, 5) + Vector3(0, 0, 5)
		_me.velocity = Vector3.ZERO
		_me._yaw = PI # away from it
		_me.rotation.y = PI
		_me._pitch = 0.0
		await _ticks(3)
		var b := _put(-4, Vector3(-10, 0.3, 5), Vector3.ZERO)
		await _landed(b)
		if run:
			await _ticks(18) # 0.3 s to notice
			Input.action_press("move_forward")
			Input.action_press("sprint")
		await _ticks(20)
		if not run:
			_ok(_me.velocity.length() < 0.3, "the pull leaves the own speed alone (%.2f)" % _me.velocity.length())
		await _gone()
		Input.action_release("move_forward")
		Input.action_release("sprint")
		if run:
			_ok(not _me.is_dead and Game.hp_of(_me) > 80.0, "who sprints off from 5 m gets away (%.0f hp)" % Game.hp_of(_me))
		else:
			_ok(_me.is_dead, "who stands still at 5 m dies")
			for _i in 600:
				if not _me.is_dead:
					break
				await get_tree().physics_frame
			await _ticks(5)


func _over() -> void:
	_heal()
	_foe.global_position = Vector3(-5, 0.02, -10)
	_down()
	await _ticks(5)
	_ok(_bomb() != null, "one is down")
	Game.clear_radar()
	_heal()
	await _ticks(150)
	_ok(_bomb() == null and Game.hp_of(_foe) == Player.MAX_HP, "a round end takes it away without a blast")
	_down()
	await _ticks(5)
	GravityBomb.abort_for(1)
	_ok(_bomb() == null, "so does the thrower leaving")
	_foe.global_position = Vector3(-5, 0.02, -10)
	_down()
	_heal()
	_me.apply_hit(_me.global_position, Vector3.UP, 500.0, false, -4, &"rifle")
	_ok(_me.is_dead and _bomb() != null, "the thrower dies")
	await _gone()
	_ok(_foe.is_dead, "but it goes off anyway")
	# The room for the claims of a player who is moved elsewhere: theirs, near it, and not for long.
	_far.is_bot = false
	_far.set_physics_process(false)
	_far._spawn_protect = 0.0
	Game.set_hp(_far, Player.MAX_HP)
	_far.global_position = Vector3(-6, 0.02, -10)
	_down()
	await _ticks(5)
	var room := GravityBomb.claim_extra(_far)
	_ok(room > GravityBomb.PULL_EDGE and room <= GravityBomb.PULL_CORE, "a pulled player's claims get %.1f m/s more" % room)
	_ok(GravityBomb.claim_extra(_shy) == 0.0, "nobody else's do")
	GravityBomb._live.values()[0]._end(false)
	await get_tree().create_timer(GravityBomb.ROOM_MS / 1000.0 + 0.1).timeout
	_ok(GravityBomb.claim_extra(_far) == 0.0, "and it ends right after")
	_far.is_bot = true


func _bots() -> void:
	var b := BotBrain.new()
	b.pawn = _shy
	_shy.global_position = Vector3(-20, 0.02, 20)
	_far.global_position = Vector3(-20, 0.02, 8)
	await _ticks(2)
	var dir := BotGrenade.aim(b, _far, GravityBomb.RADIUS + 1.0)
	_ok(dir != Vector3.ZERO, "a bot finds an arc to an enemy at 12 m")
	Game.streak_charges[-5] = Game.CHARGE_GRAVITY
	Game.try_activate_streak(-5, 1, dir)
	var bomb := _bomb()
	_ok(bomb != null and Game.streak_charges[-5] == 0, "and throws it")
	if bomb:
		await _landed(bomb)
		_ok(bomb.global_position.distance_to(_far.global_position) < 3.0, "next to them (%.1f m)" % bomb.global_position.distance_to(_far.global_position))
	Game.clear_radar()
	_far.global_position = Vector3(-20, 0.02, 15)
	await _ticks(1)
	_ok(BotGrenade.aim(b, _far, GravityBomb.RADIUS + 1.0) == Vector3.ZERO, "not at 5 m: that is their own blast")
	var picks := {}
	var valid := true
	for id in range(-24, 0):
		var ids := StreakDefs.bot_ids(id)
		valid = valid and StreakDefs.sanitize(ids) == ids and ids == StreakDefs.bot_ids(id)
		for s: StringName in ids:
			picks[s] = int(picks.get(s, 0)) + 1
	_ok(valid, "every bot has a valid, fixed choice")
	_ok(int(picks.get(&"gravity", 0)) > 0 and int(picks.get(&"rcxd", 0)) > 0, "some bring this one, some the RCXplodie (%s)" % picks)
	_ok(not picks.has(&"meteor") and not picks.has(&"blackout"), "none a Meteor or a Blackout")


func _names() -> void:
	_ok(Game.weapon_display_name(&"gravity") == StreakDefs.name_of(&"gravity"), "the kill has the streak's name")
	_ok(KillFeed.ICONS.has(&"gravity"), "and an icon in the kill feed")
	_ok(Style.detect({"weapon": &"gravity"}) == [Style.GRAVITY] and Style.POINTS.has(Style.GRAVITY) and Style.LABELS.has(Style.GRAVITY), "and is a style kill")
	_ok(StreakDefs.sanitize(["uav", "gravity", "los"]) == [&"uav", &"gravity", &"los"], "it can be picked")
	_ok(StreakDefs.sanitize(["meteor", "gravity"]) == StreakDefs.default_ids(), "not next to the Meteor")


func _fire() -> bool:
	Game.streak_charges[1] = Game.CHARGE_GRAVITY
	Game.try_activate_streak(1, 1)
	return Game.streak_charges[1] == 0


## One of mine that comes straight down on the spot.
func _down() -> void:
	_put(1, SPOT + Vector3.UP * 0.1, Vector3.ZERO)


func _put(by: int, from: Vector3, vel: Vector3) -> GravityBomb:
	GravityBomb._seq += 1
	return GravityBomb.begin(GravityBomb._seq, by, 0, from, vel)


func _bomb() -> GravityBomb:
	return GravityBomb._live.values()[0] if not GravityBomb._live.is_empty() else null


func _landed(b: GravityBomb) -> void:
	for _i in 300:
		if not is_instance_valid(b) or b.phase != GravityBomb.Phase.FLY:
			return
		await get_tree().physics_frame


func _gone() -> void:
	for _i in 300:
		if _bomb() == null:
			return
		await get_tree().physics_frame


func _heal() -> void:
	for p in [_me, _foe, _shy, _far]:
		p._spawn_protect = 0.0
		if not p.is_dead:
			Game.set_hp(p, Player.MAX_HP)


func _ticks(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _pawn(id: int, at: Vector3) -> Player:
	var p := PAWN.instantiate() as Player
	p.name = str(id)
	p.peer_id = id
	p.is_bot = id < 0
	p.position = at
	add_child(p)
	if id < 0:
		p._bot_brain = null
	return p


func _box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = at
	add_child(b)
