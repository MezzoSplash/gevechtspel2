class_name BotDefuse
extends RefCounted
## #161: a bot's side of Defuse, static like BotTricks. `goal` is where to walk while nobody is in sight
## (the brain's objective walk, as CTF.bot_goal is for CTF); `tick` is the hold itself: on its site with
## the bomb, or at the planted bomb as a defender, the bot stands still and holds Interact while nobody
## is in sight. A plant or defuse that is nearly done is finished even under fire.


## True when the bot spends this tick planting or defusing; the brain then only moves it (to a stop).
static func tick(b: BotBrain, enemy: Player, delta: float) -> bool:
	var p := b.pawn
	if not Game.is_defuse() or Game.defuse.is_empty():
		return false
	var want := wants_hold(Game, p)
	if want and enemy != null and b._can_see(enemy) and not nearly_done(Game, p):
		want = false
	Defuse.set_hold(Game, p.peer_id, want)
	if not want:
		return false
	p.is_sprinting = false
	var stop := Player.GROUND_FRICTION * Player.WALK_SPEED * delta
	p.velocity.x = move_toward(p.velocity.x, 0.0, stop)
	p.velocity.z = move_toward(p.velocity.z, 0.0, stop)
	return true


## Bots: where to go while nobody is in sight (Vector3.INF: no Defuse goal, fight as usual). The carrier
## takes the bomb to this round's target site and the other attackers walk with it; a dropped bomb pulls
## every attacker; after the plant they guard around it. Defenders spread over the sites by slot and
## all go for a planted bomb.
static func goal(g: Node, p: Player) -> Vector3:
	if not g.is_defuse() or g.defuse.is_empty() or int(g.defuse.phase) != Defuse.LIVE:
		return Vector3.INF
	var d: Dictionary = g.defuse
	var sites := Maps.bomb_sites(g.map_id)
	if sites.is_empty():
		return Vector3.INF
	var bomb := int(d.bomb)
	var ring := _slot_ring(p)
	if Defuse.attacking(g, p.team_id):
		var target: Vector3 = sites[clampi(int(d.target), 0, sites.size() - 1)].pos
		if bomb == Defuse.CARRIED and int(d.carrier) == p.peer_id:
			return target
		if bomb == Defuse.CARRIED:
			return Defuse.bomb_world_pos(g) + ring * 3.5
		if bomb == Defuse.DROPPED:
			return d.pos
		if bomb == Defuse.PLANTED:
			return (d.pos as Vector3) + ring * 5.0
		return target
	if bomb == Defuse.PLANTED:
		return d.pos
	var guard: Vector3 = sites[absi(p.peer_id) % sites.size()].pos
	return guard + ring * 2.0


## A fixed direction per bot slot, so a squad spreads around a point instead of queueing on it.
static func _slot_ring(p: Player) -> Vector3:
	var a := float(absi(p.peer_id) % 8) / 8.0 * TAU
	return Vector3(cos(a), 0.0, sin(a))


## Bots: this pawn should stand still and hold Interact now (the carrier inside its site, a defender
## at the planted bomb).
static func wants_hold(g: Node, p: Player) -> bool:
	if not g.is_defuse() or g.defuse.is_empty() or int(g.defuse.phase) != Defuse.LIVE or p.is_dead:
		return false
	var d: Dictionary = g.defuse
	if Defuse.attacking(g, p.team_id):
		if int(d.bomb) != Defuse.CARRIED or int(d.carrier) != p.peer_id:
			return false
		var i := Defuse.site_at(g.map_id, p.global_position)
		if i < 0:
			return false
		var c: Vector3 = Maps.bomb_sites(g.map_id)[i].pos
		return Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length() <= float(Maps.bomb_sites(g.map_id)[i].radius) * 0.75
	return int(d.bomb) == Defuse.PLANTED and Defuse.near_bomb(d, p.global_position)


## A plant or defuse by `p` that is close enough to done to finish even with an enemy in sight.
static func nearly_done(g: Node, p: Player) -> bool:
	var d: Dictionary = g.defuse
	if int(d.get("actor", 0)) != p.peer_id or int(d.act) == Defuse.ACT_NONE:
		return false
	var total := Defuse.PLANT_TIME if int(d.act) == Defuse.ACT_PLANT else Defuse.DEFUSE_TIME
	return total - float(d.prog) <= 1.5 or (int(d.act) == Defuse.ACT_DEFUSE and float(d.fuse) <= Defuse.DEFUSE_TIME + 1.0)
