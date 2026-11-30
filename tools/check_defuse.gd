extends Node
## #161 headless: Defuse on Quay with the bot brains switched off, so every rule is driven by hand.
## Menu gating, sides and spawns, the carrier, plant (only on a site, only while held and standing),
## the clock stopping at the plant, the defuse (reset by damage and by moving), the blast, wipe-outs
## both ways (not after the plant), the time-out, no respawn and the spectator, a late joiner sitting
## out, the side swap after ROUNDS_TO_WIN - 1 rounds, a dropped bomb picked up, the fuse beating a
## defuse that ends on the same tick, the wire round trip, the HUD, and first to ROUNDS_TO_WIN ends
## the match exactly once.
##   godot --headless --path . res://tools/check_defuse.tscn   → "DEFUSE CHECK OK"
var fails := 0
var ended: Array = []
var events: Array = []


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _secs(s: float) -> void:
	await _frames(ceili(s * 60.0))


func _put(p: Player, pos: Vector3) -> void:
	p.global_position = pos + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	await _frames(3)


func _d() -> Dictionary:
	return Game.defuse


## Skip the post-round pause and the freeze, then wait until the next round is live.
func _next_live() -> void:
	for i in 600:
		var ph := int(_d().phase)
		if ph == Defuse.LIVE and not Game.play_locked():
			return
		if ph == Defuse.POST or ph == Defuse.FREEZE:
			_d().time_left = minf(float(_d().time_left), 0.05)
		await _frames(1)


func _kill(p: Player) -> void:
	p._spawn_protect = 0.0
	p.apply_hit(p.global_position + Vector3(0, 1, 0), Vector3.UP, 999.0, false, 0, &"rifle", 1.0, p.global_position)
	await _frames(2)


func _bots(team: int) -> Array[Player]:
	var out: Array[Player] = []
	for p in Game.players():
		if p.is_bot and p.team_id == team:
			out.append(p)
	return out


func _ready() -> void:
	_ok(Game.parse_mode("defuse") == Game.MODE_DEFUSE and not Game.is_ffa(Game.MODE_DEFUSE), "parse_mode defuse, a team mode")
	_ok(Defuse.available(&"quay"), "Quay has bomb sites")
	_ok(Game.MODE_NAMES.size() == Game.MODE_LAST + 1 and Game.MODE_IDS.size() == Game.MODE_LAST + 1 and Game.MODE_HINTS.size() == Game.MODE_LAST + 1, "mode tables line up")
	_ok(InputMap.has_action("interact") and not InputMap.action_get_events("interact").is_empty(), "Interact has a default key")
	var listed := Game.REBIND_ACTIONS.any(func(a): return a[0] == "interact")
	_ok(listed, "Interact can be rebound in Settings")
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.round_ended.connect(func(w: int, n: String, _s: Dictionary) -> void: ended.append([w, n]))
	Game.defuse_event.connect(func(k: String, t: int, p: int) -> void: events.append([k, t, p]))
	var no_sites := &""
	for id in Maps.ORDER:
		if not Defuse.available(id):
			no_sites = id
	if no_sites != &"":
		menu.set_match_choice(no_sites, Game.MODE_DEFUSE)
		_ok(menu.selected_mode() == Game.MODE_TDM and menu._mode_opts[0].is_item_disabled(Game.MODE_DEFUSE), "Defuse greyed out on %s (no sites), falls back to TDM" % no_sites)
	menu.set_match_choice(&"quay", Game.MODE_DEFUSE)
	_ok(menu.selected_mode() == Game.MODE_DEFUSE and not menu._mode_opts[0].is_item_disabled(Game.MODE_DEFUSE), "Defuse selectable on Quay")
	_ok(not (menu._kill_boxes[0] as Control).get_parent().visible and not (menu._time_boxes[0] as Control).get_parent().visible, "Defuse hides the Kills and Time rows")
	for b in menu._ally_boxes:
		b.value = 1
	for b in menu._enemy_boxes:
		b.value = 2
	menu.play_local_pressed.emit()
	for i in 300:
		await get_tree().create_timer(0.1).timeout
		if Game._round_active and not Game.play_locked() and Game.player_for_peer(1) and int(_d().get("phase", -1)) == Defuse.LIVE:
			break
	for p in Game.players():
		if p.is_bot:
			p._bot_brain = null # every move in this check is made by hand
	await _rounds()
	print("DEFUSE CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)


func _rounds() -> void:
	var me := Game.player_for_peer(1)
	_ok(me != null and Game.is_defuse() and int(_d().phase) == Defuse.LIVE and int(_d().round) == 1, "round 1 is live")
	_ok(Game.get_node_or_null("DefuseProps") != null, "site and bomb visuals exist")
	_ok(me.team_id == 0 and Defuse.attacking(Game, 0), "Blue attacks first")
	_ok(me.global_position.z > 40.0 and _bots(1)[0].global_position.z < -40.0, "attackers start in the +Z yard, defenders in the -Z yard")
	_ok(int(_d().bomb) == Defuse.CARRIED and int(_d().carrier) == 1, "the human attacker carries the bomb")
	await _round_plant_explode(me)
	await _round_wipe_defenders(me)
	await _round_no_respawn(me)
	await _round_time_out(me)
	await _round_defuse(me)
	await _round_swapped(me)
	await _match_end()


func _round_plant_explode(me: Player) -> void:
	var sites := Maps.bomb_sites(&"quay")
	var a: Vector3 = sites[0].pos
	get_tree().get_first_node_in_group("hud").board.stats.note_speed(77.0) # a mark the next round must keep
	Defuse.set_hold(Game, 1, true)
	await _frames(10)
	_ok(int(_d().act) == Defuse.ACT_NONE, "holding Interact off a site plants nothing")
	await _put(me, a)
	_ok(int(_d().act) == Defuse.ACT_PLANT and int(_d().actor) == 1, "holding Interact on site A starts the plant")
	var hud = get_tree().get_first_node_in_group("hud")
	await _frames(20)
	_ok(hud.defuse_hud != null and hud.defuse_hud.bar.visible and hud.defuse_hud.bar_label.text.begins_with("PLANTING"), "the HUD shows the plant progress")
	await _put(me, a + Vector3(2.0, 0, 0))
	_ok(int(_d().act) == Defuse.ACT_NONE or float(_d().prog) < 0.2, "moving off the spot starts the plant over")
	var clock := float(_d().time_left)
	await _secs(Defuse.PLANT_TIME + 0.3)
	_ok(int(_d().bomb) == Defuse.PLANTED and int(_d().site) == 0, "the bomb is planted on A after %.0f s" % Defuse.PLANT_TIME)
	_ok(events.any(func(e): return e[0] == "planted"), "a planted event went out")
	_ok(absf(float(_d().fuse) - Defuse.FUSE_TIME) < 0.5, "the fuse starts at %.0f s" % Defuse.FUSE_TIME)
	await _secs(0.5)
	_ok(float(_d().time_left) <= clock and float(_d().time_left) > clock - Defuse.PLANT_TIME - 1.0, "the round clock stops once planted")
	_ok(Game.get_round_time_left() <= float(_d().fuse) + 0.01, "the HUD clock shows the fuse")
	# A defender on the bomb: damage and moving both reset the defuse.
	var def := _bots(1)[0]
	Defuse.set_hold(Game, def.peer_id, true)
	await _put(def, (_d().pos as Vector3) + Vector3(0.8, 0, 0))
	await _frames(20)
	_ok(int(_d().act) == Defuse.ACT_DEFUSE and int(_d().actor) == def.peer_id, "a defender holding Interact at the bomb defuses")
	def.apply_hit(def.global_position + Vector3(0, 1, 0), Vector3.UP, 10.0, false, 1, &"rifle", 1.0, me.global_position)
	await _frames(1)
	_ok(float(_d().prog) < 0.1, "damage resets the defuse")
	await _frames(20)
	def.global_position += Vector3(1.2, 0, 0)
	await _frames(2)
	_ok(float(_d().prog) < 0.1, "moving resets the defuse")
	Defuse.set_hold(Game, def.peer_id, false)
	# The blast: the defender beside it dies, the attackers take the round.
	await _put(def, (_d().pos as Vector3) + Vector3(3.0, 0, 0))
	_d().fuse = 0.05
	await _frames(8)
	_ok(int(_d().bomb) == Defuse.EXPLODED and def.is_dead, "the bomb goes off and kills a defender 3 m away")
	_ok(Defuse.blast_damage(Defuse.LETHAL_RADIUS - 0.1) >= 140.0 and Defuse.blast_damage(Defuse.LETHAL_RADIUS + 1.0) < 140.0
		and Defuse.blast_damage(Defuse.BLAST_RADIUS) == 0.0, "the blast kills everyone inside %.0f m and fades out at %.0f m" % [Defuse.LETHAL_RADIUS, Defuse.BLAST_RADIUS])
	_ok(int(_d().winner) == 0 and int(_d().why) == Defuse.WHY_EXPLODED and Defuse.wins(Game, 0) == 1, "the attackers take round 1 (bomb)")
	_ok(Game.team_score(0) == 1 and Game.score_word() == "rounds", "the team score counts rounds")
	await _frames(5)
	_ok(hud.defuse_hud.banner_text() == "ROUND WON", "the banner says ROUND WON (%s)" % hud.defuse_hud.banner_text())
	_ok(ended.is_empty(), "the match goes on")


func _round_wipe_defenders(me: Player) -> void:
	await _next_live()
	_ok(int(_d().round) == 2 and not _bots(1)[0].is_dead and not me.is_dead, "round 2: everyone is back")
	_ok(me.global_position.z > 40.0, "and back in their yard")
	var hud = get_tree().get_first_node_in_group("hud")
	_ok(hud.board.stats.top_speed >= 77.0, "the round-end card keeps counting over the whole match (#324)")
	for b in _bots(1):
		await _kill(b)
	_ok(int(_d().winner) == 0 and int(_d().why) == Defuse.WHY_ELIMINATED and Defuse.wins(Game, 0) == 2, "wiping out the defenders wins round 2")


func _round_no_respawn(me: Player) -> void:
	await _next_live()
	var ally := _bots(0)[0]
	await _kill(me)
	await _secs(Player.RESPAWN_TIME + 0.6)
	_ok(me.is_dead and int(_d().phase) == Defuse.LIVE, "a death does not respawn during the round")
	_ok(int(_d().bomb) == Defuse.DROPPED, "the carrier's death drops the bomb")
	await _put(ally, _d().pos)
	_ok(int(_d().bomb) == Defuse.CARRIED and int(_d().carrier) == ally.peer_id, "another attacker picks the bomb up")
	var props := Game.get_node_or_null("DefuseProps") as DefuseProps
	await _frames(5)
	_ok(props.spectate.watching() == ally.display_name and props.spectate.cam.current, "the dead player watches the living teammate")
	var hud = get_tree().get_first_node_in_group("hud")
	var label := hud.death_layer.get_node("Label") as Label
	_ok(label.text.contains("ELIMINATED") and hud.death_layer.color.a < 0.3, "the death layer says who you watch, dimmed")
	await _kill(ally)
	_ok(int(_d().winner) == 1 and int(_d().why) == Defuse.WHY_ELIMINATED and Defuse.wins(Game, 1) == 1, "all attackers dead before a plant: the defenders take round 3")


func _round_time_out(me: Player) -> void:
	await _next_live()
	_ok(not me.is_dead and me.camera.current, "round 4: alive again with the own camera back")
	# A late joiner sits the round out (offline there is no joiner: the bot stands in for one).
	var ally := _bots(0)[0]
	Defuse.sit_out(Game, ally.peer_id)
	await _frames(3)
	_ok(ally.is_dead and int(_d().phase) == Defuse.LIVE, "a late joiner sits out the round")
	_d().time_left = 0.05
	await _frames(6)
	_ok(int(_d().winner) == 1 and int(_d().why) == Defuse.WHY_TIME and Defuse.wins(Game, 1) == 2, "time out without a plant: the defenders take round 4")


func _round_defuse(me: Player) -> void:
	await _next_live()
	_ok(int(_d().round) == 5 and int(_d().attack) == 0, "round 5 is the last before the swap")
	var b: Vector3 = Maps.bomb_sites(&"quay")[1].pos
	await _put(me, b)
	Defuse.set_hold(Game, 1, true)
	await _secs(Defuse.PLANT_TIME + 0.3)
	_ok(int(_d().bomb) == Defuse.PLANTED and int(_d().site) == 1, "planted on B")
	Defuse.set_hold(Game, 1, false)
	_d().time_left = 0.0
	await _frames(5)
	_ok(int(_d().phase) == Defuse.LIVE, "the clock at 0 after the plant does not end the round")
	for a in _bots(0):
		await _kill(a)
	await _kill(me)
	_ok(int(_d().phase) == Defuse.LIVE, "all attackers dead after the plant: the round goes on")
	var def := _bots(1)[0]
	await _put(def, (_d().pos as Vector3) + Vector3(0.5, 0, 0.5))
	Defuse.set_hold(Game, def.peer_id, true)
	await _secs(Defuse.DEFUSE_TIME + 0.3)
	_ok(int(_d().bomb) == Defuse.DEFUSED and int(_d().winner) == 1 and int(_d().why) == Defuse.WHY_DEFUSED, "a defuse wins round 5 for the defenders")
	Defuse.set_hold(Game, def.peer_id, false)


func _round_swapped(me: Player) -> void:
	await _next_live()
	_ok(events.any(func(e): return e[0] == "swap"), "a swap event went out")
	_ok(int(_d().round) == 6 and int(_d().attack) == 1, "round 6: the sides swapped after %d rounds" % (Defuse.ROUNDS_TO_WIN - 1))
	_ok(me.global_position.z < -40.0, "Blue now starts in the defenders' yard")
	var carrier := Game.player_for_peer(int(_d().carrier))
	_ok(carrier != null and carrier.team_id == 1 and int(_d().bomb) == Defuse.CARRIED, "an Orange bot carries the bomb now")
	_ok(DefuseStatus.line(Game, 1).contains("DEFEND") and DefuseStatus.line(Game, 1).count("\n") == 0, "the status line says Blue defends, on one line")
	# The fuse beats a defuse that would finish on the same tick.
	await _put(carrier, Maps.bomb_sites(&"quay")[0].pos)
	Defuse.set_hold(Game, carrier.peer_id, true)
	await _secs(Defuse.PLANT_TIME + 0.3)
	Defuse.set_hold(Game, carrier.peer_id, false)
	_ok(int(_d().bomb) == Defuse.PLANTED, "the Orange bot planted")
	await _put(me, (_d().pos as Vector3) + Vector3(0.5, 0, 0))
	Defuse.set_hold(Game, 1, true)
	await _frames(5)
	_d().prog = Defuse.DEFUSE_TIME - 0.001
	_d().fuse = 0.001
	await _frames(2)
	_ok(int(_d().bomb) == Defuse.EXPLODED and int(_d().winner) == 1, "fuse and defuse on the same tick: the bomb wins")
	Defuse.set_hold(Game, 1, false)


## Wire form, then the last round: whoever reaches ROUNDS_TO_WIN ends the match, once.
func _match_end() -> void:
	var copy := Defuse.fresh()
	Defuse.unpack(copy, Defuse.pack(_d()))
	var same := true
	for k in Defuse.PACK_KEYS:
		if str(copy[k]) != str(_d()[k]):
			same = false
	_ok(same, "sync_defuse round trip keeps every field")
	await _next_live()
	var me := Game.player_for_peer(1)
	var props := Game.get_node_or_null("DefuseProps") as DefuseProps
	await _kill(me)
	await _frames(3)
	_ok(props.spectate.cam.current, "dead in the last round: spectating")
	_d().wins_b = Defuse.ROUNDS_TO_WIN - 1
	_d().time_left = 0.05 # Orange attacks: a time-out is Blue's round
	_d().wins_a = Defuse.ROUNDS_TO_WIN - 1
	await _frames(6)
	_ok(ended.size() == 1 and int(ended[0][0]) == 0, "Blue reaches %d rounds and wins the match (%s)" % [Defuse.ROUNDS_TO_WIN, str(ended)])
	_ok(int(_d().phase) == Defuse.OVER and not Game._round_active, "the match is over, no further round")
	_ok(not props.spectate.cam.current and props.spectate.watching() == "", "the match end takes the spectator camera away")
	await _secs(Defuse.POST_TIME + 1.0)
	_ok(int(_d().round) == 7 and ended.size() == 1, "no round starts after the match")
