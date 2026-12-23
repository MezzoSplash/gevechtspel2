class_name MeteorAim
extends RefCounted
## Where a Meteor (#619) can go: how far up from here, and which floor under the look it comes down on.
## Only the map's own collision and the look go in, so the owner's marker and the server's landing are
## the same spot.

const REACH := 22.0 # m over the ground from where it hangs
const RAY := 90.0 # m
const EYE := 1.6 # m over the feet
const FLOOR_Y := 0.7 # a floor's normal points up at least this much; steeper is a surf ramp or a wall
const BODY_R := 0.4
const BODY_H := 1.8
const TRIES := 8 # steps back toward the start when the spot under the look is no good

static var _bounds := AABB()
static var _bounds_of := 0 # instance id of the map `_bounds` was read from


## Metres a body at `feet` can go straight up, at most `most`.
static func rise(space: PhysicsDirectSpaceState3D, feet: Vector3, most: float) -> float:
	return maxf(_sweep(space, feet + Vector3.UP * (BODY_H - BODY_R), Vector3.UP * (most + 0.2)) * (most + 0.2) - 0.2, 0.0)


## The feet of a landing from `apex` with this look. `home` is the floor under the start, which always
## works: that is where the body came from.
static func landing(space: PhysicsDirectSpaceState3D, apex: Vector3, yaw: float, pitch: float, home: Vector3) -> Vector3:
	var eye := apex + Vector3.UP * EYE
	var dir := Vector3.FORWARD.rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	var to := eye + dir * RAY
	var top := eye.y
	var hit := _ray(space, eye, to)
	if not hit.is_empty():
		to = hit.position + hit.normal * (BODY_R + 0.15) # off a wall
		top = minf(to.y, eye.y)
	var flat := Vector3(to.x - eye.x, 0.0, to.z - eye.z)
	if flat.length() > REACH:
		flat = flat.limit_length(REACH)
		top = eye.y
	for i in TRIES:
		var over := apex + flat * (1.0 - float(i) / TRIES)
		var spot := floor_under(space, Vector3(over.x, top, over.z))
		if spot.is_finite() and _clear(space, apex, spot):
			return spot
		top = eye.y
	return home


## The floor to stand on below `from`, inside the map; Vector3.INF over the void or a slope.
static func floor_under(space: PhysicsDirectSpaceState3D, from: Vector3) -> Vector3:
	var hit := _ray(space, from, from + Vector3.DOWN * RAY)
	if hit.is_empty() or hit.normal.y < FLOOR_Y or hit.position.y <= Maps.kill_y(Game.map_id) or not inside(hit.position):
		return Vector3.INF
	return hit.position


## Within the map's four outer walls, not on top of them. Skyline has none: past its roofs is the void.
static func inside(at: Vector3) -> bool:
	var box := bounds()
	return not box.has_volume() or (at.x > box.position.x and at.x < box.end.x and at.z > box.position.z and at.z < box.end.z)


## The room between WallWest, WallEast, WallNorth and WallSouth, minus the body's own width.
static func bounds() -> AABB:
	var main := Game.get_tree().root.get_node_or_null("Main")
	var map := main.map_node as Node3D if main else null
	var id := map.get_instance_id() if map else 0
	if id != _bounds_of:
		_bounds_of = id
		_bounds = AABB()
		var w: Array = ["WallWest", "WallEast", "WallNorth", "WallSouth"].map(func(n: String) -> CSGBox3D:
			return map.get_node_or_null("Arena/" + n) as CSGBox3D if map else null)
		if w.all(func(n: CSGBox3D) -> bool: return n != null):
			var from := Vector3(w[0].global_position.x + w[0].size.x * 0.5 + BODY_R, -500.0, w[2].global_position.z + w[2].size.z * 0.5 + BODY_R)
			var to := Vector3(w[1].global_position.x - w[1].size.x * 0.5 - BODY_R, 500.0, w[3].global_position.z - w[3].size.z * 0.5 - BODY_R)
			_bounds = AABB(from, to - from)
	return _bounds


## The body fits on `spot`, and nothing is in the way of the fall.
static func _clear(space: PhysicsDirectSpaceState3D, apex: Vector3, spot: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = BODY_R - 0.04
	body.height = BODY_H - 0.1
	q.shape = body
	q.transform.origin = spot + Vector3.UP * (BODY_H * 0.5 + 0.06)
	q.collision_mask = 1
	if not space.intersect_shape(q, 1).is_empty():
		return false
	var mid := Vector3.UP * (BODY_H * 0.5 + 0.06)
	return _sweep(space, apex + mid, spot - apex) >= 1.0


## Share of `motion` a body-wide ball gets along before it touches the map.
static func _sweep(space: PhysicsDirectSpaceState3D, from: Vector3, motion: Vector3) -> float:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = BODY_R - 0.04
	q.shape = ball
	q.transform.origin = from
	q.motion = motion
	q.collision_mask = 1
	return space.cast_motion(q)[0]


static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	return space.intersect_ray(q)
