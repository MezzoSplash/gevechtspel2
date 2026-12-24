extends "res://tools/_check_base.gd"
## The client of tools/net_hit.sh (#628), `-- port=N rtt=<ms> fps=<n>`: how long after the shot does the
## hit sound start? The server decides whether it hits, so the ping is in there; anything on top of it is
## ours, and may be no more than a few frames.
const SHOTS := 40

var _port := 0
var _rtt := 0
var _fps := 60
var _fired := 0 # us
var _wrong_kind := 0
var _ms := PackedFloat32Array()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			_port = int(a.substr(5))
		elif a.begins_with("rtt="):
			_rtt = int(a.substr(4))
		elif a.begins_with("fps="):
			_fps = int(a.substr(4))
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("localhost")
	menu.set_host_port(_port)
	menu.connect_pressed.emit()
	var there := await _until(func() -> bool: return _me() != null and Game.players().size() == 2 \
			and _me().global_position.distance_to(Vector3(-14.0, 0.0, 28.0)) < 0.5 and not Game.play_locked(), 30.0)
	_ok(there, "in place in front of the bot")
	if there:
		await _measure()
	print("NET HIT %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


func _me() -> Player:
	return Game.player_for_peer(multiplayer.get_unique_id())


func _measure() -> void:
	Engine.max_fps = _fps
	Game.pause_open = false
	await get_tree().create_timer(2.5).timeout # past the spawn protection
	var w := _me().weapon
	Game.hit_confirmed.connect(func(_k: bool, _h: bool, kind: int) -> void:
		_wrong_kind += 1 if kind != HitSounds.BODY else 0
		if _fired > 0:
			_ms.append((Time.get_ticks_usec() - _fired) / 1000.0)
			_fired = 0)
	for i in SHOTS:
		w.ammo = w.def.mag_size
		if i % 20 == 0:
			w._new_mag(w.def.id)
			await get_tree().create_timer(w.def.reload_time + 0.2).timeout # the server counts magazines too
		var bot: Player = Game.players().filter(func(p: Player) -> bool: return p.is_bot)[0]
		var to := bot.global_position + Vector3.UP * 1.0 - _me().head.global_position
		_me()._yaw = atan2(-to.x, -to.z)
		_me()._pitch = atan2(to.y, Vector2(to.x, to.z).length())
		_me().rotation.y = _me()._yaw
		_me().head.rotation.x = _me()._pitch
		await get_tree().create_timer(0.17 + randf() * 0.03).timeout # not in step with the server's frames
		await get_tree().process_frame
		_fired = Time.get_ticks_usec()
		w._cooldown = 0.0
		w._try_fire()
		await _until(func() -> bool: return _fired == 0, 1.0)
		_fired = 0
	_ok(_ms.size() >= SHOTS * 0.9, "%d of %d shots came back as a hit" % [_ms.size(), SHOTS])
	_ok(_wrong_kind == 0 and w.hit_sfx.played.size() == _ms.size(), "each says it was the body, and plays one sound")
	if _ms.is_empty():
		return
	_ms.sort()
	var mid := _ms[_ms.size() / 2]
	print("  shot to hit sound at %d ms ping, %d fps: median %.1f ms, 10%% %.1f, 90%% %.1f" % [
		_rtt, _fps, mid, _ms[_ms.size() / 10], _ms[_ms.size() * 9 / 10]])


func _until(ok: Callable, sec: float) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not ok.call():
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().process_frame
	return true
