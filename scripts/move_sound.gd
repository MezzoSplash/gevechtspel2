class_name MoveSound
extends Node3D
## #594: what a body sounds like while it moves: the jump, the wall jump, the dive, and two loops that
## last as long as the move does (wallrun, slide) with volume and pitch from the speed. Reads only what
## the pawn already shows, so it works the same for you, a bot and another player: nothing goes over the
## network. A child of every pawn, except on a dedicated server; it ticks after the pawn.
## The start burst of a slide, the steps and the landing are still the pawn's own (SlideSfx, PawnFeel).

const JUMP := preload("res://assets/sounds/move_jump.wav")
const WALLJUMP := preload("res://assets/sounds/move_walljump.wav")
const DIVE := preload("res://assets/sounds/move_dive.wav")
const WALLRUN := preload("res://assets/sounds/wallrun_loop.wav")
const SLIDE := preload("res://assets/sounds/slide_loop.wav")

## dB per sound: [another body, yourself]. Another body is set against its own step (PawnFeel, -9 dB with
## the same falloff). Yourself plays without falloff, so the number is the level: a 3D sound at your own
## feet would be pushed up to max_db whatever its volume. The loops stay under an enemy step at 6 m
## (check_move_feel).
const JUMP_DB := [-13.0, -6.0]
const WALLJUMP_DB := [-9.0, 0.0]
const DIVE_DB := [-9.0, 0.0]
const WALLRUN_DB := [-4.0, -5.0] # at full speed
const SLIDE_DB := [-7.0, -8.0] # at full speed
const SLOW_DB := -6.0 # how much quieter a loop is at SLOW than at FAST
const SLOW := 4.0 # m/s
const FAST := 17.0
const PITCH_SLOW := 0.82
const PITCH_FAST := 1.22
const FADE := 0.06 # s a loop takes to come in or go

var p: Player
var shot: AudioStreamPlayer3D
var wallrun: AudioStreamPlayer3D
var slide: AudioStreamPlayer3D
var _gain := {} # loop -> 0..1, the fade
var _rng := RandomNumberGenerator.new() # its own: the replay counts on the global one
var _jumps := 0
var _walljumps := 0
var _fx := 0
var _floor_y := 0.0 # another player only: the height it last stood at
var _last_y := 0.0


func _init(pawn: Player = null) -> void:
	p = pawn
	name = "MoveSound"


func _ready() -> void:
	shot = _player("Shot", null, 7.0, 24.0)
	wallrun = _player("Wallrun", MapAmbience.looped(WALLRUN), 7.0, 24.0)
	slide = _player("Slide", MapAmbience.looped(SLIDE), 7.0, 22.0)
	_see()


func _player(node_name: String, stream: AudioStream, unit: float, reach: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.name = node_name
	a.stream = stream
	a.bus = "SFX"
	a.unit_size = unit
	a.max_distance = reach
	a.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED if p.is_local() \
			else AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	add_child(a)
	_gain[a] = 0.0
	return a


## Dead, frozen between rounds, or you in the pause menu: no new sounds, and the loops go.
func silent() -> bool:
	return p.is_dead or Game.play_locked() or (p.is_local() and Game.pause_open)


func _physics_process(delta: float) -> void:
	var speed := _speed()
	var quiet := silent()
	if not quiet:
		_shots()
	_see()
	_loop(wallrun, not quiet and p.move_fx == Player.MOVE_WALLRUN, WALLRUN_DB, speed, delta)
	_loop(slide, not quiet and is_sliding(), SLIDE_DB, speed, delta)


func _see() -> void:
	_jumps = p.jumps
	_walljumps = p.walljumps
	_fx = p.move_fx
	_last_y = p.global_position.y
	if not p._was_air:
		_floor_y = _last_y


func _shots() -> void:
	if p.walljumps != _walljumps or _left_wall_up():
		_play(WALLJUMP, WALLJUMP_DB)
	elif p.move_fx == Player.MOVE_DIVE and _fx != Player.MOVE_DIVE:
		_play(DIVE, DIVE_DB)
	elif p.jumps != _jumps or _seen_jump():
		_play(JUMP, JUMP_DB)


## A bot on another screen: its wall jumps are not counted over the network, its wallrun is.
func _left_wall_up() -> bool:
	return p.is_bot and not simulated() and _fx == Player.MOVE_WALLRUN and p.move_fx == Player.MOVE_NONE \
			and p.global_position.y - _last_y > 0.04


## Someone else's jump has no signal: it is a body that went up past `rise` with no floor close under it.
## Stairs and ramps have that floor, a wallrun and a dive have their own sound.
func _seen_jump() -> bool:
	const RISE := 0.45
	if simulated() or p.move_fx != Player.MOVE_NONE:
		return false
	var y := p.global_position.y
	if not (_last_y <= _floor_y + RISE and y > _floor_y + RISE and y - _last_y < 0.5):
		return false
	var feet := p.global_position + Vector3.UP * 0.1
	var q := PhysicsRayQueryParameters3D.create(feet, feet + Vector3.DOWN * 0.4, 1, [p.get_rid()])
	return p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Whether this machine moves the body itself (you, or a bot in your own game).
func simulated() -> bool:
	return p.is_local() or (p.is_bot and p._bot_brain != null)


## Another player's slide is not on the network, but a low body on the floor at this speed is one. It has to
## be clearly over a walk to start, or crouching while walking would sound for a moment.
func is_sliding() -> bool:
	if p._sliding or simulated() or p.is_bot:
		return p._sliding
	var least := Player.WALK_SPEED * (0.95 if slide.playing else 1.1)
	return p.crouch > 0.7 and not p._was_air and p.move_fx == Player.MOVE_NONE and p._obs_speed > least


func _speed() -> float:
	return p._hspeed() if simulated() else p._obs_speed


func _play(stream: AudioStream, db: Array) -> void:
	shot.stream = stream
	shot.volume_db = float(db[int(p.is_local())])
	shot.pitch_scale = _rng.randf_range(0.94, 1.06)
	shot.play()


func _loop(a: AudioStreamPlayer3D, on: bool, db: Array, speed: float, delta: float) -> void:
	var g := move_toward(float(_gain[a]), 1.0 if on else 0.0, delta / FADE)
	_gain[a] = g
	if g <= 0.0:
		if a.playing:
			a.stop()
		return
	if not a.playing:
		a.play(_rng.randf() * a.stream.get_length())
	var level := clampf((speed - SLOW) / (FAST - SLOW), 0.0, 1.0)
	a.volume_db = float(db[int(p.is_local())]) + lerpf(SLOW_DB, 0.0, level) + linear_to_db(g)
	a.pitch_scale = lerpf(PITCH_SLOW, PITCH_FAST, level)
