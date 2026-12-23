class_name Defuse
extends RefCounted
## Defuse (#161): rounds without respawn inside one match. The attackers carry one bomb, plant it on a
## site (Maps "bomb_sites") by holding Interact, and it goes off after FUSE_TIME; the defenders stop the
## plant or defuse it. A round ends when a team is wiped out (all attackers dead only counts before the
## plant), the bomb goes off, it is defused, or the clock runs out before a plant. First to
## ROUNDS_TO_WIN rounds wins the match; the sides swap after ROUNDS_TO_WIN - 1 rounds.
##
## Static helpers on the Game autoload `g`, like CTF: Game keeps the state (`g.defuse`) and the @rpcs
## (sync_defuse, sync_defuse_event, request_defuse_hold). Only the match authority decides; clients
## mirror the state and count its clocks down between syncs. The whole match is one Game round
## (`_round_active`), so the final killcam, the board and the intermission run once, at the end.
## Attackers always start in Maps.team_spawns side 0 (+Z) and defenders in side 1 (-Z), whatever their
## colour, so the sites sit on the -Z half of a map.

const ROUNDS_TO_WIN := 6
const ROUND_TIME := 90.0 # s of play before a plant; the clock stops once the bomb is down
const FUSE_TIME := 35.0
const PLANT_TIME := 3.0
const DEFUSE_TIME := 5.0
const POST_TIME := 4.0 # s between the round's end and the next round's freeze
const FREEZE_TIME := 3.0 # the freeze before every round after the first (the match start has its own)
const DEFUSE_RANGE := 1.8 # horizontal metres from the bomb a defuser may stand
const HOLD_DRIFT := 0.8 # moving this far from where the plant/defuse started cancels it
const SITE_HEIGHT := 2.6 # how far above/below a site's floor still counts as on it
# The bomb ends everything near it, like CS: everyone inside LETHAL_RADIUS dies (own team too, through
# walls), and from there the damage falls off to nothing at BLAST_RADIUS. Playtest: the old 12 m blast
# that was lethal to ~8.8 m read as a grenade, and players beside the site walked away from it.
const LETHAL_RADIUS := 14.0
const BLAST_RADIUS := 22.0
const EDGE_DAMAGE := 140.0 # at LETHAL_RADIUS: exactly 100 HP + 40 armour
const KILL_DAMAGE := 999.0
const SYNC_EVERY := 1.0 # s between clock syncs while a round runs (events sync at once)
const TEAM_NAMES := ["BLUE", "ORANGE"]

## Phases of one round.
const FREEZE := 0
const LIVE := 1
const POST := 2
const OVER := 3
## Bomb states.
const NONE := 0
const CARRIED := 1
const DROPPED := 2
const PLANTED := 3
const DEFUSED := 4
const EXPLODED := 5
## What the actor is doing.
const ACT_NONE := 0
const ACT_PLANT := 1
const ACT_DEFUSE := 2
## Why a round ended (wire ids, HUD wording in DefuseStatus).
const WHY_NONE := 0
const WHY_ELIMINATED := 1
const WHY_EXPLODED := 2
const WHY_DEFUSED := 3
const WHY_TIME := 4

## Wire order of sync_defuse. `pos` is the dropped/planted bomb; the carrier's bomb is on its pawn.
const PACK_KEYS := ["phase", "round", "wins_a", "wins_b", "attack", "time_left", "bomb", "carrier", "pos",
	"site", "fuse", "act", "actor", "prog", "winner", "why", "planter"]


## The map has bomb sites, so Defuse can be played there.
static func available(map_id: StringName) -> bool:
	return Maps.bomb_sites(map_id).size() >= 2


## Every machine: a clean state for a new match (wins 0-0, round 1, Blue attacks first).
static func setup(g: Node) -> void:
	g.defuse = fresh()


static func fresh() -> Dictionary:
	return {
		"phase": FREEZE, "round": 1, "wins_a": 0, "wins_b": 0, "attack": 0, "time_left": ROUND_TIME,
		"bomb": NONE, "carrier": 0, "pos": Vector3.ZERO, "site": -1, "fuse": 0.0, "act": ACT_NONE,
		"actor": 0, "prog": 0.0, "winner": -1, "why": WHY_NONE, "planter": 0,
		# Authority only, never on the wire:
		"hold": {}, "anchor": Vector3.ZERO, "act_hp": 0.0, "had": [false, false], "safe": Vector3.ZERO,
		"target": 0, "sync_t": 0.0, "next_carrier": 0,
	}


## Attack and defence of `team` this round.
static func attacking(g: Node, team: int) -> bool:
	return g.is_defuse() and int(g.defuse.get("attack", 0)) == team


static func defending_team(g: Node) -> int:
	return 1 - int(g.defuse.get("attack", 0))


static func wins(g: Node, team: int) -> int:
	return int(g.defuse.get("wins_a" if team == 0 else "wins_b", 0))


## Which spawn yard `team` starts in: attackers side 0 (+Z), defenders side 1 (-Z). Outside Defuse a
## team's own yard.
static func spawn_side(g: Node, team: int) -> int:
	if not g.is_defuse():
		return team
	return 0 if attacking(g, team) else 1


## Spawn for `p` this round: its rank among its own team picks a point in its side's yard, so a team
## never shares a spot and a round start puts everyone back in the same order.
static func spawn_xform(g: Node, p: Player) -> Transform3D:
	var side := spawn_side(g, p.team_id)
	var list: Array = Maps.team_spawns(g.map_id, side)
	var rank := 0
	for o in g.players():
		if o != p and o.team_id == p.team_id and _spawn_order(o) < _spawn_order(p):
			rank += 1
	var pos: Vector3 = list[rank % list.size()]
	return Transform3D(Basis(Vector3.UP, Maps.spawn_yaw(pos, side, false)), pos)


## Humans first, then bots by slot: a human always gets the front of the yard.
static func _spawn_order(p: Player) -> int:
	return absi(p.peer_id) + (0 if not p.is_bot else 100000)


## A freeze between two Defuse rounds, not the match's own start: the match is one Game round, so the
## round-end card (#324) keeps counting through it. next_round sends the new round before the freeze.
static func between_rounds(g: Node) -> bool:
	return g.is_defuse() and not g.defuse.is_empty() and int(g.defuse.get("round", 1)) > 1


## A death in Defuse waits for the next round instead of the respawn timer.
static func blocks_respawn(g: Node) -> bool:
	return g.is_defuse() and g._round_active


## Authority, at the match start (MatchFlow.start_round): 0-0, round 1, before anyone respawns.
static func reset(g: Node) -> void:
	setup(g)
	broadcast(g)


## Authority: the freeze is over (the match's first, or one between rounds): the round goes live.
## The bomb goes to an attacker and the bots get this round's target site.
static func go_live(g: Node) -> void:
	var d: Dictionary = g.defuse
	d.phase = LIVE
	d.time_left = ROUND_TIME
	d.bomb = NONE
	d.carrier = 0
	d.site = -1
	d.fuse = 0.0
	d.planter = 0
	d.winner = -1
	d.why = WHY_NONE
	_stop_act(d)
	d.hold = {}
	d.had = [team_size(g, 0) > 0, team_size(g, 1) > 0]
	var sites := Maps.bomb_sites(g.map_id)
	d.target = g.rng().randi_range(0, maxi(sites.size() - 1, 0))
	var carrier := pick_carrier(g)
	if carrier:
		d.bomb = CARRIED
		d.carrier = carrier.peer_id
		d.safe = carrier.global_position
		_event(g, "carrier", carrier.team_id, carrier.peer_id)
	broadcast(g)


## A living attacker for the bomb: the humans take turns, else a bot picked by the match generator.
static func pick_carrier(g: Node) -> Player:
	var humans: Array[Player] = []
	var bots: Array[Player] = []
	for p in g.players():
		if p.is_dead or not attacking(g, p.team_id):
			continue
		(bots if p.is_bot else humans).append(p)
	if not humans.is_empty():
		humans.sort_custom(func(a: Player, b: Player) -> bool: return a.peer_id < b.peer_id)
		var i := int(g.defuse.get("next_carrier", 0)) % humans.size()
		g.defuse.next_carrier = i + 1
		return humans[i]
	if bots.is_empty():
		return null
	bots.sort_custom(func(a: Player, b: Player) -> bool: return a.peer_id > b.peer_id)
	return bots[g.rng().randi_range(0, bots.size() - 1)]


static func team_size(g: Node, team: int) -> int:
	var n := 0
	for p in g.players():
		if p.team_id == team:
			n += 1
	return n


static func alive(g: Node, team: int) -> int:
	var n := 0
	for p in g.players():
		if p.team_id == team and not p.is_dead:
			n += 1
	return n


## Every machine, every physics tick in Defuse: the authority runs the round; clients count its clocks.
static func tick_any(g: Node, delta: float) -> void:
	if not g.is_defuse() or g.defuse.is_empty():
		return
	if g._is_match_authority():
		tick(g, delta)
	else:
		count_down(g.defuse, delta)


## Client: the clocks between two syncs.
static func count_down(d: Dictionary, delta: float) -> void:
	var ph := int(d.phase)
	if ph == FREEZE or ph == POST or (ph == LIVE and int(d.bomb) != PLANTED):
		d.time_left = maxf(float(d.time_left) - delta, 0.0)
	if ph == LIVE and int(d.bomb) == PLANTED:
		d.fuse = maxf(float(d.fuse) - delta, 0.0)
	if int(d.act) != ACT_NONE:
		d.prog = float(d.prog) + delta


## Authority, every physics tick while the match runs.
static func tick(g: Node, delta: float) -> void:
	if not g._round_active:
		return
	var d: Dictionary = g.defuse
	match int(d.phase):
		FREEZE:
			d.time_left = float(d.time_left) - delta
			if float(d.time_left) <= 0.0:
				g.end_freeze() # MatchFlow.end_freeze → go_live
		LIVE:
			tick_live(g, delta)
		POST:
			d.time_left = float(d.time_left) - delta
			if float(d.time_left) <= 0.0:
				next_round(g)
	if int(d.phase) == LIVE:
		d.sync_t = float(d.sync_t) + delta
		if float(d.sync_t) >= SYNC_EVERY:
			broadcast(g)


## One live tick, in a fixed order: the fuse before the defuse (a defuse that finishes on the tick the
## bomb goes off is too late), the bomb, the plant/defuse, then the win checks.
static func tick_live(g: Node, delta: float) -> void:
	var d: Dictionary = g.defuse
	if int(d.bomb) == PLANTED:
		d.fuse = float(d.fuse) - delta
		if float(d.fuse) <= 0.0:
			explode(g)
			return
	else:
		d.time_left = float(d.time_left) - delta
	tick_bomb(g)
	tick_act(g, delta)
	if int(d.phase) == LIVE:
		check_round_end(g)


## Carrier, drop and pickup. A carrier that died or left drops the bomb where it last stood safely.
static func tick_bomb(g: Node) -> void:
	var d: Dictionary = g.defuse
	if int(d.bomb) == CARRIED:
		var c: Player = g.player_for_peer(int(d.carrier))
		if c == null or c.is_dead:
			drop(g, c)
		elif c.global_position.y > g.map_kill_y + 1.0 and _on_floor(c):
			d.safe = c.global_position
	if int(d.bomb) != DROPPED:
		return
	for p in g.players():
		if p.is_dead or not attacking(g, p.team_id):
			continue
		if Objective.in_zone(p.global_position, d.pos):
			d.bomb = CARRIED
			d.carrier = p.peer_id
			d.safe = p.global_position
			_event(g, "picked", p.team_id, p.peer_id)
			broadcast(g)
			return


static func drop(g: Node, c: Player) -> void:
	var d: Dictionary = g.defuse
	var at: Vector3 = d.safe
	if c != null and c.global_position.y > g.map_kill_y + 1.0 and _on_floor(c):
		at = c.global_position
	var by := int(d.carrier)
	if int(d.act) == ACT_PLANT:
		_stop_act(d)
	d.bomb = DROPPED
	d.carrier = 0
	d.pos = at
	_event(g, "dropped", int(d.attack), by)
	broadcast(g)


## A body stands on something: a short ray under it. The server's copy of a remote human has no
## reliable is_on_floor, so the ray is the one test for every pawn.
static func _on_floor(p: Player) -> bool:
	if not p.is_inside_tree():
		return false
	var from := p.global_position + Vector3(0, 0.3, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -0.75, 0))
	q.collision_mask = 1
	return not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Index of the site `pos` stands on, or -1.
static func site_at(map_id: StringName, pos: Vector3) -> int:
	var sites := Maps.bomb_sites(map_id)
	for i in sites.size():
		var s: Dictionary = sites[i]
		var c: Vector3 = s.pos
		if Vector2(pos.x - c.x, pos.z - c.z).length() <= float(s.radius) and absf(pos.y - c.y) <= SITE_HEIGHT:
			return i
	return -1


## Authority: Interact held or let go by `peer` (a client's request_defuse_hold, a bot, the host).
static func set_hold(g: Node, peer: int, on: bool) -> void:
	if g.defuse.is_empty():
		return
	if on:
		g.defuse.hold[peer] = true
	else:
		g.defuse.hold.erase(peer)


static func holding(g: Node, peer: int) -> bool:
	return bool(g.defuse.get("hold", {}).get(peer, false))


## Plant and defuse progress. The actor holds Interact and stays where it started (HOLD_DRIFT); a
## defuser also loses the progress to any damage. Letting go starts over, like the real thing.
static func tick_act(g: Node, delta: float) -> void:
	var d: Dictionary = g.defuse
	if int(d.act) != ACT_NONE:
		var a: Player = g.player_for_peer(int(d.actor))
		if not _act_still_ok(g, a):
			_stop_act(d)
			broadcast(g)
		else:
			d.prog = float(d.prog) + delta
			var done := PLANT_TIME if int(d.act) == ACT_PLANT else DEFUSE_TIME
			if float(d.prog) >= done:
				if int(d.act) == ACT_PLANT:
					plant(g, a)
				else:
					defused(g, a)
			return
	_try_start_act(g)


static func _act_still_ok(g: Node, a: Player) -> bool:
	var d: Dictionary = g.defuse
	if a == null or a.is_dead or g.play_locked() or not holding(g, a.peer_id):
		return false
	var at := a.global_position
	var anchor: Vector3 = d.anchor
	if Vector2(at.x - anchor.x, at.z - anchor.z).length() > HOLD_DRIFT or absf(at.y - anchor.y) > 0.6:
		return false
	if int(d.act) == ACT_PLANT:
		return int(d.bomb) == CARRIED and int(d.carrier) == a.peer_id and site_at(g.map_id, at) >= 0
	if g.hp_of(a) < float(d.act_hp) - 0.01:
		return false # shot while defusing
	return int(d.bomb) == PLANTED and near_bomb(d, at)


static func near_bomb(d: Dictionary, at: Vector3) -> bool:
	var b: Vector3 = d.pos
	return Vector2(at.x - b.x, at.z - b.z).length() <= DEFUSE_RANGE and absf(at.y - b.y) <= 2.2


static func _try_start_act(g: Node) -> void:
	var d: Dictionary = g.defuse
	if g.play_locked():
		return
	if int(d.bomb) == CARRIED:
		var c: Player = g.player_for_peer(int(d.carrier))
		if c and not c.is_dead and holding(g, c.peer_id) and site_at(g.map_id, c.global_position) >= 0 and _on_floor(c):
			_start_act(g, ACT_PLANT, c)
	elif int(d.bomb) == PLANTED:
		for p in g.players():
			if p.is_dead or attacking(g, p.team_id) or not holding(g, p.peer_id):
				continue
			if near_bomb(d, p.global_position):
				_start_act(g, ACT_DEFUSE, p)
				return


static func _start_act(g: Node, kind: int, a: Player) -> void:
	var d: Dictionary = g.defuse
	d.act = kind
	d.actor = a.peer_id
	d.prog = 0.0
	d.anchor = a.global_position
	d.act_hp = g.hp_of(a)
	broadcast(g)


static func _stop_act(d: Dictionary) -> void:
	d.act = ACT_NONE
	d.actor = 0
	d.prog = 0.0


static func plant(g: Node, a: Player) -> void:
	var d: Dictionary = g.defuse
	d.site = site_at(g.map_id, a.global_position)
	d.pos = _floor_under(a)
	d.bomb = PLANTED
	d.planter = a.peer_id
	d.carrier = 0
	d.fuse = FUSE_TIME
	_stop_act(d)
	d.hold.erase(a.peer_id) # a fresh press is needed for anything else
	_event(g, "planted", a.team_id, a.peer_id)
	broadcast(g)


static func _floor_under(p: Player) -> Vector3:
	var from := p.global_position + Vector3(0, 0.5, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -3.0, 0))
	q.collision_mask = 1
	var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else p.global_position


static func defused(g: Node, a: Player) -> void:
	var d: Dictionary = g.defuse
	d.bomb = DEFUSED
	_stop_act(d)
	_event(g, "defused", a.team_id, a.peer_id)
	end_round(g, a.team_id, WHY_DEFUSED)


## The fuse ran out: everyone near the bomb dies (walls do not help), the attackers take the round.
static func explode(g: Node) -> void:
	var d: Dictionary = g.defuse
	d.bomb = EXPLODED
	d.fuse = 0.0
	_stop_act(d)
	var at: Vector3 = d.pos
	var planter := int(d.planter)
	_event(g, "exploded", int(d.attack), planter)
	for p in g.players():
		if p.is_dead:
			continue
		var dist := at.distance_to(p.global_position + Vector3(0, 1, 0))
		if dist > BLAST_RADIUS:
			continue
		var by: int = planter if p.team_id != int(d.attack) and g.player_for_peer(planter) != null else p.peer_id
		p.apply_hit(p.global_position + Vector3(0, 1, 0), Vector3.UP, blast_damage(dist), false, by, &"bomb", 1.0, at)
	Knockback.blast(at, BLAST_RADIUS, Knockback.GRENADE_POWER * 1.6, 0, -1)
	end_round(g, int(d.attack), WHY_EXPLODED)


## Damage at `dist` metres from the bomb: a kill inside LETHAL_RADIUS, then EDGE_DAMAGE falling to 0
## at BLAST_RADIUS.
static func blast_damage(dist: float) -> float:
	if dist <= LETHAL_RADIUS:
		return KILL_DAMAGE
	if dist >= BLAST_RADIUS:
		return 0.0
	return EDGE_DAMAGE * (1.0 - (dist - LETHAL_RADIUS) / (BLAST_RADIUS - LETHAL_RADIUS))


## Wipe-outs and the clock. A team that had nobody when the round went live (a solo test match) is
## never wiped out, so a lone player can still practise the plant.
static func check_round_end(g: Node) -> void:
	var d: Dictionary = g.defuse
	var att := int(d.attack)
	var def := 1 - att
	var had: Array = d.had
	if bool(had[def]) and alive(g, def) == 0:
		end_round(g, att, WHY_ELIMINATED)
	elif int(d.bomb) != PLANTED and bool(had[att]) and alive(g, att) == 0:
		end_round(g, def, WHY_ELIMINATED)
	elif int(d.bomb) != PLANTED and float(d.time_left) <= 0.0:
		end_round(g, def, WHY_TIME)


## Authority: `winner` takes the round. The deciding round ends the match there (board, killcam);
## any other waits POST_TIME for the next.
static func end_round(g: Node, winner: int, why: int) -> void:
	var d: Dictionary = g.defuse
	if int(d.phase) != LIVE:
		return # idempotent: a second cause in the same tick changes nothing
	var key := "wins_a" if winner == 0 else "wins_b"
	d[key] = int(d[key]) + 1
	d.winner = winner
	d.why = why
	d.phase = POST
	d.time_left = POST_TIME
	_stop_act(d)
	d.hold = {}
	var over := int(d[key]) >= ROUNDS_TO_WIN
	if over:
		d.phase = OVER
	broadcast(g) # the state first: the HUD reads why and who from it when the event lands
	_event(g, "round", winner, 0)
	if over and g._round_active:
		g._end_round_team(winner)


## Authority: everyone back in their yard for the next round; the sides swap after the first half.
static func next_round(g: Node) -> void:
	var d: Dictionary = g.defuse
	d.round = int(d.round) + 1
	var swap := int(d.round) == ROUNDS_TO_WIN # rounds 1..5 one way, 6.. the other
	if swap:
		d.attack = 1 - int(d.attack)
	d.phase = FREEZE
	d.time_left = FREEZE_TIME
	d.bomb = NONE
	d.carrier = 0
	d.winner = -1
	d.why = WHY_NONE
	_stop_act(d)
	for p in g.players():
		var id: int = p.peer_id
		RcXd.abort_for(id)
		LosHands.abort_for(id)
		Overdrive.abort_for(id)
		Meteor.abort_for(id)
	g._clear_round_streaks()
	g.clear_radar()
	for p in g.players():
		g.respawn_pawn(p)
	broadcast(g) # before the freeze: a client reads the new round number when the freeze lands
	g.set_round_frozen(true)
	if swap:
		_event(g, "swap", int(d.attack), 0)


## Authority: a human who joins while a round runs sits it out (dead, spectating) until the next one.
## After main.gd's last roster push (1 s), so the joiner has its own pawn when the death arrives.
static func on_join(g: Node, peer: int) -> void:
	if not g.is_defuse() or not g._round_active:
		return
	g.get_tree().create_timer(1.2).timeout.connect(func() -> void: sit_out(g, peer))


static func sit_out(g: Node, peer: int) -> void:
	var d: Dictionary = g.defuse
	var p: Player = g.player_for_peer(peer)
	if p == null or p.is_dead or not g.is_defuse() or not g._round_active:
		return
	if int(d.phase) != LIVE and int(d.phase) != POST:
		return
	g.set_hp(p, 0.0)
	if g.is_networked():
		g.broadcast_hurt.rpc(p.peer_id, 0.0, true, Vector3.INF, 0)
	else:
		p.apply_hurt_state(0.0, true)


## Wire form of the state (PACK_KEYS order). Authority-only keys stay home.
static func pack(d: Dictionary) -> Array:
	var out: Array = []
	for k in PACK_KEYS:
		out.append(d.get(k))
	return out


static func unpack(d: Dictionary, a: Array) -> void:
	if a.size() < PACK_KEYS.size():
		return
	for i in PACK_KEYS.size():
		d[PACK_KEYS[i]] = a[i]


static func broadcast(g: Node) -> void:
	g.defuse.sync_t = 0.0
	var packed := pack(g.defuse)
	g.defuse_changed.emit()
	if g.is_networked() and g.multiplayer.is_server():
		g.sync_defuse.rpc(packed)


## Late joiner: the round as it stands.
static func send_to(g: Node, peer: int) -> void:
	if g.is_defuse() and not g.defuse.is_empty():
		g.sync_defuse.rpc_id(peer, pack(g.defuse))


## Client (sync_defuse).
static func apply(g: Node, packed: Array) -> void:
	if g.defuse.is_empty():
		setup(g)
	unpack(g.defuse, packed)
	g.defuse_changed.emit()


## Event `kind` (carrier / picked / dropped / planted / defused / exploded / round / swap) for `team`,
## by `peer` (0: nobody). Every machine plays its own effects from it (DefuseProps, the HUD).
static func _event(g: Node, kind: String, team: int, peer: int) -> void:
	g._apply_defuse_event(kind, team, peer)
	if g.is_networked() and g.multiplayer.is_server():
		g.sync_defuse_event.rpc(kind, team, peer)


## Where the bomb is in the world right now (on its carrier when carried and we know the pawn).
static func bomb_world_pos(g: Node) -> Vector3:
	var d: Dictionary = g.defuse
	if int(d.get("bomb", NONE)) == CARRIED:
		var c: Player = g.player_for_peer(int(d.carrier))
		if c:
			return c.global_position
	return d.get("pos", Vector3.ZERO)


## Does `team` know where the bomb is (minimap, HUD)? The attackers always; the defenders once it is
## planted (they hear it).
static func bomb_known(g: Node, team: int) -> bool:
	var b := int(g.defuse.get("bomb", NONE))
	if b == PLANTED:
		return true
	return attacking(g, team) and (b == CARRIED or b == DROPPED)


## Local player: Interact pressed or let go. The host decides at once; a client asks the server.
static func local_hold(g: Node, peer: int, on: bool) -> void:
	if g._is_match_authority():
		set_hold(g, peer, on)
	elif g.is_networked():
		g.request_defuse_hold.rpc_id(1, on)
