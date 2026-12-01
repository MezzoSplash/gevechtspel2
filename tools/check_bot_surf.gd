extends Node
## #150: a bot surfs like a player. Drop a bot on Townhouses' roof ride (the start check_townhouses
## gives its test surfer) and run its real brain: it has to stay on the ramp for the ride and cash the
## speed strips, the same bar the map check sets for a player. Before #150 a bot's move had no surf
## physics at all and slid off the face in under half a second.
##   godot --headless res://tools/check_bot_surf.tscn
const RIDE_START := Vector3(-12.0, 10.4, 31.0) # check_townhouses RIDES["roof"]
const RIDE_VEL := Vector3(0, 0, -11.4)
const MIN_RIDE := 2.5 # s on the ramp, as for the player
const REACH_Z := -10.0 # and it has to get this far down the canal
const STRIP_SPEED := 13.5
var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _pawn(at: Vector3) -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = -1
	p.is_bot = true
	p.position = at
	p.set_physics_process(false)
	p.set_process(false)
	add_child(p)
	p.grenades = 0
	p._bot_brain = null
	return p


func _ready() -> void:
	Game.mode = Game.MODE_FFA
	Game.is_offline = true
	Game.map_id = &"townhouses"
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	for i in 4:
		await get_tree().physics_frame
	for sign in [1.0, -1.0]:
		await _ride(sign)
	print("BOT SURF CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _ride(sign: float) -> void:
	var start := Vector3(RIDE_START.x * sign, RIDE_START.y, RIDE_START.z * sign)
	var bot := _pawn(start)
	# Something to hunt at the far end of the ride, out of range, so the brain wants to go that way.
	var enemy := _pawn(Vector3(0.0, 0.5, -40.0 * sign))
	enemy.weapon.ammo = 0
	var brain := BotBrain.new()
	brain.setup(bot, null)
	for i in 4:
		await get_tree().physics_frame
	bot.weapon.equip_loadout(0)
	bot.global_position = start
	bot.velocity = Vector3(RIDE_VEL.x, RIDE_VEL.y, RIDE_VEL.z * sign)
	bot.rotation.y = atan2(-bot.velocity.x, -bot.velocity.z)
	brain._target = enemy
	brain._retarget_t = 1.0
	var dt := 1.0 / 60.0
	var ride := 0.0
	var top := 0.0
	var landed := 0
	for f in 360:
		bot.hp = Player.MAX_HP
		enemy.hp = Player.MAX_HP
		brain.physics_tick(dt)
		await get_tree().physics_frame
		if bot.is_surfing():
			ride += dt
		if OS.has_environment("RIDE_TRACE") and f % 6 == 0 and sign > 0.0:
			print("    bot t=%.2f pos=%s vel=%s surf=%s floor=%s lean=%s state=%s" % [f * dt, bot.global_position.snapped(Vector3.ONE * 0.1), bot.velocity.snapped(Vector3.ONE * 0.1), bot.is_surfing(), bot.is_on_floor(), brain._surf_lean, brain.state])
		top = maxf(top, Vector2(bot.velocity.x, bot.velocity.z).length())
		landed = landed + 1 if bot.is_on_floor() else 0
		if landed > 20 and f > 30:
			break
	var end := bot.global_position
	var team := "blue" if sign > 0.0 else "orange"
	_ok(ride >= MIN_RIDE and end.z * sign <= REACH_Z and top >= STRIP_SPEED,
		"%s roof ride: the bot surfs %.1f s, ends at z %.1f, top %.1f m/s (player bar: %.1f s, z <= %.0f, %.1f m/s)" % [
			team, ride, end.z * sign, top, MIN_RIDE, REACH_Z, STRIP_SPEED])
	bot.queue_free()
	enemy.queue_free()
	await get_tree().physics_frame
