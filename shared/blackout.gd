class_name Blackout
extends RefCounted
## Blackout (#618): 20 s without a minimap for the enemy. The authority starts it, takes their UAVs down
## on the usual way out and tells everyone; every machine counts the time down for itself. A UAV they
## call in meanwhile does fly, and shows once the Blackout is over. In FFA it hits everyone but its owner.
## Static helpers on the Game autoload `g`, which keeps the state (`blackouts`).

const TIME := 20.0
const SFX := "res://assets/sounds/blackout.wav"


## Authority: `peer_id` spent the charge.
static func grant(g: GameState, peer_id: int) -> void:
	var team := Streaks.team_of(g, peer_id)
	for d: UavDrone in g.get_tree().get_nodes_in_group("uav_drone"):
		if d.hittable_by(team, peer_id):
			if g.is_networked():
				g.sync_uav_end.rpc(d.net_id, d.team, d.owner_peer, 0)
			Streaks.uav_end(g, d.net_id, d.team, d.owner_peer, 0)
	var by := Streaks.name_of(g, peer_id)
	if g.is_networked():
		g.sync_blackout.rpc(team, peer_id, TIME, by)
	apply(g, team, peer_id, TIME, by)


## Every machine. A second one of the same player starts the time again, it does not add up. Without a
## name (a late joiner) it starts in silence.
static func apply(g: GameState, team: int, peer: int, seconds: float, by_name: String) -> void:
	if not is_finite(seconds):
		return
	g.blackouts[peer] = {"team": team, "left": clampf(seconds, 0.0, TIME)}
	var hud := g.get_tree().get_first_node_in_group("hud") as Hud
	if hud == null or by_name == "" or g.local_team() < 0:
		return
	hud.streaks.play_announcer(SFX)
	if not g.is_enemy_ids(g.local_team(), team, g.multiplayer.get_unique_id(), peer):
		hud.show_popup(StreakDefs.name_of(&"blackout").to_upper(), Hud._POPUP_FRIENDLY, by_name, team)


static func tick(g: GameState, delta: float) -> void:
	for peer in g.blackouts.keys():
		g.blackouts[peer].left -= delta
		if g.blackouts[peer].left <= 0.0:
			g.blackouts.erase(peer)


## Is this pawn's minimap out?
static func hits(g: GameState, p: Player) -> bool:
	for peer in g.blackouts:
		if g.is_enemy_ids(p.team_id, int(g.blackouts[peer].team), p.peer_id, int(peer)):
			return true
	return false


static func send_to(g: GameState, peer_id: int) -> void:
	for peer in g.blackouts:
		g.sync_blackout.rpc_id(peer_id, int(g.blackouts[peer].team), int(peer), float(g.blackouts[peer].left), "")


static func clear(g: GameState) -> void:
	g.blackouts.clear()
