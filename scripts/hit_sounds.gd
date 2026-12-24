class_name HitSounds
extends RefCounted
## #628: what a confirmed hit sounds like, for the live gun (WeaponFx.play_hit) and the killcam. The
## sounds come from tools/gen_hit_sfx.py; each is a finished mix, so a hit is one voice and a kill two.
## The rules from #207 and #239 hold: a body hit and a headshot are told apart blind, a kill is heavier
## than a hit, and the pitch climbs with the combo (`ladder`) up to its own tick at the top.

## What the shot landed on. Travels with Game.notify_hit.
## PLATE: armour took all of it, or it was a machine (RC-XD, UAV). MELEE: the blow makes its own sound.
enum { BODY, PLATE, MELEE }

const BODY_HITS: Array[AudioStream] = [
	preload("res://assets/sounds/hit_body_0.wav"),
	preload("res://assets/sounds/hit_body_1.wav"),
	preload("res://assets/sounds/hit_body_2.wav"),
	preload("res://assets/sounds/hit_body_3.wav"),
]
const HEAD_HITS: Array[AudioStream] = [
	preload("res://assets/sounds/hit_head_0.wav"),
	preload("res://assets/sounds/hit_head_1.wav"),
]
const PLATE_HITS: Array[AudioStream] = [
	preload("res://assets/sounds/hit_armor_0.wav"),
	preload("res://assets/sounds/hit_armor_1.wav"),
]
const KILL := preload("res://assets/sounds/hit_kill.wav")
const KILL_HEAD := preload("res://assets/sounds/hit_kill_head.wav")
const BUTT_HITS: Array[AudioStream] = [
	preload("res://assets/sounds/melee_hit_0.wav"),
	preload("res://assets/sounds/melee_hit_1.wav"),
]
const BLADE_HITS: Array[AudioStream] = [
	preload("res://assets/sounds/knife_flesh_0.wav"),
	preload("res://assets/sounds/knife_flesh_1.wav"),
]

const HIT_DB := -4.0
const PLATE_DB := -5.0
const MELEE_DB := -13.0 # under the blow itself, only so you hear that it counted
const KILL_DB := -3.0
const UNDER_KILL_DB := -3.0 # the hit steps back for the kill on top of it
const TOP_DB := -15.0
const TOP_PITCH := 1.9
const KILL_PITCH_MAX := 1.12 # a kill that climbs with the combo any further loses its weight


## One hit on `out`, the UI bus. `ladder` is the combo's pitch, `top` true on its last step.
static func play(out: SfxVoices, killed: bool, headshot: bool, kind: int = BODY, ladder: float = 1.0, top: bool = false) -> void:
	if out == null:
		return
	for v in voices(killed, headshot, kind, ladder, top):
		out.voice(pick(v[0], out), v[1], v[2])


## The voices of one hit as [sounds to pick from, db, pitch].
static func voices(killed: bool, headshot: bool, kind: int, ladder: float, top: bool) -> Array:
	var set_: Array[AudioStream] = BODY_HITS
	var db := HIT_DB
	if headshot:
		set_ = HEAD_HITS
	elif kind == PLATE:
		set_ = PLATE_HITS
		db = PLATE_DB
	elif kind == MELEE:
		db = MELEE_DB
	var out := [[set_, db + (UNDER_KILL_DB if killed else 0.0), ladder * randf_range(0.97, 1.03)]]
	if killed:
		out.append([[KILL_HEAD if headshot else KILL], KILL_DB, minf(ladder, KILL_PITCH_MAX)])
	if top:
		out.append([[HEAD_HITS[0]], TOP_DB, TOP_PITCH])
	return out


## One of `sounds`, but never the one that `out` played last from the same list. The top tick borrows a
## headshot sound and does not count, or every headshot up there would be the same one.
static func pick(sounds: Array, out: SfxVoices) -> AudioStream:
	for i in range(out.played.size() - 1, -1, -1):
		if out.played[i][0] in sounds and out.played[i][2] != TOP_PITCH:
			return next_of(sounds, out.played[i][0])
	return next_of(sounds, null)


static func next_of(sounds: Array, last: AudioStream) -> AudioStream:
	var i := sounds.find(last)
	if i < 0 or sounds.size() < 2:
		return sounds[randi() % sounds.size()]
	return sounds[(i + 1 + randi() % (sounds.size() - 1)) % sounds.size()]
