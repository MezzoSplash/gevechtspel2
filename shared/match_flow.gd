class_name MatchFlow
extends RefCounted
## Round and match flow (#106): round start/freeze/end, intermission, late-join state, leaving to menu,
## leaders and sorted scores, LINE speed strips and move tricks, pings and the live roster. Static helpers on
## the Game autoload `game`; Game keeps the state, signals and every @rpc.


## FFA round end: `winner_name` is the player. round_ended carries the peer id (TDM: the team id).
static func end_round_player(game: GameState, peer_id: int) -> void:
	game._round_active = false
	game.clear_radar()
	var winner_name := game._display_name_for(peer_id)
	if game.scores.has(peer_id):
		winner_name = str(game.scores[peer_id].name)
	if peer_id == 0:
		winner_name = "Nobody"
	game.round_ended.emit(peer_id, winner_name, game.scores.duplicate())
	if game.is_networked():
		game.sync_round_end.rpc(peer_id, winner_name, game.scores.duplicate())


## Team round end: the winner is a team, or TEAM_DRAW (#588); notifies every machine.
static func end_round_team(game: GameState, team_id: int) -> void:
	game._round_active = false
	game.clear_radar()
	var winner_name: String = "DRAW" if team_id == game.TEAM_DRAW else game.TEAM_NAMES[clampi(team_id, 0, game.TEAM_NAMES.size() - 1)]
	game.round_ended.emit(team_id, winner_name, game.scores.duplicate())
	if game.is_networked():
		game.sync_round_end.rpc(team_id, winner_name, game.scores.duplicate())


## Starts the intermission here and, on the server, everywhere.
static func notify_intermission(game: GameState) -> void:
	game.intermission_started.emit()
	if game.is_networked() and game.multiplayer.is_server():
		game.sync_intermission.rpc()


## Resets scores, trick/combo state and streaks for a new round.
static func start_round(game: GameState) -> void:
	game._round_timer = 0.0
	game._round_active = false # timer starts after freeze
	MatchRules.clear_round_state(game)
	game.team_kills = [0, 0]
	if game.is_networked() and game.multiplayer.is_server():
		game.sync_team_kills.rpc(0, 0)
	for id in game.scores:
		game.scores[id].style = 0
		game.scores[id].erase("captures")
		game.scores[id].deaths = 0
		game._apply_score(id, 0, str(game.scores[id].name), int(game.scores[id].get("team", 0)))
		if game.is_networked() and game.multiplayer.is_server():
			game.sync_score.rpc(id, 0, str(game.scores[id].name), int(game.scores[id].team), 0)
			game.sync_deaths.rpc(id, 0)
	game._clear_round_streaks()
	if game._is_match_authority():
		GunGame.reset(game) # #148: everyone starts the ladder again (no-op outside Gun Game)
		if game.is_ctf():
			CTF.reset(game) # #160: both flags home, 0-0
		if game.is_defuse():
			Defuse.reset(game) # #161: 0-0, round 1, before the respawns that read the sides


## Freeze is over: the round clock starts.
static func end_freeze(game: GameState) -> void:
	game._round_active = true
	game._round_timer = 0.0
	game.set_round_frozen(false)
	if game.is_defuse() and game._is_match_authority():
		Defuse.go_live(game) # #161: every round's freeze ends here, the match's first included
	if game.is_networked() and game.multiplayer.is_server():
		game.sync_round_time.rpc(game.get_round_time_left())


## Late joiner: scores, team totals, freeze, and clock, so the HUD is right from the first frame.
static func send_match_state(game: GameState, peer_id: int) -> void:
	if not game.is_networked() or not game.multiplayer.is_server():
		return
	game.sync_match_config.rpc_id(peer_id, String(game.map_id), game.mode, game.kill_limit, game.round_time)
	# #250 late-join test: the config above makes the client rebuild its pads (all ready), which wiped
	# the pad state the join had just sent. Send the pads again, after it, on the same channel.
	Pickups.sync_to_peer(game, peer_id)
	send_vitals(game, peer_id)
	var scores_arr := get_scores(game)
	if scores_arr.size() > 0:
		game.sync_all_scores.rpc_id(peer_id, scores_arr)
	game.sync_team_kills.rpc_id(peer_id, int(game.team_kills[0]), int(game.team_kills[1]))
	CTF.send_to(game, peer_id) # #160: flags and captures
	Defuse.send_to(game, peer_id) # #161: the round, the bomb and the round wins
	for id in game.gun_level: # #148: everyone's Gun Game step
		game.sync_gun_level.rpc_id(peer_id, int(id), int(game.gun_level[id]))
	if game.round_frozen:
		game.sync_round_frozen.rpc_id(peer_id, true)
	if game.killcam_active:
		game.killcam.send_lock_to(peer_id)
	Blackout.send_to(game, peer_id) # #618: after the freeze, which clears every streak
	GravityBomb.send_to(peer_id) # #620
	if game._round_active:
		game.sync_round_time.rpc_id(peer_id, game.get_round_time_left())


## Every pawn's HP and armour to one peer. A late joiner only ever heard hurt events after it came,
## so a bot that took damage before the join read 100 HP and no armour on its screen (#250 late-join
## test). Pawns the joiner has not got yet are skipped there; main sends this again a beat later.
static func send_vitals(game: GameState, peer_id: int) -> void:
	if not game.is_networked() or not game.multiplayer.is_server():
		return
	if not game.multiplayer.get_peers().has(peer_id):
		return # #575: the second send comes 1.1 s after the join, and the joiner may have left
	for p in game.players():
		game.sync_vitals.rpc_id(peer_id, p.peer_id, game.hp_of(p), p.armour)
		CrystalShield.send_to(game, peer_id, p) # #617


## Leave to menu: nothing from the old session may leak into the next one.
static func reset_session(game: GameState) -> void:
	game._combos.clear()
	if game.freeze_grade:
		game.freeze_grade.clear()
	game._tension_final = false
	if game._tension:
		game._tension.stop()
	PhysFx.clear()
	CrystalShatter.clear()
	game.scores.clear()
	game.pings.clear()
	game.net_hp.clear()
	game._regen_dirty.clear()
	game.lobby.clear()
	game.streak_progress.clear()
	game.style_progress.clear()
	game.kill_progress.clear()
	game.streak_charges.clear()
	game.streak_earned.clear()
	game.streak_choices.clear() # #387: the server's accepted picks; the local pick stays saved
	game.rc_view = false
	game.los_view = false
	game._rc_done.clear()
	game.pending_names.clear()
	game.pending_teams.clear()
	game._fire_credit.clear()
	game.team_kills = [0, 0]
	game.in_lobby = false
	game.round_frozen = false
	game.killcam_active = false
	MatchRules.clear_round_state(game)
	game._shot_ctx = {}
	if game.killcam:
		game.killcam.reset()
	if game.melee:
		game.melee.reset()
	if game.impacts:
		game.impacts.clear()
	if game.loadouts:
		game.loadouts.reset()
	game.clear_radar()
	game._round_active = false
	game._round_timer = 0.0
	game.stop_round_sting()
	Engine.time_scale = 1.0
	for id in game._grenade_visuals:
		var vis: Node = game._grenade_visuals[id]
		if is_instance_valid(vis):
			vis.queue_free()
	game._grenade_visuals.clear()
	game._grenade_predicted.clear()
	game._grenade_done.clear()
	for g in game.get_tree().get_nodes_in_group("grenade"):
		g.queue_free()
	game._knife_visuals.clear()
	for k in game.get_tree().get_nodes_in_group("knife"):
		k.queue_free()


## Team modes: the leading team, or TEAM_DRAW when they are level, 0-0 too (#588).
static func get_leader(game: GameState) -> int:
	var a := game.team_score(game.TEAM_A)
	var b := game.team_score(game.TEAM_B)
	if a == b:
		return game.TEAM_DRAW
	return game.TEAM_A if a > b else game.TEAM_B


## FFA leader: most kills; a tie goes to the name that sorts first (same order as the board).
static func top_player(game: GameState) -> int:
	var board := get_scores(game)
	if board.is_empty() or int(board[0].get(game.score_word(), 0)) <= game.score_start():
		return 0
	return int(board[0].peer_id)


## Score rows (peer, name, kills, team, style, deaths, ...) for the HUD and scoreboard.
static func get_scores(game: GameState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in game.scores:
		out.append({
			"peer_id": id,
			"name": game.scores[id].name,
			"kills": game.scores[id].kills,
			"team": int(game.scores[id].get("team", 0)),
			"style": int(game.scores[id].get("style", 0)),
			"deaths": int(game.scores[id].get("deaths", 0)),
			"ping": int(game.pings.get(id, -1)),
			"level": GunGame.level_of(game, int(id)) + 1, # #148: 1-based for the scoreboard
			"captures": int(game.scores[id].get("captures", 0)), # #160
		})
	out.sort_custom(game._sort_scores)
	return out


## Host is 0 ms. Bots are -1 (shown as —). Clients get ENet RTT from the server.
static func sample_pings(game: GameState) -> void:
	if not game.is_networked() or not game.multiplayer.is_server():
		return
	game.pings[game.multiplayer.get_unique_id()] = 0
	var enet := game.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet:
		for id in game.multiplayer.get_peers():
			var ep := enet.get_peer(int(id))
			if ep == null or not ep.is_active():
				continue
			game.pings[int(id)] = int(ep.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
	for id in game.scores:
		if int(id) < 0:
			game.pings[id] = -1
	if not game.multiplayer.get_peers().is_empty():
		game.sync_pings.rpc(game.pings, LagComp.now_ms())


## Match authority. A human pawn crossing a speed strip fast enough banks LINE (or LINE ×2).
## The segment test catches a snapshot that steps through the box. Bots never surf, so they skip it.
## is_best stays false: a strip is not a kill, and it must not replace the round's killcam.
## Speed of one snapshot step in m/s. The server receives positions ~30x/s while it ticks 60x/s, so a
## tick that brought no new snapshot must neither be measured (that reads 0 m/s) nor restart the
## window: the step is divided by the time since the last real snapshot. Dividing by the tick delta
## instead made a walker look twice as fast, which handed out strips nobody earned. -1 = no new
## snapshot this tick, so there is nothing to measure yet.
static func step_speed(prev: Vector3, prev_ms: int, now_pos: Vector3, now_ms: int) -> float:
	if now_pos.is_equal_approx(prev):
		return -1.0
	var step := now_pos - prev
	var dt := maxf(float(now_ms - prev_ms) / 1000.0, 0.0001)
	return Vector2(step.x, step.z).length() / dt


static func tick_lines(game: GameState, delta: float) -> void:
	if not game._is_match_authority():
		return
	decay_line_clocks(game, delta)
	var strips := game.get_tree().get_nodes_in_group("speed_strip")
	if strips.is_empty():
		return
	var now_ms := LagComp.now_ms()
	for n in game.get_tree().get_nodes_in_group("player"):
		var p := n as Player
		if p == null or p.is_bot or p.is_dead:
			continue
		var prev: Vector3 = game._line_pos.get(p.peer_id, p.global_position)
		var prev_ms: int = game._line_ms.get(p.peer_id, now_ms)
		var spd := step_speed(prev, prev_ms, p.global_position, now_ms)
		if spd < 0.0:
			continue # no new snapshot yet: keep the window open for the tick that brings one
		game._line_pos[p.peer_id] = p.global_position
		game._line_ms[p.peer_id] = now_ms
		if (p.global_position - prev).length() > Player.STRIP_TELEPORT_M:
			continue
		if spd < Player.STRIP_SPEED:
			continue
		for s in strips:
			var strip := s as Node3D
			if strip == null or not Player.segment_hits_strip(strip, prev, p.global_position):
				continue
			award_line(game, p.peer_id, str(strip.name))
			break


## Counts down LINE strip cooldowns and chains.
static func decay_line_clocks(game: GameState, delta: float) -> void:
	var gone: Array[int] = []
	for id in game._line_cd:
		var left: Dictionary = game._line_cd[id]
		var names: Array = left.keys()
		for sname in names:
			left[sname] = float(left[sname]) - delta
			if float(left[sname]) <= 0.0:
				left.erase(sname)
		if left.is_empty():
			gone.append(int(id))
	for id in gone:
		game._line_cd.erase(id)
	gone.clear()
	for id in game._line_chain:
		var row: Array = game._line_chain[id]
		row[1] = float(row[1]) - delta
		if float(row[1]) <= 0.0:
			gone.append(int(id))
	for id in gone:
		game._line_chain.erase(id)


## #80: a movement trick that is not a kill (WALL TO WALL). Same wire as LINE.
static func award_move_trick(game: GameState, peer_id: int, trick: StringName) -> void:
	if not game._is_match_authority() or not game._round_active or not game.scores.has(peer_id):
		return
	var pts := int(Style.POINTS.get(trick, 0))
	if pts <= 0:
		return
	var total := pts + int(game.scores[peer_id].get("style", 0))
	game._trick_seq += 1
	var packed := Style.pack([trick])
	game._apply_trick(peer_id, 0, packed, pts, 1.0, total, game._trick_seq, false)
	if game.is_networked() and game.multiplayer.is_server():
		game.sync_trick.rpc(peer_id, 0, packed, pts, 1.0, total, game._trick_seq, false)


## Same wire as a trickshot, without the kill chain and without touching best_trick.
static func award_line(game: GameState, peer_id: int, strip_name: String) -> void:
	if not game.scores.has(peer_id):
		return
	var cd: Dictionary = game._line_cd.get(peer_id, {})
	if float(cd.get(strip_name, 0.0)) > 0.0:
		return
	cd[strip_name] = Player.STRIP_COOLDOWN
	game._line_cd[peer_id] = cd
	var trick := Style.LINE
	var prev: Array = game._line_chain.get(peer_id, ["", 0.0])
	if str(prev[0]) != "" and str(prev[0]) != strip_name and float(prev[1]) > 0.0:
		trick = Style.LINE_X2
	game._line_chain[peer_id] = [strip_name, Player.CARRY_TIME]
	var pts := int(Style.POINTS[trick])
	var total := pts + int(game.scores[peer_id].get("style", 0))
	game._trick_seq += 1
	var packed := Style.pack([trick])
	game._apply_trick(peer_id, 0, packed, pts, 1.0, total, game._trick_seq, false)
	if game.is_networked() and game.multiplayer.is_server():
		game.sync_trick.rpc(peer_id, 0, packed, pts, 1.0, total, game._trick_seq, false)


## Peers that are connected right now (server included).
static func live_peer_ids(game: GameState) -> Array:
	var ids: Array = []
	for n in game.get_tree().get_nodes_in_group("player"):
		var p := n as Player
		if p and not p.is_queued_for_deletion():
			ids.append(p.peer_id)
	return ids


## Server: sends the live peer list to everyone.
static func broadcast_roster(game: GameState) -> void:
	if not game.is_networked() or not game.multiplayer.is_server():
		return
	game.sync_roster.rpc(live_peer_ids(game))


## The final killcam's clip: the round's best trickshot (with the last kill as the fallback for machines
## that have no replay of it), else the last kill.
static func killcam_pick(g: GameState) -> Dictionary:
	if g.best_trick.is_empty():
		return g.final_kill
	var info := g.best_trick.duplicate()
	info.erase("kbot") # authority-only; the replay payload on the wire stays exactly as before
	info["fallback"] = g.final_kill.duplicate()
	return info


## Client (sync_all_scores): every row, with style and deaths clamped at 0.
static func apply_all_scores(g: GameState, scores_data: Array) -> void:
	for entry in scores_data:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var pid: int = int(entry.peer_id)
		g._apply_score(pid, int(entry.kills), str(entry.name), int(entry.get("team", 0)))
		g.scores[pid].style = maxi(int(entry.get("style", 0)), 0)
		g.scores[pid].deaths = maxi(int(entry.get("deaths", 0)), 0)
		g.scores[pid]["captures"] = maxi(int(entry.get("captures", 0)), 0) # #574


## Every machine: the round freeze went on or off. On clears the radar and plays the sting and the
## build-up cue (intermission over, countdown starts); off stops the sting.
static func apply_freeze(g: GameState, on: bool) -> void:
	g.round_frozen = on
	if on:
		g.clear_radar()
	g.round_freeze_changed.emit(on)
	if on:
		g.play_round_sting()
		g.play_tension(false)
	else:
		g.stop_round_sting()


## Client (sync_regen): [peer_id, hp] pairs.
static func apply_regen(g: GameState, batch: Array) -> void:
	for entry in batch:
		if typeof(entry) != TYPE_ARRAY or entry.size() < 2:
			continue
		var p := g.player_for_peer(int(entry[0]))
		if p:
			p.apply_regen_hp(clampf(float(entry[1]), 0.0, Player.MAX_HP))


## Listen server: bots have MultiplayerSynchronizer off, so their poses go out from here each tick.
## #365: every pose carries the server clock, so a client interpolates on the sender's timeline instead
## of on arrival times (a burst then no longer reads as four poses a few ms apart).
static func push_bot_poses(g: GameState) -> void:
	if g.multiplayer.get_peers().is_empty():
		return
	var _pose_trace := OS.has_environment("GS2_POSE_TRACE")
	var sent := LagComp.now_ms()
	var poses: Array = []
	for n in g.get_tree().get_nodes_in_group("player"):
		var p := n as Player
		if p == null or not p.is_bot:
			continue
		poses.append(bot_pose_entry(p, sent))
		# #371 trace: GS2_POSE_TRACE=1 prints every pose the server sends, so a client trace can be paired
		# with it by peer id. Off by default; no effect on the wire.
		if _pose_trace:
			print("POSE srv %d %d crouch=%.3f fx=%d dead=%s slide=%s dive=%s key=%s ceil=%s pos=%.2f,%.2f,%.2f" % [
				int(Time.get_unix_time_from_system() * 1000.0), p.peer_id, p.crouch, p.move_fx,
				str(p.is_dead), str(p._sliding), str(p._diving), str(p._in_crouch), str(p._ceiling_blocked()),
				p.global_position.x, p.global_position.y, p.global_position.z])
	if poses.is_empty():
		return
	g.sync_bot_poses.rpc(poses)


## One bot's entry in sync_bot_poses. The stamp stays at index 6 where 0.5.21 put it (#365) and the
## slide (#371) goes after it: apply_bot_poses reads them by index, and check_net_interp builds its
## poses with this same function, so the two sides cannot drift apart again.
## #323: the grapple's rope rides at 8 (on/off) and 9 (anchor), after everything a 0.5.25 client reads, so
## that client only misses a bot's rope; an older server sends eight entries and the rope stays off.
static func bot_pose_entry(p: Player, sent: int) -> Array:
	return [p.peer_id, p.global_position, p.rotation.y, p.head.rotation.x, p.crouch, p.move_fx, sent,
		1.0 if p._sliding else 0.0, 1.0 if p.grappling else 0.0, p.grapple_at]


## Client (sync_bot_poses): [peer_id, pos, yaw, pitch, crouch, move_fx, sent, sliding, grappling, grapple_at] per bot.
## A 0.5.20 server sends six entries and no stamp; the buffer then falls back to arrival times.
static func apply_bot_poses(g: GameState, poses: Array) -> void:
	if OS.has_environment("GS2_POSE_TRACE"):
		var now := int(Time.get_unix_time_from_system() * 1000.0)
		for entry in poses:
			if typeof(entry) != TYPE_ARRAY or entry.size() < 6:
				continue
			var pa := g.player_for_peer(int(entry[0]))
			print("POSE cli %d %d crouch=%.3f fx=%d dead=%s sent=%d pos=%.2f,%.2f,%.2f" % [
				now, int(entry[0]), float(entry[4]), int(entry[5]), str(pa.is_dead if pa else true),
				int(entry[6]) if entry.size() > 6 else 0,
				(entry[1] as Vector3).x, (entry[1] as Vector3).y, (entry[1] as Vector3).z])
	for entry in poses:
		if typeof(entry) != TYPE_ARRAY or entry.size() < 4:
			continue
		var p := g.player_for_peer(int(entry[0]))
		if p and p.is_bot:
			var sent := int(entry[6]) if entry.size() > 6 else 0
			var stance: Array = [entry[4], entry[5], entry[7] if entry.size() > 7 else 0.0] if entry.size() > 5 else []
			p.apply_network_pose(entry[1], float(entry[2]), float(entry[3]), stance, sent)
			if entry.size() > 9 and typeof(entry[9]) == TYPE_VECTOR3:
				p.grappling = float(entry[8]) > 0.5 and not p.is_dead
				p.grapple_at = entry[9]


## Client (sync_roster): remote pawns the server no longer has are removed.
static func apply_roster(g: GameState, ids: Array) -> void:
	var valid := {}
	for id in ids:
		valid[int(id)] = true
	for n in g.get_tree().get_nodes_in_group("player"):
		var p := n as Player
		if p == null or p.is_local() or p.is_queued_for_deletion():
			continue
		if not valid.has(p.peer_id):
			p.queue_free()
