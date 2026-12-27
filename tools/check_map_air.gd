extends "res://tools/_check_base.gd"
## Smoke, sparks and dust on the maps (#632). Headless builds none of it, so this makes MapAir by hand:
## - `attach` gives nothing on a headless machine, so nothing on a dedicated server;
## - smoke inside the walls starts high above the roof around it, or lower and then thin;
## - what stands inside has its half-turn twin, so no side gets the smoke;
## - a spark lies on something;
## - no collision and no light, a small number of particles, and less of it on Low.

const HALF := { # inside of the outer walls (m)
	&"foundry": Vector2(32.0, 45.0), &"townhouses": Vector2(32.0, 48.0), &"rooftops": Vector2(32.0, 45.0),
	&"quay": Vector2(45.2, 61.2), &"skyline": Vector2(45.0, 60.0),
}
const HIGH_ABOVE := 10.0 # full smoke inside the walls: over everyone's head
const THIN_ABOVE := 2.5 # thin smoke: over the head of someone on that roof
const MAX_PARTICLES := 420


func _ready() -> void:
	for id: StringName in Maps.ORDER:
		await _map(id)
	print("MAP AIR CHECK: %s" % ("OK" if fails == 0 else "%d fail" % fails))
	finish()


func _map(id: StringName) -> void:
	_ok(MapAir.MAPS.has(id), "%s: has an entry" % id)
	var map := (load(str(Maps.info(id).scene)) as PackedScene).instantiate() as Node3D
	add_child(map)
	for i in 4:
		await get_tree().physics_frame
	_ok(MapAir.attach(map, id) == null, "%s: nothing on a headless machine" % id)
	var air := MapAir.new()
	air.setup(id)
	map.add_child(air)
	await get_tree().process_frame
	var cfg: Dictionary = MapAir.MAPS.get(id, {})
	var half: Vector2 = HALF[id]
	for s: Dictionary in cfg.get("smoke", []):
		var at: Vector3 = s.at
		if absf(at.x) > half.x or absf(at.z) > half.y:
			_ok(true, "%s: smoke at %s is outside the walls" % [id, at])
			continue
		var above := at.y - _floor_around(at)
		var need := THIN_ABOVE if s.get("thin", false) else HIGH_ABOVE
		_ok(above >= need, "%s: smoke at %s starts %.1f m above the roof (%.1f)" % [id, at, above, need])
		_ok(_has_twin(cfg.smoke, at), "%s: smoke at %s has its twin" % [id, at])
	for s: Dictionary in cfg.get("sparks", []):
		var at: Vector3 = s.at
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, at + Vector3.DOWN * 0.6, 1)
		_ok(not get_viewport().world_3d.direct_space_state.intersect_ray(q).is_empty(), "%s: sparks at %s lie on something" % [id, at])
	var count := 0
	for p in air.smoke + air.sparks:
		count += p.amount
	count += int(cfg.get("dust", 0))
	_ok(count > 0 and count <= MAX_PARTICLES, "%s: %d particles (max %d)" % [id, count, MAX_PARTICLES])
	_ok(air.find_children("*", "CollisionObject3D", true, false).is_empty() and air.find_children("*", "Light3D", true, false).is_empty(),
		"%s: no collision, no light" % id)
	# The Graphics setting, also when it changes during a match.
	var was: int = Game.gfx_quality
	Game.gfx_quality = Gfx.LOW
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(not air.dust.visible and air.sparks.all(func(p: GPUParticles3D) -> bool: return not p.visible)
		and air.smoke.all(func(p: GPUParticles3D) -> bool: return p.amount_ratio < 1.0), "%s: Low has no dust or sparks and half the smoke" % id)
	Game.gfx_quality = Gfx.HIGH
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(air.dust.visible and air.sparks.all(func(p: GPUParticles3D) -> bool: return p.emitting), "%s: all of it on High" % id)
	Game.gfx_quality = was
	map.queue_free()
	await get_tree().process_frame


## The highest thing someone can stand on around a source, 2.5 m out: past the chimney itself.
func _floor_around(at: Vector3) -> float:
	var best := -100.0
	for i in 8:
		var from := at + Vector3(2.5, 0.0, 0.0).rotated(Vector3.UP, TAU * i / 8.0)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 60.0, 1)
		var hit := get_viewport().world_3d.direct_space_state.intersect_ray(q)
		if hit:
			best = maxf(best, hit.position.y)
	return best


func _has_twin(list: Array, at: Vector3) -> bool:
	return list.any(func(s: Dictionary) -> bool: return (s.at as Vector3).distance_to(Vector3(-at.x, at.y, -at.z)) < 0.1)
