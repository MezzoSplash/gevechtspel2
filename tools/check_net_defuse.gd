extends Node
## #161 client half of a networked Defuse test. Start a dedicated server first (tools/net_defuse.sh does
## both): godot --headless -- --server --port 7798 --map quay --mode defuse --bots 0
## The client mirrors the round (sync_defuse), is the carrier, flies to site A under the claim limits,
## holds Interact (request_defuse_hold) and sees the plant, the fuse counting down between syncs, the
## blast and the round going to the attackers, then the next round respawning it in the attackers' yard.
const TRAVEL_H := 0.3 # m per frame, well under the server's claim budget
const TRAVEL_V := 0.5
var fails := 0
var events: Array = []
var me: Player



## #141: the shell script picks a free port for this run (`-- port=NNNN`), so two net checks can run at
## the same time without ever meeting on one port.
func _port(default_port: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			return int(a.substr(5))
	return default_port

func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _travel(to: Vector3) -> void:
	var mask := me.collision_mask
	me.collision_mask = 0
	for i in 4000:
		var d := to - me.global_position
		if d.length() < 0.05:
			break
		var h := Vector2(d.x, d.z)
		if h.length() > TRAVEL_H:
			h = h.normalized() * TRAVEL_H
		me.velocity = Vector3.ZERO
		me.global_position += Vector3(h.x, clampf(d.y, -TRAVEL_V, TRAVEL_V), h.y)
		await _frames(1)
	me.collision_mask = mask


func _wait(cond: Callable, secs: float) -> bool:
	for i in ceili(secs * 10.0):
		if cond.call():
			return true
		await get_tree().create_timer(0.1).timeout
	return cond.call()


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	Game.defuse_event.connect(func(k: String, t: int, p: int) -> void: events.append(k))
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("127.0.0.1")
	menu.set_host_port(_port(7798))
	menu.connect_pressed.emit()
	var live := await _wait(func() -> bool:
		me = Game.player_for_peer(multiplayer.get_unique_id())
		return me != null and not me.is_dead and not Game.play_locked() and int(Game.defuse.get("phase", -1)) == Defuse.LIVE, 30.0)
	_ok(live and Game.is_defuse(), "joined a Defuse server and the round is live here")
	if not live:
		_done()
		return
	var id := multiplayer.get_unique_id() # after the wait: a lambda gets a copy of a local, not the local
	var d: Dictionary = Game.defuse
	print("  state: round %d phase %d bomb %d carrier %d me %d team %d attack %d" % [int(d.round), int(d.phase), int(d.bomb), int(d.carrier), id, me.team_id, int(d.attack)])
	_ok(int(d.bomb) == Defuse.CARRIED and int(d.carrier) == id and Defuse.attacking(Game, me.team_id), "the client attacks and carries the bomb")
	var site: Vector3 = Maps.bomb_sites(Game.map_id)[0].pos
	await _travel(site + Vector3(0, 0.1, 0))
	await _frames(20)
	Defuse.local_hold(Game, id, true)
	var started := await _wait(func() -> bool: return int(d.act) == Defuse.ACT_PLANT and int(d.actor) == id, 2.0)
	print("  after hold: act %d actor %d bomb %d prog %.2f pos %s site %d" % [int(d.act), int(d.actor), int(d.bomb), float(d.prog), str(me.global_position), Defuse.site_at(Game.map_id, me.global_position)])
	_ok(started, "holding Interact on A starts the plant on the server")
	var planted := await _wait(func() -> bool: return int(d.bomb) == Defuse.PLANTED, Defuse.PLANT_TIME + 2.0)
	Defuse.local_hold(Game, id, false)
	_ok(planted and events.has("planted") and int(d.site) == 0, "the plant reaches the client (state and event)")
	var f0 := float(d.fuse)
	await get_tree().create_timer(1.0).timeout
	_ok(f0 - float(d.fuse) > 0.6 and f0 - float(d.fuse) < 1.4, "the fuse counts down between syncs (%.2f -> %.2f)" % [f0, float(d.fuse)])
	_ok(absf(Game.get_round_time_left() - float(d.fuse)) < 0.05, "the client clock shows the fuse")
	var boom := await _wait(func() -> bool: return events.has("round"), Defuse.FUSE_TIME + 4.0)
	_ok(boom and events.has("exploded") and Defuse.wins(Game, 0) == 1 and int(d.why) == Defuse.WHY_EXPLODED, "the blast gives the attackers round 1 on the client")
	_ok(me.is_dead, "the planter standing on it died in the blast")
	var back := await _wait(func() -> bool: return int(d.round) == 2 and int(d.phase) == Defuse.LIVE and not me.is_dead, Defuse.POST_TIME + Defuse.FREEZE_TIME + 4.0)
	_ok(back and me.global_position.z > 40.0, "round 2 respawns the client in the attackers' yard (z %.0f)" % me.global_position.z)
	_done()


func _done() -> void:
	print("NET DEFUSE CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
