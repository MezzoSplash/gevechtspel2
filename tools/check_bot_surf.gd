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
	_routes_file()
	for r in _surf_routes():
		await _route(r)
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


## Townhouses ships its two roof rides as surf routes, and the loader keeps them: the first point is
## walkable deck, the rest lie on the ramp (a surf slope, which a wallrun route may never have).
func _routes_file() -> void:
	var space := get_viewport().world_3d.direct_space_state
	var all := BotRoutes.from_file(space, "res://data/bot_routes/townhouses.json")
	var surf := all.filter(func(r: Dictionary) -> bool: return StringName(r["kind"]) == &"surf")
	_ok(surf.size() == 2, "the loader keeps both Townhouses surf routes (%d)" % surf.size())
	# Same floor (#150/#270): a route that starts on the deck is not picked from the street under it.
	var deck_start: Vector3 = surf[0]["points"][0] if not surf.is_empty() else Vector3.ZERO
	var under := Vector3(deck_start.x, 0.0, deck_start.z)
	var far_goal := Vector3(deck_start.x, 0.0, deck_start.z - 60.0 * signf(deck_start.z))
	_ok(BotRoutes.pick(space, surf, under, far_goal).is_empty(), "a route on the deck is not picked from the street below it")
	_ok(not BotRoutes.pick(space, surf, deck_start + Vector3(0, 0.2, 0), far_goal).is_empty(), "but it is from the deck")
	_ok(not BotRoutes.pick_surf(surf, deck_start + Vector3(-8.0 * signf(deck_start.x) * -1.0, 0.2, 0), far_goal).is_empty(),
		"and a hunt a few metres away walks to it for the ride")


func _surf_routes() -> Array:
	var space := get_viewport().world_3d.direct_space_state
	return BotRoutes.from_file(space, "res://data/bot_routes/townhouses.json").filter(
		func(r: Dictionary) -> bool: return StringName(r["kind"]) == &"surf")


## The whole ride from the deck: the bot runs to the edge, jumps onto the ramp's low edge, holds on
## and surfs it down. The route is pinned on the brain, as in check_bot_route, and the tick is the
## route-following part only (gravity, follow_hint, the move): whether a bot fights or rides first is
## the brain's call and depends on its gun, which a fresh user:// hands out differently.
func _route(r: Dictionary) -> void:
	var pts: Array = r["points"]
	var start: Vector3 = pts[0]
	var dir := signf(start.z)
	var bot := _pawn(start + Vector3(0, 0.3, 0))
	var enemy := _pawn(Vector3(0.0, 0.5, -44.0 * dir))
	enemy.weapon.ammo = 0
	var brain := BotBrain.new()
	brain.setup(bot, null)
	for i in 4:
		await get_tree().physics_frame
	bot.weapon.equip_loadout(0)
	bot.global_position = start + Vector3(0, 0.3, 0)
	bot.velocity = Vector3.ZERO
	brain._target = enemy
	brain._retarget_t = 1.0
	brain._hint = r.duplicate(true)
	brain._hint_i = 1
	brain._hint_pos = bot.global_position
	brain._hint_t = 0.0
	var dt := 1.0 / 60.0
	var ride := 0.0
	var best_z := start.z * dir
	for f in 420:
		if brain._hint.is_empty():
			break
		if not bot.is_on_floor():
			bot.velocity.y += float(bot.get_gravity().y) * dt
		else:
			bot.velocity.y = 0.0
		BotHunt.follow_hint(brain, enemy, dt)
		brain._move(dt)
		await get_tree().physics_frame
		if bot.is_surfing():
			ride += dt
		best_z = minf(best_z, bot.global_position.z * dir)
	for f in 120: # the route may end mid-ramp: the ride goes on under the bot's own steering
		if not bot.is_surfing():
			break
		bot.velocity.y += float(bot.get_gravity().y) * dt
		BotSurf.steer(brain, dt)
		brain._move(dt)
		await get_tree().physics_frame
		ride += dt
		best_z = minf(best_z, bot.global_position.z * dir)
	var side := "blue" if dir > 0.0 else "orange"
	_ok(ride >= 1.5 and best_z <= 0.0, "%s surf route from the deck: %.1f s on the ramp, down to z %.1f (needs 1.5 s and z <= 0)" % [side, ride, best_z])
	bot.queue_free()
	enemy.queue_free()
	await get_tree().physics_frame
