class_name RcXdBlast
extends RefCounted
## #317: what the RC-XD does when it goes off — the damage falloff over a radius, a line-of-sight
## check per pawn so a wall is a wall, and the knockback handed to `Knockback`. Split out of
## `scripts/rc_xd.gd` as a pure move: the bodies are the old RcXd methods with the car passed in.
## Server authority only; the car's own machine never decides who got hit.

const RADIUS := 8.0
const DAMAGE := 220.0 # 100 HP out to about 4.4 m at the chest. 140 / 4.5 m only killed at their feet.


## Same rules as the grenade: no teammates, the driver can still hurt their own pawn.
func blast(car: RcXd, pos: Vector3) -> void:
	for n in car.get_tree().get_nodes_in_group("player"):
		var p := n as Player
		if p == null or p.is_dead:
			continue
		if p.peer_id != car.owner_peer and p.team_id == car.owner_team and not Game.is_ffa():
			continue
		var dist := pos.distance_to(p.global_position + Vector3(0.0, 1.0, 0.0))
		if dist > RADIUS or not reaches(car, pos, p):
			continue
		var dmg := DAMAGE * (1.0 - dist / RADIUS)
		p.apply_hit(p.global_position + Vector3(0, 1, 0), Vector3.UP, dmg, false, car.owner_peer, &"rcxd", 1.0, pos)
	Knockback.blast(pos, RADIUS, Knockback.RCXD_POWER, car.owner_peer, car.owner_team, car)


## Any of three heights clear means the blast reaches: a low wall does not shield a standing pawn.
func reaches(car: RcXd, pos: Vector3, p: Player) -> bool:
	var space := car.get_world_3d().direct_space_state
	for h in [1.0, 1.6, 0.3]:
		var query := PhysicsRayQueryParameters3D.create(pos, p.global_position + Vector3(0.0, h, 0.0))
		query.collision_mask = 1
		if space.intersect_ray(query).is_empty():
			return true
	return false
