extends Node
## #161 headless bot smoke: Defuse with bots on both sides and the human out of the round (sat out, so
## only bots play it). The Blue bots must carry the bomb to a site and plant it within the round clock
## (a round lost to a wipe-out before the plant is played again, up to MAX_ROUNDS); once it is down the
## Orange bots must go for it (a defender within reach of the bomb) unless the round ends first.
## Medium bots, seeded match. `-- --map foundry` runs another map (default Quay).
## DEFUSE_TRACE=1 prints the bomb and every bot every 5 s.
##   godot --headless --path . res://tools/check_defuse_bots.tscn   → "DEFUSE BOTS CHECK OK"
const REACH := 6.0 # a defender this close to the planted bomb is going for it
const MAX_ROUNDS := 4 # rounds of the first half (the human must stay a defender)
var fails := 0
var events: Array = []


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	var map := &"quay"
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--map" and i + 1 < args.size():
			map = StringName(args[i + 1])
	Game.set_rng_seed(161)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.defuse_event.connect(func(k: String, t: int, p: int) -> void: events.append([k, t, p]))
	menu.set_team(Game.TEAM_B) # the human defends, so every attacker (and the carrier) is a bot
	menu.set_match_choice(map, Game.MODE_DEFUSE)
	for b in menu._ally_boxes:
		b.value = 3
	for b in menu._enemy_boxes:
		b.value = 3
	menu.play_local_pressed.emit()
	for i in 300:
		await get_tree().create_timer(0.1).timeout
		if Game._round_active and not Game.play_locked() and int(Game.defuse.get("phase", -1)) == Defuse.LIVE:
			break
	var me := Game.player_for_peer(1)
	_ok(me != null and me.team_id == 1 and not Defuse.attacking(Game, 1), "the human defends on %s" % map)
	var d: Dictionary = Game.defuse
	# A round can go to a wipe-out before anyone plants (the fight is real), so play up to MAX_ROUNDS
	# rounds of the first half until one has a plant, then watch the defenders in that round.
	var planted_round := -1
	var went_for_it := false
	for r in MAX_ROUNDS:
		await _until_live()
		Defuse.sit_out(Game, 1)
		var carrier := Game.player_for_peer(int(d.carrier))
		if r == 0:
			_ok(carrier != null and carrier.is_bot and carrier.team_id == 0, "a Blue bot carries the bomb")
		var res := await _watch_round()
		print("  round %d: planted at %.1f s, closest defender %.1f m, defuse tried %s, ended: %s" % [
			int(d.round), res.planted, res.closest, str(res.tried), DefuseStatus.why_text(int(d.why)) if int(d.phase) != Defuse.LIVE else "still live"])
		if res.planted >= 0.0:
			planted_round = int(d.round)
			went_for_it = res.closest <= REACH or res.tried or int(d.phase) != Defuse.LIVE
			break
	_ok(planted_round > 0, "the bots planted within the round clock (round %d)" % planted_round)
	_ok(went_for_it, "the defenders went for the planted bomb")
	print("DEFUSE BOTS CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)


## Skip the post-round pause and the freeze, then wait until the next round is live.
func _until_live() -> void:
	for i in 1200:
		var ph := int(Game.defuse.get("phase", -1))
		if ph == Defuse.LIVE and not Game.play_locked() and Game._round_active:
			return
		if ph == Defuse.POST or ph == Defuse.FREEZE:
			Game.defuse.time_left = minf(float(Game.defuse.time_left), 0.05)
		await get_tree().physics_frame


## One round: when the plant came (-1: none), how close a living defender got to the bomb after it,
## and whether a defuse was started. Returns early once the defenders have gone for it.
func _watch_round() -> Dictionary:
	var d: Dictionary = Game.defuse
	var res := {"planted": -1.0, "closest": INF, "tried": false}
	var t := 0.0
	while t < Defuse.ROUND_TIME + Defuse.FUSE_TIME and int(d.phase) == Defuse.LIVE:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
		if int(d.bomb) == Defuse.PLANTED and res.planted < 0.0:
			res.planted = t
		if int(d.act) == Defuse.ACT_DEFUSE:
			res.tried = true
		if res.planted >= 0.0:
			for p in Game.players():
				if p.is_bot and p.team_id == 1 and not p.is_dead:
					res.closest = minf(res.closest, Vector2(p.global_position.x - d.pos.x, p.global_position.z - d.pos.z).length())
			if res.closest <= REACH or res.tried:
				break
		if OS.has_environment("DEFUSE_TRACE") and fmod(t, 5.0) < 0.01:
			_trace(t)
	return res


func _trace(t: float) -> void:
	var d: Dictionary = Game.defuse
	print("    t%.0f bomb %d at %s carrier %d act %d" % [t, int(d.bomb), str(Defuse.bomb_world_pos(Game).round()), int(d.carrier), int(d.act)])
	for p in Game.players():
		if p.is_bot:
			print("      bot %d team %d pos %s goal %s dead %s hold %s" % [p.peer_id, p.team_id, str(p.global_position.round()),
				str(BotDefuse.goal(Game, p).round()), str(p.is_dead), str(Defuse.holding(Game, p.peer_id))])
