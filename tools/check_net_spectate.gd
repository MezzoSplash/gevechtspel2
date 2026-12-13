extends Node
## #431, client half of tools/net_spectate.sh: join a dedicated FFA server with four bots as a spectator
## (the Watch button) and check that this machine has no pawn, that no bot left for us, that the
## spectator camera follows a player and steps to the next one, and that the HUD is the spectator HUD.
## The script itself checks the server's log (one slot, no spawn, the follow arrived).
const PORT := 7797
const BOTS := 4

var fails := 0


func _port(default_port: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			return int(a.substr(5))
	return default_port


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	await get_tree().create_timer(1.0).timeout
	var spec := Spectator.of(main)
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("127.0.0.1")
	menu.set_host_port(_port(PORT))
	_ok(menu.has_signal("spectate_pressed"), "the menu has a Watch button signal")
	menu.spectate_pressed.emit()
	for i in 300:
		await get_tree().create_timer(0.1).timeout
		if spec.active and Game.players().size() >= BOTS:
			break
	_ok(spec.active, "watching after the join")
	if not spec.active:
		_done()
		return
	var me := multiplayer.get_unique_id()
	await get_tree().create_timer(3.0).timeout # a pawn or a dropped bot would have arrived by now
	_ok(Game.player_for_peer(me) == null, "no pawn for this machine (peer %d)" % me)
	var bots := Game.players().filter(func(p: Player) -> bool: return p.is_bot).size()
	_ok(bots == BOTS, "no bot left for the spectator (%d of %d)" % [bots, BOTS])
	_ok(Game.players().size() == BOTS, "only the bots play (%d pawns)" % Game.players().size())
	_ok(not Game.scores.has(me), "no scoreboard row for the spectator")
	var hud := main.get_node("CanvasLayer/Hud") as Hud
	_ok(hud.visible and not (hud.get_node("HpCorner") as CanvasItem).visible, "spectator HUD: up, without the HP corner")
	_ok(hud.kill_feed != null and hud.kill_feed.visible, "the kill feed stays for the spectator")
	Input.action_press("scoreboard")
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(hud.board.open, "the scoreboard opens for the spectator")
	Input.action_release("scoreboard")
	_ok(spec.cam.current and spec.target != null, "the spectator camera follows %s" % (spec.target.display_name if spec.target else "nobody"))
	var t := spec.target
	if t:
		await get_tree().create_timer(0.5).timeout
		var d := spec.cam.global_position.distance_to(t.global_position)
		_ok(d < 7.0, "the camera stays with a moving player over the network (%.1f m)" % d)
	var e := InputEventAction.new()
	e.action = "fire"
	e.pressed = true
	spec._unhandled_input(e)
	_ok(spec.target != null and spec.target != t, "Fire steps to the next player")
	await get_tree().create_timer(1.5).timeout # the follow reaches the server's log
	# Blijf bezet tot net_spectate.sh zijn tweede kijker geweigerd heeft (de enige plaats is van ons).
	var log_path := OS.get_environment("SPECTATE_SERVER_LOG")
	var waited := 0.0
	while log_path != "" and waited < 30.0 and not FileAccess.get_file_as_string(log_path).contains("spectator slots full"):
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	_done()


func _done() -> void:
	print("NET SPECTATE CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)
