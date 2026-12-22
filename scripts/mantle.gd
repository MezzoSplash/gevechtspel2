class_name Mantle
extends RefCounted
## #593: the short pull-up. A jump that ends just under an edge used to hang against it; now the pawn is
## carried over it and keeps the speed it came with. It is velocity only (move_and_slide does the moving),
## so the server's position claims and every other screen see an ordinary, fast climb of 0.1 s.
## Local humans only: bots have their own movement and never start one. One of these per pawn.

const REACH := 0.5 # m above the feet the edge may be. A jump gets the feet to about 1.4 m, so 1.9 m in all
const MIN_CLIMB := 0.08 # m: lower than this the round foot slides over by itself
const CLIMB_SPEED := 5.0 # m/s up
const FALL_MAX := 6.0 # m/s: falling faster than this there is nothing to hold on to
const FACING := 0.5 # how squarely the stick points at the wall (cosine, 60 degrees)
const PAST := 0.52 # m from the body's middle to the spot on top that has to be floor (radius 0.4)
const EXIT_MIN := 3.5 # m/s over the edge, also from a jump on the spot
const MEMORY := 0.35 # s the speed from before the wall is kept for the exit
const LOW_TIME := 0.25 # s after the exit the pawn stays down when only a crouch fits

var left := 0.0 # s: the climb in progress, 0 = none; it can never outlive this
var low := 0.0 # s: held in a crouch, because standing does not fit up there
var count := 0 # pull-ups finished in this life
var _top := 0.0 # y of the edge
var _dir := Vector3.ZERO # into the wall
var _speed := Vector3.ZERO # horizontal velocity from before the wall
var _speed_t := 0.0


func reset() -> void:
	left = 0.0
	low = 0.0
	count = 0
	_speed = Vector3.ZERO
	_speed_t = 0.0


## Before move_and_slide: the climb sets the velocity, and at the top gives the old speed back.
func drive(p: Player, input_vec: Vector2, delta: float) -> void:
	low = maxf(low - delta, 0.0)
	if left <= 0.0:
		return
	left -= delta
	var climb := _top - p.global_position.y
	# `input_vec` is zero when dead or locked. A dive, the grapple and a blast (add_knockback) take over.
	if input_vec.y > -0.3 or p._diving or p.is_grappling() or climb > REACH + 0.1:
		left = 0.0
		low = 0.0
		return
	p._surf_t = 0.0 # the round foot on the edge looks like a surf ramp for a moment; it is not one
	p._was_surfing = false
	if climb > 0.02:
		p.velocity = _dir + Vector3.UP * minf(CLIMB_SPEED, (climb + 0.02) / delta)
		return
	left = 0.0
	count += 1
	var over := _dir * maxf(_speed.dot(_dir), EXIT_MIN) + (_speed - _dir * _speed.dot(_dir))
	p.velocity = Vector3(over.x, 0.0, over.z)
	if low > 0.0:
		low = LOW_TIME


## After move_and_slide, before the wallrun: starts a climb when the pawn is in the air, pushes at a wall
## and the edge is in reach but the jump will not make it. Along the wall the wallrun has it.
func look(p: Player, pre_move: Vector3, input_vec: Vector2, delta: float) -> void:
	_speed_t -= delta
	if left > 0.0:
		return
	if p.is_on_floor() or _speed_t <= 0.0:
		_speed = Vector3.ZERO
	if p.is_on_floor() or input_vec.y > -0.3 or p._wallrunning or p._diving or p.is_grappling():
		return
	var n := _wall(p)
	if n == Vector3.ZERO:
		return
	var horiz := Vector3(pre_move.x, 0.0, pre_move.z)
	var along := (horiz + n * -horiz.dot(n)).length()
	var wish := p.transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)
	if wish.normalized().dot(-n) < FACING or horiz.dot(-n) <= 0.05:
		return
	if p._in_sprint and along >= Player.WALLRUN_MIN_SPEED:
		return
	if horiz.length() >= _speed.length():
		_speed = horiz
		_speed_t = MEMORY
	if pre_move.y < -FALL_MAX:
		return
	var edge := find_edge(p, -n)
	if edge.is_empty() or _rise_left(p.velocity.y) > float(edge.y) - p.global_position.y + 0.05:
		return # no edge, or the jump gets there by itself
	_top = edge.y
	_dir = -n
	left = (_top - p.global_position.y) / CLIMB_SPEED + 0.1
	if edge.low:
		low = 1.0
		p.crouch = 1.0


## The horizontal normal of a wall this tick's move ran into, or zero.
static func _wall(p: Player) -> Vector3:
	for i in p.get_slide_collision_count():
		var n := p.get_slide_collision(i).get_normal()
		var h := Vector3(n.x, 0.0, n.z)
		if n.y > -0.1 and n.y < 0.9 and h.length_squared() > 0.09:
			return h.normalized()
	return Vector3.ZERO


## How much higher the body still gets at `vy` m/s up, with the slower gravity around the top of a jump.
static func _rise_left(vy: float) -> float:
	if vy <= 0.0:
		return 0.0
	var g := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var slow := minf(vy, Player.APEX_SPEED)
	return slow * slow / (2.0 * g * Player.APEX_GRAVITY_SCALE) + (vy * vy - slow * slow) / (2.0 * g)


## The edge in front of the pawn: {y, low (only a crouch fits)}, or {} when there is no flat
## top in reach, the face under it is a slope (a surf ramp), or there is no room above it.
static func find_edge(p: Player, dir: Vector3) -> Dictionary:
	var space := p.get_world_3d().direct_space_state
	var feet := p.global_position
	var over := feet + dir * PAST
	var hit := _ray(p, space, over + Vector3.UP * (REACH + 0.02), over + Vector3.UP * MIN_CLIMB)
	if hit.is_empty() or (hit.normal as Vector3).y < cos(p.floor_max_angle):
		return {}
	var top: Vector3 = hit.position
	var under := Vector3(feet.x, top.y - 0.05, feet.z)
	var face := _ray(p, space, under, under + dir * (PAST + 0.1))
	if face.is_empty() or absf((face.normal as Vector3).y) >= Player.WALLRUN_MAX_NY:
		return {}
	for h: float in [Player.STAND_CAPSULE, Player.CROUCH_CAPSULE]:
		if _fits(p, space, dir, top.y - feet.y, h):
			return {"y": top.y, "low": h < Player.STAND_CAPSULE}
	return {}


static func _ray(p: Player, space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1, [p.get_rid()])
	q.hit_back_faces = false
	return space.intersect_ray(q)


## Sweeps a body of height `h` up beside the wall and then over the edge. Swept, not tested at the end
## point: the maps are hollow meshes, and a body inside a solid touches nothing.
static func _fits(p: Player, space: PhysicsDirectSpaceState3D, dir: Vector3, climb: float, h: float) -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.37
	cap.height = h - 0.06
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1
	q.exclude = [p.get_rid()]
	q.transform = Transform3D(Basis.IDENTITY, p.global_position + Vector3.UP * (h * 0.5 + 0.02) - dir * 0.02)
	q.motion = Vector3.UP * (climb + 0.03)
	if space.cast_motion(q)[0] < 1.0:
		return false
	q.transform.origin += q.motion
	q.motion = dir * (PAST + 0.02)
	return space.cast_motion(q)[0] >= 1.0
