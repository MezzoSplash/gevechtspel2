extends Node
## Client half of the #141 correction test. Start a dedicated server first:
##   godot --headless -- --server --port 7799 --map quay --mode ffa --bots 0
##   godot --headless res://tools/check_net_claim.tscn
## Two directions: a pawn that stays put is never corrected, and a claim the server cannot believe
## (a 40 m jump) is refused and corrected — twice, so the repeat rule is exercised too.


## #141: the shell script picks a free port for this run (`-- port=NNNN`), so two net checks can run at
## the same time without ever meeting on one port.
func _port(default_port: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			return int(a.substr(5))
	return default_port

func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("127.0.0.1")
	menu.set_host_port(_port(7799))
	menu.connect_pressed.emit()
	var me: Player = null
	for _i in 200:
		await get_tree().create_timer(0.1).timeout
		var id := multiplayer.get_unique_id()
		me = Game.player_for_peer(id)
		if me and not me.is_dead and not Game.play_locked():
			break
	if me == null:
		print("NET CLAIM CHECK FAILED (no pawn)")
		get_tree().quit(1)
		return
	# Let the spawn settle; the first second is not a desync.
	await get_tree().create_timer(1.5).timeout

	# Direction 1: standing still is not a crime.
	var idle := me.corrections
	for _i in 20:
		await get_tree().create_timer(0.1).timeout
	var idle_after := me.corrections - idle
	print("idle 2 s: corrections=%d" % idle_after)

	# Direction 2: a 40 m jump the pawn could not have run. The server must refuse it and correct us.
	var home := me.position
	var before := me.corrections
	me.position = home + Vector3(40.0, 0.0, 0.0)
	await get_tree().create_timer(1.0).timeout
	var first := me.corrections - before
	var back := me.position.distance_to(home)
	print("after one 40 m claim: corrections=%d distance from home=%.1f m" % [first, back])

	# A second one right after: refused again, and the repeat rule cuts instead of gliding.
	before = me.corrections
	me.position = me.position + Vector3(40.0, 0.0, 0.0)
	await get_tree().create_timer(1.0).timeout
	var second := me.corrections - before
	print("after a second 40 m claim: corrections=%d" % second)

	var ok := idle_after == 0 and first >= 1 and second >= 1 and back < 6.0
	print("NET CLAIM CHECK ", "OK" if ok else "FAILED (idle=%d first=%d second=%d back=%.1f)" % [idle_after, first, second, back])
	get_tree().quit(0 if ok else 1)
