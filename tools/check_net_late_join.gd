extends "res://tools/_check_base.gd"
## #250 step 2, client half: join a server that has been playing for a while (bots, CTF on Quay) and
## check that this client sees the same game: every score row, the team kills, both flags and the
## captures, every pickup pad, and HP/armour of every pawn. The class of bug from #246 (a late joiner
## with the wrong pad state). Run through tools/net_late_join.sh, which starts the server half first.
##   tools/net_late_join.sh
const PORT := 7797
const TRIES := 40 # snapshots are written every 0.25 s; scores move while bots fight


## #141: the shell script picks a free port for this run (`-- port=NNNN`), so two net checks can run at
## the same time without ever meeting on one port.
func _port(default_port: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			return int(a.substr(5))
	return default_port


func _ready() -> void:
	var path := OS.get_environment("LATE_JOIN_SNAPSHOT")
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("127.0.0.1")
	menu.set_host_port(_port(PORT))
	menu.connect_pressed.emit()
	var me: Player = null
	for i in 300:
		await get_tree().create_timer(0.1).timeout
		me = Game.player_for_peer(multiplayer.get_unique_id())
		if me and not Game.play_locked():
			break
	_ok(me != null, "the late joiner has a pawn")
	if me == null:
		_done()
		return
	var shields := 0
	for i in 20: # the join burst (scores, pads, flags) lands
		await get_tree().create_timer(0.1).timeout
		shields = maxi(shields, Game.players().filter(func(p: Player) -> bool: return CrystalShield.for_owner(p.peer_id) != null).size())
	_ok(shields > 0, "the joiner sees the Crystal Shields that were already up (%d)" % shields)
	var best: Dictionary = {}
	var best_bad := 99
	for i in TRIES:
		var server: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if typeof(server) == TYPE_DICTIONARY:
			var mine: Dictionary = JSON.parse_string(JSON.stringify(load("res://tools/net_late_join_server.gd").snapshot(Game)))
			var bad := _diff(server, mine)
			if bad.size() < best_bad:
				best_bad = bad.size()
				best = {"bad": bad, "server": server}
			if bad.is_empty():
				break
		await get_tree().create_timer(0.25).timeout
	var srv: Dictionary = best.get("server", {})
	_ok(not srv.is_empty(), "the server half wrote its view")
	_ok((srv.get("scores", {}) as Dictionary).size() >= 4, "the server had a match going (%d score rows)" % (srv.get("scores", {}) as Dictionary).size())
	var caps := 0
	for row: Array in (srv.get("scores", {}) as Dictionary).values():
		caps += int(row[4])
	_ok(caps >= 2, "players on the server captured flags, before and after the join (%d)" % caps)
	_ok(not (srv.get("blackouts", {}) as Dictionary).is_empty(), "a Blackout was running")
	for k in ["scores", "team_kills", "flags", "caps", "pads", "pawns", "blackouts"]:
		var bad_k: Array = (best.get("bad", ["no snapshot"]) as Array).filter(func(b: String) -> bool: return b.begins_with(k))
		_ok(bad_k.is_empty(), "%s match the server%s" % [k, (": " + ", ".join(bad_k)) if not bad_k.is_empty() else ""])
	_done()


## Every difference between the server's view and this client's, as short strings ("pads[2] true/false").
func _diff(a: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	for k in a:
		var va: Variant = a[k]
		var vb: Variant = b.get(k)
		if va is Dictionary:
			for sub in va:
				if JSON.stringify(va[sub]) != JSON.stringify((vb as Dictionary).get(sub) if vb is Dictionary else null):
					out.append("%s[%s] %s/%s" % [k, sub, JSON.stringify(va[sub]), JSON.stringify((vb as Dictionary).get(sub) if vb is Dictionary else null)])
		elif JSON.stringify(va) != JSON.stringify(vb):
			out.append("%s %s/%s" % [k, JSON.stringify(va), JSON.stringify(vb)])
	return out


func _done() -> void:
	print("NET LATE JOIN CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)
