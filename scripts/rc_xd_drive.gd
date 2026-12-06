class_name RcXdDrive
extends RefCounted
## #317: how the RC-XD drives — throttle and steering into a quake-style accel/grip step, wall
## bounces, the slope stick and the controls the driver gives. Split out of `scripts/rc_xd.gd` as a
## pure move: the bodies are the old RcXd methods with the car passed in, and the numbers are aliased
## back in `rc_xd.gd` so nothing else has to change.

const SPEED := 11.0 # top speed forward, m/s
const REVERSE := 6.0 # top speed backwards
const ACCEL := 16.0 # m/s² from standstill; fades to 0 at SPEED
const REVERSE_ACCEL := 11.0
const BRAKE := 30.0 # throttle against the roll
const COAST := 4.5 # rolling drag with no throttle
const TURN_STAND := 1.6 # rad/s when standing still (it can pivot, slowly)
const TURN_MAX := 3.8 # rad/s once moving
const TURN_FULL_SPEED := 4.0 # m/s at which TURN_MAX is reached
const TURN_HIGH_LOSS := 0.25 # share of TURN_MAX lost at top speed
const TURN_GAIN := 7.0 # rad/s per rad of error
const TURN_ACCEL := 20.0 # rad/s²: the wheel ramps, no instant snap
const TURN_RATE := 2.2 # rad/s that A/D add to the wish
const GRIP := 34.0 # m/s² that kill sideways speed
const DRIFT := 0.6 # share of GRIP lost at full lock and top speed: a short slide
const SLOPE_PULL := 0.7 # share of gravity along a slope (rolls down ramps)
const LAND_BOUNCE := 0.28 # share of a hard landing that bounces back up
const LAND_MIN := 3.5 # m/s downwards before it bounces
const WALL_BOUNCE := 0.35 # share of the impact speed that bounces off a wall
const WALL_KEEP := 0.85 # share of the speed along the wall that survives a hit
const WALL_MIN := 2.0 # m/s into the wall before it bounces


## One driving tick: read the driver, steer toward the wish, accelerate along the floor and let
## `move_and_slide` do the physics.
func step(car: RcXd, delta: float) -> void:
	read_controls(car, delta)
	car._kick_t = maxf(car._kick_t - delta, 0.0)
	var on_floor := car.is_on_floor() and car._kick_t <= 0.0
	var up := car.get_floor_normal() if on_floor else Vector3.UP
	var g := car.get_gravity()
	var v := car.velocity
	# Slope speed before the floor stick. Empty unless this step drove on the floor.
	var slope_v := Vector3.ZERO
	var had_slope := false
	# Steering: the wheel ramps toward the wish, faster with speed, a bit slower flat out.
	var fwd_flat := Vector3(-sin(car.yaw), 0.0, -cos(car.yaw))
	var v_long := v.dot(fwd_flat)
	var speed := absf(v_long)
	var rate := lerpf(TURN_STAND, TURN_MAX, clampf(speed / TURN_FULL_SPEED, 0.0, 1.0))
	rate *= 1.0 - TURN_HIGH_LOSS * clampf(speed / SPEED, 0.0, 1.0)
	if not on_floor:
		rate *= 0.35 # a little air control, no full steering in the air
	var want := clampf(wrapf(car._wish - car.yaw, -PI, PI) * TURN_GAIN, -rate, rate)
	car._turn = move_toward(car._turn, want, TURN_ACCEL * delta)
	car.yaw = wrapf(car.yaw + car._turn * delta, -PI, PI)
	fwd_flat = Vector3(-sin(car.yaw), 0.0, -cos(car.yaw))
	if on_floor:
		# Drive along the floor plane.
		var fwd := (fwd_flat - up * fwd_flat.dot(up)).normalized()
		var side := up.cross(fwd).normalized()
		v -= up * v.dot(up)
		var vf := v.dot(fwd)
		var vs := v.dot(side)
		if car._throttle > 0.05:
			if vf < -0.3:
				vf = move_toward(vf, 0.0, BRAKE * car._throttle * delta)
			else:
				vf = move_toward(vf, SPEED * car._throttle, ACCEL * car._throttle * (1.0 - clampf(vf / SPEED, 0.0, 1.0) * 0.6) * delta)
		elif car._throttle < -0.05:
			if vf > 0.3:
				vf = move_toward(vf, 0.0, BRAKE * -car._throttle * delta)
			else:
				vf = move_toward(vf, REVERSE * car._throttle, REVERSE_ACCEL * -car._throttle * delta)
		else:
			vf = move_toward(vf, 0.0, COAST * delta)
		var slide := DRIFT * clampf(absf(car._turn) / TURN_MAX, 0.0, 1.0) * clampf(absf(vf) / SPEED, 0.0, 1.0)
		vs = move_toward(vs, 0.0, GRIP * (1.0 - slide) * delta)
		v = fwd * vf + side * vs
		# Gravity along the slope, plus a light push into the floor so it stays put on flat ground.
		var g_slope := g - up * g.dot(up)
		v += g_slope * SLOPE_PULL * delta
		# The stick is only for this move. move_and_slide then drops world-Y, and the
		# uphill part of the stick would be all that is left of a descent.
		slope_v = v
		had_slope = true
		if v.dot(Vector3.UP) <= 0.0:
			v -= up * 0.5
	else:
		v += g * delta
	car.velocity = v
	var before := car.velocity
	car.move_and_slide()
	var bumped := bump(car, before)
	var now_floor := car.is_on_floor()
	if had_slope and now_floor and not bumped:
		keep_slope_speed(car, slope_v, fwd_flat, before)
	if now_floor and not car._was_floor and car._prev_vel.y < -LAND_MIN:
		# Hard landing: a small hop back up and a kick in the body.
		car.velocity.y = -car._prev_vel.y * LAND_BOUNCE
		car._bob_v -= absf(car._prev_vel.y) * 0.25
		car._tilt_v.x -= absf(car._prev_vel.y) * 0.12
	car._was_floor = now_floor
	car._prev_vel = car.velocity
	car.rotation.x = 0.0
	car.rotation.z = 0.0
	car.rotation.y = car.yaw


## Walls: bounce back a little instead of a dead stop. Floors and ramps are left alone.
## True when a wall took the hit, so the caller does not paste the pre-hit speed back.
func bump(car: RcXd, before: Vector3) -> bool:
	for i in car.get_slide_collision_count():
		var c := car.get_slide_collision(i)
		var n := c.get_normal()
		if absf(n.y) > 0.6:
			continue
		var into := -before.dot(n)
		if into < WALL_MIN:
			continue
		var along := before - n * before.dot(n)
		along.y = car.velocity.y
		car.velocity = Vector3(along.x * WALL_KEEP, along.y, along.z * WALL_KEEP) + n * into * WALL_BOUNCE
		car._tilt_v.y += signf(n.dot(car.global_basis.x)) * into * 0.15
		car._tilt_v.x += into * 0.08
		car._turn *= 0.3
		return true
	return false


## A slope steals speed: move_and_slide gives the uphill stick a downhill push that lands on the
## floor between the move and the speed we keep. Before the stick, remember the speed along it;
## after it, write the slope speed back. The next frame then brakes as if the wheels were in mud.
func keep_slope_speed(car: RcXd, wish: Vector3, heading: Vector3, before: Vector3) -> void:
	var n := car.get_floor_normal()
	var fwd := heading - n * heading.dot(n)
	if fwd.length_squared() < 0.0001:
		return
	fwd = fwd.normalized()
	var side := n.cross(fwd).normalized()
	var scale := 1.0
	var before_h := Vector2(before.x, before.z).length()
	var got_h := Vector2(car.velocity.x, car.velocity.z).length()
	if before_h > 0.4 and got_h < before_h - 0.15:
		scale = got_h / before_h
	car.velocity = (fwd * wish.dot(fwd) + side * wish.dot(side)) * scale


## The local driver reads the keyboard; a follow copy trusts the synced input until it goes stale.
func read_controls(car: RcXd, delta: float) -> void:
	if car._local_driver():
		if car._detonating or Game.pause_open or Game.play_locked() or Game.chat_open:
			car._throttle = 0.0
			return
		car._wish += Input.get_axis("move_right", "move_left") * TURN_RATE * delta
		var forward := Input.get_action_strength("move_forward")
		var back := Input.get_action_strength("move_back")
		car._throttle = clampf(forward - back, -1.0, 1.0)
		return
	car._wish = car._net_yaw
	car._throttle = 0.0 if car._input_age > RcXd.INPUT_STALE else car._net_throttle
