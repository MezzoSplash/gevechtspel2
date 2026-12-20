class_name NearMiss
extends Node3D
## #528 point 6: a bullet that passes close by this machine's own head plays a short whizz, in 3D at the
## point where it went by, so you hear which side you are being shot from. Pure client feedback: it reads
## the tracer path that is drawn anyway and changes nothing about damage, spread or netcode. Not for your
## own shots, not for a shot that hit you (the tracer ends on your body), not on a dedicated server, and at
## most MAX_PER_SEC whizzes a second with MIN_GAP between two, so an LMG burst or a shotgun's pellets do not
## stack. Node /root/Game/NearMiss.

const RADIUS := 1.6 # metres from the head: closer than this counts as a near miss
const PAST := 0.4 # the round has to go on at least this far beyond the head (else it stopped at you)
const BODY_R := 0.7 # a tracer that ends this close to your body hit you, or the wall right by you
const MAX_PER_SEC := 4
const MIN_GAP := 0.12 # seconds between two whizzes
const VOICES := 2
const SOUND_DB := -6.0 # at the head; quieter towards RADIUS
const EDGE_DB := -8.0 # extra drop at RADIUS
const STREAM := preload("res://assets/sounds/whizz.wav")

var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _recent: Array[float] = [] # seconds (game clock) of the whizzes in the last second
var _clock := 0.0
var played := 0 # whizzes played since start, for the checks
var last_point := Vector3.ZERO


func _ready() -> void:
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.stream = STREAM
		v.bus = &"SFX"
		v.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED # level set per pass below; still panned
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(v)
		_voices.append(v)


func _process(delta: float) -> void:
	_clock += delta


## Point on from→to closest to `p`, and how far along (0..1).
static func closest(from: Vector3, to: Vector3, p: Vector3) -> Array:
	var d := to - from
	var len2 := d.length_squared()
	var t := 0.0 if len2 < 0.000001 else clampf((p - from).dot(d) / len2, 0.0, 1.0)
	return [from + d * t, t]


## Whether a round from→to went by `me`'s head without hitting: within RADIUS, on past the head, and
## not ending on the body.
static func is_near_miss(from: Vector3, to: Vector3, me: Player) -> bool:
	var head := me.head_point()
	var c := closest(from, to, head)
	var point: Vector3 = c[0]
	if point.distance_to(head) > RADIUS:
		return false
	if (to - point).length() < PAST:
		return false
	var feet := me.global_position
	var on_body: Vector3 = closest(feet, head, to)[0]
	return to.distance_to(on_body) > BODY_R


## This machine's own living pawn, or null (menu, dedicated server, dead or spectating).
static func local_pawn() -> Player:
	if Game.is_dedicated:
		return null
	var me := Game.player_for_peer(Game.multiplayer.get_unique_id())
	if me == null or me.is_dead or not me.is_local() or not me.is_inside_tree():
		return null
	return me


## A shot as drawn on this machine (own shots skipped by the caller or by `shooter`). Returns whether it
## whizzed. `me` and `now` are for the checks.
func on_shot(from: Vector3, to: Vector3, shooter: Player, me: Player = null, now := -1.0) -> bool:
	if me == null:
		me = local_pawn()
	if me == null or shooter == me or not is_inside_tree():
		return false
	if not is_near_miss(from, to, me):
		return false
	if now < 0.0:
		now = _clock
	while not _recent.is_empty() and now - _recent[0] >= 1.0:
		_recent.pop_front()
	if _recent.size() >= MAX_PER_SEC or (not _recent.is_empty() and now - _recent[-1] < MIN_GAP):
		return false
	_recent.append(now)
	var head := me.head_point()
	var point: Vector3 = closest(from, to, head)[0]
	var v := _voices[_next]
	_next = (_next + 1) % VOICES
	v.global_position = point
	v.volume_db = SOUND_DB + EDGE_DB * clampf(point.distance_to(head) / RADIUS, 0.0, 1.0)
	v.pitch_scale = randf_range(0.92, 1.1)
	v.play()
	played += 1
	last_point = point
	return true
