extends "res://tools/_check_base.gd"
## One of the two clients of tools/net_streaks.sh (#617, #618), `-- port=N role=user|foe`, in FFA.
## The user calls in a UAV and puts a Crystal Shield on; the server wears it down. The foe watches that
## and then starts a Blackout, which the user must feel: UAV gone, minimap dark, a new UAV only visible
## once the 20 s are over.
const STEP := 0.05
var _me: Player
var _role := ""


func _ready() -> void:
	var port := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			port = int(a.substr(5))
		elif a.begins_with("role="):
			_role = a.substr(5)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("localhost")
	menu.set_host_port(port)
	menu.connect_pressed.emit()
	# The first join restarts the round: wait for that freeze, then for both players in a live round.
	await _until(func() -> bool: return Game.play_locked() and Game.players().size() == 2, 30.0)
	var live := await _until(_both_alive, 30.0)
	_ok(live, "both players are in a live round")
	if live:
		await get_tree().create_timer(1.0).timeout
		if main.class_select != null and main.class_select.is_open():
			main.class_select.close_silently()
		Game.pause_open = false
		_me = Game.player_for_peer(multiplayer.get_unique_id())
		if _role == "user":
			await _user()
		else:
			await _foe()
	print("NET STREAKS (%s) %s (%d failures)" % [_role, "OK" if fails == 0 else "FAILED", fails])
	finish()


func _user() -> void:
	await _fire(&"uav")
	_ok(await _until(func() -> bool: return Game.radar_left > 0.0 and _drones() == 1, 5.0), "the UAV flies")
	await _fire(&"shield")
	_ok(await _until(func() -> bool: return is_equal_approx(_me.armour, 50.0), 5.0), "the shield gives 50 armour")
	await _wear(_me)
	_ok(await _until(func() -> bool: return Blackout.hits(Game, _me), 10.0), "the foe's Blackout arrives")
	var from := Time.get_ticks_msec()
	_ok(await _until(func() -> bool: return Game.radar_left <= 0.0 and _drones() == 0, 1.0), "and took the UAV down")
	await get_tree().create_timer(3.0).timeout
	await _fire(&"uav")
	_ok(await _until(func() -> bool: return Game.radar_left > 0.0 and _drones() == 1, 5.0), "a new UAV flies meanwhile")
	_ok(Blackout.hits(Game, _me), "with the minimap still dark")
	await _until(func() -> bool: return not Blackout.hits(Game, _me), 25.0)
	var took := (Time.get_ticks_msec() - from) / 1000.0
	_ok(absf(took - Blackout.TIME) < 0.5, "for 20 s (%.1f)" % took)
	_ok(Game.radar_left > 0.0, "and then the UAV shows (%.1f s left)" % Game.radar_left)


func _foe() -> void:
	var them := Game.players().filter(func(p: Player) -> bool: return p != _me)[0] as Player
	_ok(await _until(func() -> bool: return _drones() == 1, 15.0), "the foe sees the UAV in the air")
	_ok(await _until(func() -> bool: return CrystalShield.for_owner(them.peer_id) != null, 15.0), "and the shield go up")
	await _wear(them)
	await get_tree().create_timer(1.0).timeout
	await _fire(&"blackout")
	_ok(await _until(func() -> bool: return Game.blackouts.has(_me.peer_id), 5.0), "the Blackout starts")
	_ok(await _until(func() -> bool: return _drones() == 0, 1.0), "the enemy UAV comes down")
	_ok(not Blackout.hits(Game, _me), "the owner keeps the minimap")
	await get_tree().create_timer(21.0).timeout # stay in the match until the user is done
	_ok(Game.blackouts.is_empty(), "it ended here too")


## Both screens: whole, 15 off, broken by 60.
func _wear(p: Player) -> void:
	_ok(_ring(p) == 10, "ten shards round the body (%d)" % _ring(p))
	_ok(await _until(func() -> bool: return is_equal_approx(CrystalShield.left_of(p), 35.0), 6.0), "15 damage leaves 35 (%.0f)" % CrystalShield.left_of(p))
	_ok(_ring(p) == 7 and is_equal_approx(p.armour, 35.0), "and seven shards (%d)" % _ring(p))
	_ok(await _until(func() -> bool: return CrystalShield.for_owner(p.peer_id) == null, 6.0), "60 more breaks it")
	await get_tree().process_frame
	_ok(_ring(p) == 0 and p.armour == 0.0 and roundi(p.hp) == 75, "and takes 25 HP (%.0f left)" % p.hp)


func _fire(id: StringName) -> void:
	Game.request_streak_choice.rpc_id(1, [String(id)])
	await get_tree().create_timer(0.5).timeout
	Game.request_streak.rpc_id(1, 0) # sent, not called: a plain call would run here


func _both_alive() -> bool:
	return Game.players().size() == 2 and not Game.play_locked() and Game._round_active \
			and Game.players().all(func(p: Player) -> bool: return not p.is_dead)


func _until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if done.call():
			return true
		await get_tree().create_timer(STEP).timeout
	return done.call()


func _drones() -> int:
	return get_tree().get_nodes_in_group("uav_drone").filter(func(d: UavDrone) -> bool: return d._falling < 0.0).size()


func _ring(p: Player) -> int:
	var ring := p.get_node_or_null("CrystalShieldRing")
	return 0 if ring == null else ring.get_children().filter(func(n: Node3D) -> bool: return n.visible).size()
