class_name PawnView
extends RefCounted
## Where the local player's eye is drawn (#591). The body moves once per physics tick (60 a second), the
## screen may draw 240 frames a second: without this the camera stood still for three frames out of four.
## Every frame the camera is put between the last two ticks: position, eye height (crouch, step-ups),
## and the move tilt and pitch. Drawing only: the pawn, the tick rate and the network never see it, and
## the look direction is not touched, so the mouse stays instant. Shots leave from the camera, so they
## go where the crosshair is drawn.
## Anything that moves the pawn outside its own tick (respawn, correction, LOS snap) is a cut, not a
## path: the camera is there on the next frame. The same goes for a pawn that did not tick.

var _from := Vector3.ZERO # the pawn after the tick before last
var _to := Vector3.ZERO # and after the last one
var _eye := Vector2.ZERO # eye height above the pawn: before, after
var _pitch := Vector2.ZERO # CameraFeel.move_pitch: before, after
var _roll := Vector2.ZERO # CameraFeel.move_roll: before, after
var _tick := -1 # the physics frame the last tick ran in; -1 = no path to draw


## Before the tick moves the body. Not where the last tick left it: someone else moved it, start here.
func tick_begin(p: Player) -> void:
	if _tick < 0 or p.global_position != _to:
		cut(p)
	_from = _to
	_eye.x = _eye.y
	_pitch.x = _pitch.y
	_roll.x = _roll.y


## After the tick: the new end of the path.
func tick_end(p: Player) -> void:
	_store(p)
	_tick = Engine.get_physics_frames()


## No path: the camera goes straight to where the pawn is now.
func cut(p: Player) -> void:
	_store(p)
	_from = _to
	_eye.x = _eye.y
	_pitch.x = _pitch.y
	_roll.x = _roll.y
	_tick = -1


## Every drawn frame, before anything reads the camera.
func frame(p: Player) -> void:
	if p.camera == null:
		return
	# The counter goes up right after a tick, so one more than ours is "the last tick was ours".
	if _tick < 0 or p.global_position != _to or Engine.get_physics_frames() > _tick + 1:
		cut(p)
	var k := Engine.get_physics_interpolation_fraction()
	var off := _from.lerp(_to, k) - p.global_position
	off.y += lerpf(_eye.x, _eye.y, k) - p.head.position.y
	p.camera.position = p.head.global_basis.inverse() * off
	p.camera.view_pitch = lerp_angle(_pitch.x, _pitch.y, k) # the roll's flip ends at -TAU and restarts at 0
	p.camera.view_roll = lerpf(_roll.x, _roll.y, k)


func _store(p: Player) -> void:
	_to = p.global_position
	_eye.y = p.head.position.y + p._step_view
	_pitch.y = p.camera.move_pitch if p.camera else 0.0
	_roll.y = p.camera.move_roll if p.camera else 0.0
