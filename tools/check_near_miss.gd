extends Node
## #528 point 6: a round that passes close by your own head plays a whizz in 3D where it went by; a hit,
## your own shot, a far miss or a round that stops before you does not. At most NearMiss.MAX_PER_SEC a
## second, so an LMG burst or a shotgun blast does not spam. The clip is no louder than the radar lines.
##   godot --headless --path . res://tools/check_near_miss.tscn   → "NEAR MISS CHECK OK"
var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _pawn(pos: Vector3, id: int, bot := false) -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = id
	p.is_bot = bot
	p.name = ("bot%d" % -id) if bot else str(id)
	p.position = pos
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.weapon.set_process(false)
	return p


## Mean level of a 16-bit mono WAV file as written by tools/build_sfx.py (the import may compress it).
func _mean_db(path: String) -> float:
	var b := FileAccess.get_file_as_bytes(path)
	var at := 12
	while at + 8 <= b.size() and b.slice(at, at + 4).get_string_from_ascii() != "data":
		at += 8 + b.decode_u32(at + 4)
	var n := mini(b.decode_u32(at + 4), b.size() - at - 8) / 2
	var sum := 0.0
	for i in n:
		var v := b.decode_s16(at + 8 + i * 2) / 32768.0
		sum += v * v
	return 10.0 * log(sum / maxf(n, 1)) / log(10.0)


func _ready() -> void:
	var me := _pawn(Vector3.ZERO, 1)
	var bot := _pawn(Vector3(0, 0, -20), -1, true)
	for i in 3:
		await get_tree().physics_frame
	var nm := Game.near_miss
	_ok(nm != null and nm.is_inside_tree(), "Game.near_miss lives under Game")
	_ok(NearMiss.local_pawn() == me, "the local pawn is found")
	var head := me.head_point()
	var muzzle := Vector3(0, 1.5, -20)
	var t := 100.0
	# Right past the head, on to a wall far behind.
	var before := nm.played
	_ok(nm.on_shot(Vector3(0.6, 1.5, -20), Vector3(0.6, 1.5, 20), bot, me, t), "a round 0.6 m past the head whizzes")
	_ok(nm.last_point.distance_to(Vector3(0.6, head.y, 0)) < 0.1, "the whizz sits where the round went by")
	_ok(nm.last_point.x > 0.0, "a round on the right is heard on the right")
	t += 1.0
	_ok(nm.on_shot(muzzle, Vector3(-1.2, 1.9, 20), bot, me, t), "a round 1.2 m left of the head whizzes")
	_ok(nm.last_point.x < 0.0, "a round on the left is heard on the left")
	t += 1.0
	# No whizz.
	_ok(not nm.on_shot(muzzle, me.global_position + Vector3(0, 1.0, 0), bot, me, t), "a body hit does not whizz")
	t += 1.0
	_ok(not nm.on_shot(muzzle, head + Vector3(0, 0, -0.1), bot, me, t), "a headshot does not whizz")
	t += 1.0
	_ok(not nm.on_shot(Vector3(0, 1.0, -40), Vector3(0, 1.0, 0.5), bot, me, t),
			"a round that stops on your chest from behind cover does not whizz")
	t += 1.0
	_ok(not nm.on_shot(Vector3(3.0, 1.5, -20), Vector3(3.0, 1.5, 20), bot, me, t), "a round 3 m away does not whizz")
	t += 1.0
	_ok(not nm.on_shot(muzzle, Vector3(0.5, 1.5, -6), bot, me, t), "a round that stops in a wall before you does not whizz")
	t += 1.0
	_ok(not nm.on_shot(head + Vector3(0, 0, -0.3), Vector3(0.4, 1.5, -20), me, me, t), "your own shot does not whizz")
	t += 1.0
	# Rate cap: an LMG burst at 12 rounds a second, all past the head.
	var n := 0
	for i in 12:
		if nm.on_shot(muzzle, Vector3(0.5, 1.5, 20), bot, me, t + i / 12.0):
			n += 1
	_ok(n <= NearMiss.MAX_PER_SEC and n >= 3, "a 12-round LMG second whizzes %d times (max %d)" % [n, NearMiss.MAX_PER_SEC])
	t += 2.0
	n = 0
	for i in 8:
		if nm.on_shot(muzzle, Vector3(0.3 + i * 0.1, 1.5, 20), bot, me, t):
			n += 1
	_ok(n == 1, "eight shotgun pellets past the head whizz once (got %d)" % n)
	# Wired into the tracers that are drawn anyway: a bot's local shot and a networked one.
	nm._recent.clear() # from here on the node's own clock
	var count := nm.played
	WeaponFx.spawn_tracer(bot.weapon, muzzle, Vector3(0.7, 1.5, 20))
	_ok(nm.played == count + 1, "a bot's tracer past your head whizzes (WeaponFx.spawn_tracer)")
	await get_tree().create_timer(NearMiss.MIN_GAP + 0.05).timeout
	Combat.spawn_net_tracer(Game, muzzle, Vector3(-0.7, 1.5, 20), bot)
	_ok(nm.played == count + 2, "another player's tracer past your head whizzes (Combat.spawn_net_tracer)")
	await get_tree().create_timer(NearMiss.MIN_GAP + 0.05).timeout
	WeaponFx.spawn_tracer(me.weapon, head, Vector3(0.3, 1.5, -20))
	_ok(nm.played == count + 2, "your own tracer does not whizz")
	me.is_dead = true
	_ok(not nm.on_shot(muzzle, Vector3(0.6, 1.5, 20), bot, null, t + 10.0), "no whizz while you are dead")
	me.is_dead = false
	# Level: an SFX, not louder than the radar lines.
	var db := _mean_db("res://assets/sounds/whizz.wav")
	var radar := _mean_db("res://assets/sounds/radar_friendly.wav")
	_ok(db <= radar + 0.5, "whizz.wav at %.1f dB mean, radar lines at %.1f dB" % [db, radar])
	_ok(nm._voices[0].bus == &"SFX", "plays on the SFX bus")
	var credits := FileAccess.get_file_as_string("res://CREDITS.md")
	_ok(credits.contains("whizz.wav"), "CREDITS.md lists whizz.wav")
	print("NEAR MISS CHECK OK" if fails == 0 else "NEAR MISS CHECK FAILED (%d)" % fails)
	get_tree().quit(1 if fails else 0)
