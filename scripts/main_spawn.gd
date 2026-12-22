class_name MainSpawn
extends RefCounted
## #317: het spawndeel van scripts/main.gd — pawns maken en spiegelen, spawnpunten (team en FFA) en
## de botvulling. Alle staat blijft op Main (`m`); dit zijn alleen de functies. Main houdt dunne
## wrappers voor elke naam die de spawner, een RPC, Game of een check gebruikt.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
# Spawn points live per map in Maps (scripts/maps.gd). FFA: a point that was just handed out
# counts as occupied for this long, so pawns respawning together do not share one.
const FFA_RECENT_SPAWN := 2.0


static func spawn_player(m: Node, peer_id: int, team: int = -1) -> void:
	print("SERVER: _spawn_player called for peer %d" % peer_id)
	if m.players_root.get_node_or_null(str(peer_id)):
		print("SERVER: Player %d already exists" % peer_id)
		return
	if team < 0:
		if Game.pending_teams.has(peer_id):
			team = int(Game.pending_teams[peer_id])
		else:
			team = team_for_human(m)
	if Game.is_ffa():
		team = team_for_human(m) # no teams in FFA; this only keeps the 5+5 bot fill even
	team = clampi(team, Game.TEAM_A, Game.TEAM_B)
	var pos := next_spawn(m, team)
	var fallback: String = Game.player_name if peer_id == m.multiplayer.get_unique_id() else "Player"
	var n: String = Game.unique_name(peer_id, Game.take_pending_name(peer_id, fallback))
	print("SERVER: Spawning player %d team %d at %s with name %s" % [peer_id, team, pos, n])
	add_pawn(m, {"id": peer_id, "pos": pos, "yaw": Maps.spawn_yaw(pos, Defuse.spawn_side(Game, team), Game.is_ffa()), "n": n, "bot": false, "team": team})


## Spawn the human, then trim extra bots so the match stays at bot_count.
static func finish_peer_join(m: Node, id: int) -> void:
	if not m.multiplayer.is_server():
		return
	# Wait a beat so submit_display_name (name + team) can land first.
	var join_id := id
	m.get_tree().create_timer(0.2).timeout.connect(func() -> void:
		if not m.multiplayer.get_peers().has(join_id):
			return # #575: gone again within that beat; a pawn now would stay behind without a player
		m._spawn_player(join_id)
		m._trim_bots()
		m._after_join_spawn(join_id)
		Defuse.on_join(Game, join_id) # #161: a round in progress is sat out
	)


static func after_join_spawn(m: Node, id: int) -> void:
	var join_id := id
	m.get_tree().create_timer(0.35).timeout.connect(func() -> void:
		var joiner := Game.player_for_peer(join_id)
		if joiner:
			Game.announce_presence(joiner.display_name, true, joiner.team_id)
	)
	Game.send_match_state(id)
	m.broadcast_pawns()
	m.get_tree().create_timer(0.3).timeout.connect(m.broadcast_pawns)
	m.get_tree().create_timer(1.0).timeout.connect(m.broadcast_pawns)
	m.get_tree().create_timer(1.1).timeout.connect(func() -> void: MatchFlow.send_vitals(Game, join_id))


static func pawn_snapshot(m: Node) -> Array:
	var out: Array = []
	for child in m.players_root.get_children():
		var p := child as Player
		if p == null or p.is_queued_for_deletion():
			continue
		out.append({
			"id": p.peer_id,
			"pos": p.global_position,
			"yaw": p.rotation.y,
			"pitch": p.head.rotation.x if p.head else 0.0,
			"n": p.display_name,
			"bot": p.is_bot,
			"team": p.team_id,
			"loadout": p.loadout_index,
			"weapon": String(p.weapon.def.id) if p.weapon and p.weapon.def else "rifle",
		})
	return out


## Client side of Main.sync_pawns: create missing pawns, pose the bots, name/team the humans and drop
## whatever the server no longer has.
static func apply_pawns(m: Node, list: Array) -> void:
	var players_root: Node3D = m.players_root
	var wanted := {}
	for entry in list:
		if typeof(entry) != TYPE_DICTIONARY or not entry.has("id"):
			continue
		var id := int(entry["id"])
		wanted[id] = true
		var p := Game.player_for_peer(id)
		if p == null:
			var node_name := ("bot%d" % abs(id)) if bool(entry.get("bot", false)) else str(id)
			if players_root.get_node_or_null(node_name):
				p = players_root.get_node(node_name) as Player
			else:
				p = spawn_player_node(entry) as Player
				if p and p.get_parent() == null:
					players_root.add_child(p, true)
		if p and p.is_bot:
			var pos: Vector3 = entry["pos"]
			p.apply_network_pose(pos, float(entry.get("yaw", 0.0)), float(entry.get("pitch", 0.0)))
			p.is_bot = true
			p.team_id = int(entry.get("team", p.team_id))
			p.loadout_index = int(entry.get("loadout", p.loadout_index))
			p._apply_bot_loadout()
			p._apply_team_visual()
		elif p and not p.is_local():
			# Name/team are server-owned (not in the Synchronizer), so late joiners get them here.
			p.team_id = int(entry.get("team", p.team_id))
			p.set_display_name(str(entry.get("n", p.display_name)))
			p._apply_team_visual()
			if p.weapon:
				p.weapon.equip_remote(StringName(str(entry.get("weapon", "rifle"))))
	for child in players_root.get_children():
		var extra := child as Player
		if extra == null or extra.is_local() or extra.is_queued_for_deletion():
			continue
		if not wanted.has(extra.peer_id):
			extra.queue_free()


## Used by MultiplayerSpawner on every peer. `bot` pawns are always authority 1.
static func spawn_player_node(data: Variant) -> Node:
	var d: Dictionary = data
	if typeof(d) != TYPE_DICTIONARY or not d.has("id"):
		push_error("Bad player spawn payload: %s" % str(data))
		return Node.new()
	var p: Player = PLAYER_SCENE.instantiate()
	var id := int(d["id"])
	p.peer_id = id
	p.is_bot = bool(d.get("bot", false))
	p.team_id = int(d.get("team", 0))
	p.loadout_index = int(d.get("loadout", 0))
	p.name = ("bot%d" % abs(id)) if p.is_bot else str(id)
	p.display_name = str(d.get("n", "Player"))
	p.position = d["pos"]
	if d.has("yaw"):
		p.rotation.y = float(d["yaw"])
	elif p.team_id == Game.TEAM_B:
		p.rotation.y = PI # Orange spawns at -Z: face the street, not the back wall
	if p.is_bot:
		p.set_multiplayer_authority(1, true)
	else:
		p.set_multiplayer_authority(id, true)
	Game.set_hp(p, Player.MAX_HP)
	Game.register_participant(id, p.display_name, p.team_id)
	# #141: a respawn that came before this pawn existed (a second match start, a join) is applied now
	# instead of being lost, so the client does not keep standing where the server no longer has it.
	Game.take_pending_respawn(id, p)
	return p


static func add_pawn(m: Node, data: Dictionary) -> void:
	if Game.is_offline:
		var p: Player = spawn_player_node(data)
		m.players_root.add_child(p, true)
		return
	if not m.multiplayer.is_server():
		return
	m.spawner.spawn(data)


static func next_spawn(m: Node, team: int) -> Vector3:
	if Game.is_ffa():
		return ffa_spawn(m, null)
	var side := Defuse.spawn_side(Game, team) # #161: Defuse starts by role (attack +Z, defence -Z)
	var list: Array = Maps.team_spawns(Game.map_id, side)
	var i: int = int(m._spawn_i[side]) % list.size()
	m._spawn_i[side] = i + 1
	return list[i]


## Game.respawn_pawn asks this for every respawn. TDM: the pawn's own team spawn (set when it
## spawned). FFA: a fresh point each time, as far as possible from everyone else.
static func pick_respawn(m: Node, p: Player) -> Transform3D:
	if Game.is_defuse():
		return Defuse.spawn_xform(Game, p) # #161: every round puts both sides back in their yard
	if not Game.is_ffa():
		return p._spawn_xform
	var pos := ffa_spawn(m, p)
	return Transform3D(Basis(Vector3.UP, Maps.spawn_yaw(pos, p.team_id, true)), pos)


## FFA spawn: the candidate whose nearest living other pawn (or a point handed out in the last
## FFA_RECENT_SPAWN s) is farthest away. A little jitter so equal spots do not always win in order.
static func ffa_spawn(m: Node, for_pawn: Player) -> Vector3:
	var now := Time.get_ticks_msec() / 1000.0
	for i in range(m._recent_spawns.size() - 1, -1, -1):
		if now - float(m._recent_spawns[i].t) > FFA_RECENT_SPAWN:
			m._recent_spawns.remove_at(i)
	var others: Array[Vector3] = []
	for child in m.players_root.get_children():
		var o := child as Player
		if o == null or o == for_pawn or o.is_dead or o.is_queued_for_deletion():
			continue
		others.append(o.global_position if o.is_inside_tree() else o.position)
	for r in m._recent_spawns:
		others.append(r.pos)
	var best := Vector3.ZERO
	var best_score := -INF
	for c in Maps.ffa_spawns(Game.map_id):
		var cv: Vector3 = c
		var nearest := 1000.0
		for o in others:
			nearest = minf(nearest, cv.distance_to(o))
		var score := nearest + Game.rng().randf() * 1.5 # the match RNG, so a seeded replay spawns the same (#576)
		if score > best_score:
			best_score = score
			best = c
	m._recent_spawns.append({"pos": best, "t": now})
	return best


## First human → Blue, next → Orange (balance by human count, not bots).
static func team_for_human(m: Node) -> int:
	var pawns: Array = m.players_root.get_children()
	if BotRoster.count(pawns, Game.TEAM_A, 0) <= BotRoster.count(pawns, Game.TEAM_B, 0):
		return Game.TEAM_A
	return Game.TEAM_B


## loadout = abs(id) % 8 → armory index: rifle / pistol / shotgun / sniper / smg / revolver / lmg / slug.
static func spawn_bot(m: Node, team: int) -> void:
	if Game.is_networked() and not m.multiplayer.is_server():
		return
	var id: int = m._bot_id_counter
	m._bot_id_counter -= 1
	var pos := next_spawn(m, team)
	add_pawn(m, {
		"id": id,
		"pos": pos,
		"yaw": Maps.spawn_yaw(pos, Defuse.spawn_side(Game, team), Game.is_ffa()),
		"n": "Bot %d" % abs(id),
		"bot": true,
		"team": team,
		"loadout": abs(id) % Weapon.LOADOUT.size(),
	})


static func fill_bots(m: Node) -> void:
	if Game.is_networked() and not m.multiplayer.is_server():
		return
	# Bounded like every spawn loop: a target that cannot be satisfied must not spin forever.
	for _i in Game.BOT_COUNT_MAX * 2:
		var team := BotRoster.team_to_fill(Game, m.players_root.get_children())
		if team < 0:
			break
		spawn_bot(m, team)


## Drop extra bots after a human joins so the match stays at bot_count bots. A per-side match keeps
## its bots: that is the point of "two of us against ten bots", a friend joining must not shrink them.
static func trim_bots(m: Node) -> void:
	if Game.is_networked() and not m.multiplayer.is_server():
		return
	for _i in Game.BOT_COUNT_MAX * 2:
		var bot := BotRoster.bot_to_drop(Game, m.players_root.get_children())
		if bot == null:
			break
		drop_bot(bot)


## Removes one bot pawn: clears its HP entry and scoreboard row first, so no machine keeps a ghost.
static func drop_bot(bot: Player) -> void:
	if bot == null:
		return
	Game.net_hp.erase(bot.peer_id)
	Game.drop_score(bot.peer_id)
	bot.queue_free()
