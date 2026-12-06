class_name WeaponSway
extends RefCounted
## #317: the viewmodel sway — the gun lags behind mouse turns and dips on landing. A spring, visual
## only: the camera and mouse look are untouched. Split out of `scripts/weapon.gd` as a pure move:
## the bodies are the old Weapon methods with the weapon passed in, and the state lives here.
## `Game.view_sway`: 0 off, 1 reduced (40%), 2 full.

const LOOK := 0.0035 # m of lag per rad/s of look speed
const MAX := 0.045 # m, per axis
const ROLL := 0.9 # rad of tilt per m of sideways lag
const SPRING := 90.0
const DAMP := 11.0
## Longest step the spring is allowed to take. At 60 fps that is the whole frame, so the feel
## there is the old one step. Above ~0.18 s the damper term `1 - DAMP * delta` goes past -1
## and one long frame (a hitch, a software render) throws the gun off screen.
const STEP := 1.0 / 60.0
const LAND_MIN_SPEED := 4.5 # m/s downwards that causes a dip
const LAND_DIP := 0.12 # m/s of downward kick per m/s of fall speed
const ADS := 0.15 # share of the sway left while aiming down sights
## Game.view_sway index: 0 off, 1 half, 2 full. Kept as a const so tick() allocates nothing.
const VIEW_K: Array[float] = [0.0, 0.4, 1.0]

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var rot := Vector3.ZERO
var last_yaw := 0.0
var last_pitch := 0.0
var started := false
var fall := 0.0


## One frame of sway; returns the offset the viewmodel is moved by.
func tick(w: Weapon, delta: float) -> Vector3:
	var pl := w.owner as Player
	var k: float = VIEW_K[clampi(Game.view_sway, 0, 2)]
	if pl == null or k <= 0.0 or delta <= 0.0:
		pos = Vector3.ZERO
		vel = Vector3.ZERO
		rot = Vector3.ZERO
		started = false
		return Vector3.ZERO
	var yaw := pl.rotation.y
	var pitch := pl.head.rotation.x
	if not started:
		last_yaw = yaw
		last_pitch = pitch
		started = true
	var yaw_rate := clampf(wrapf(yaw - last_yaw, -PI, PI) / delta, -25.0, 25.0)
	var pitch_rate := clampf((pitch - last_pitch) / delta, -25.0, 25.0)
	last_yaw = yaw
	last_pitch = pitch
	# Landing: remember the fall speed while airborne, dip on the frame it ends.
	if not pl.is_on_floor():
		fall = minf(pl.velocity.y, fall)
	else:
		if fall < -LAND_MIN_SPEED:
			vel.y -= (-fall) * LAND_DIP
		fall = 0.0
	var ads := 1.0 - w._ads_k * (1.0 - ADS)
	var target := Vector3(yaw_rate * LOOK, -pitch_rate * LOOK, 0.0)
	target.x = clampf(target.x, -MAX, MAX)
	target.y = clampf(target.y, -MAX, MAX)
	integrate(target, delta)
	var out := pos * k * ads
	rot = Vector3(0.0, -out.x * 2.0, -out.x * ROLL)
	return out


## Same semi-implicit step as before, repeated so no step is longer than STEP.
## The clamps are the net: x and z were unbounded, so a step that still ran away took the gun with it.
func integrate(target: Vector3, delta: float) -> void:
	var left := delta
	while left > 0.0000001:
		var h := minf(left, STEP)
		vel += ((target - pos) * SPRING - vel * DAMP) * h
		pos += vel * h
		pos.x = clampf(pos.x, -0.09, 0.09)
		pos.y = clampf(pos.y, -0.09, 0.05)
		pos.z = clampf(pos.z, -0.09, 0.09)
		left -= h


## Back to rest: the gun is not swaying (sway off, or a frame with no owner).
func reset() -> void:
	pos = Vector3.ZERO
	vel = Vector3.ZERO
	rot = Vector3.ZERO
	started = false
	fall = 0.0
