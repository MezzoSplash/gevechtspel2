class_name StreakBlast
extends RefCounted
## The blast of a streak that goes off (RC-XD, Meteor, Gravity Bomb): damage that falls off over a radius, a wall is a
## wall, no teammates. Server authority only; the push is Knockback's.


static func hit(owner_peer: int, owner_team: int, pos: Vector3, radius: float, damage: float, weapon_id: StringName, own_too := true) -> void:
	for p in Game.players():
		if p.is_dead or (p.peer_id == owner_peer and not own_too):
			continue
		if p.peer_id != owner_peer and p.team_id == owner_team and not Game.is_ffa():
			continue
		var dist := pos.distance_to(p.global_position + Vector3(0.0, 1.0, 0.0))
		if dist > radius or not reaches(pos, p):
			continue
		var dmg := damage * (1.0 - dist / radius)
		p.apply_hit(p.global_position + Vector3(0, 1, 0), Vector3.UP, dmg, false, owner_peer, weapon_id, 1.0, pos)


## Any of three heights clear means the blast reaches: a low wall does not shield a standing pawn.
static func reaches(pos: Vector3, p: Player) -> bool:
	var space := p.get_world_3d().direct_space_state
	for h in [1.0, 1.6, 0.3]:
		var query := PhysicsRayQueryParameters3D.create(pos, p.global_position + Vector3(0.0, h, 0.0))
		query.collision_mask = 1
		if space.intersect_ray(query).is_empty():
			return true
	return false
