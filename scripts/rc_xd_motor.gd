class_name RcXdMotor
extends RefCounted
## #317: the RC-XD's engine whine — one looping gear sound per car, pitch and volume following speed
## and throttle. Split out of `scripts/rc_xd.gd` as a pure move: the bodies are the old RcXd methods
## with the car passed in, and the state (the player and its smoothed pitch/volume) lives here.
## Silent on the dedicated server, where there is no listener.

const IDLE_PITCH := 0.74
const FULL_PITCH := 1.58
const IDLE_DB := -18.0
const FULL_DB := -5.0
const DRIVER_DB := 2.5 # the camera sits inside unit_size, so the driver needs a little extra

var player: AudioStreamPlayer3D
var pitch := IDLE_PITCH
var db := IDLE_DB


## Gear whine on every machine except the dedicated server. One car per player, so one loop.
func start(car: RcXd) -> void:
	if Game.is_dedicated:
		return
	player = make()
	car.add_child(player)
	player.play()


## The loop itself, also for the killcam's car (#624).
static func make() -> AudioStreamPlayer3D:
	var stream := RcXd.DRIVE_SFX.duplicate() as AudioStreamWAV
	# Imported with looping off, so loop_end stays 0. Enabling the mode alone wraps at
	# sample 0 and the player stays silent. The end has to be the whole clip.
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.mix_rate * stream.get_length())
	var p := AudioStreamPlayer3D.new()
	p.name = "Motor"
	p.stream = stream
	p.bus = "SFX"
	p.unit_size = 5.0
	p.max_distance = 32.0
	p.attenuation_filter_cutoff_hz = 3500.0
	p.volume_db = IDLE_DB
	p.pitch_scale = IDLE_PITCH
	return p


func stop() -> void:
	if player == null:
		return
	player.stop()
	player = null


## Speed spins the gears. Throttle revs them before the car actually moves (follow copies have none).
func tick(car: RcXd, delta: float) -> void:
	if player == null:
		return
	var horiz := Vector2(car.velocity.x, car.velocity.z).length()
	var drive := clampf(maxf(horiz / RcXd.SPEED, absf(car._throttle) * 0.55), 0.0, 1.15)
	var blend := clampf(drive, 0.0, 1.0)
	var want_pitch := lerpf(IDLE_PITCH, FULL_PITCH, blend)
	if drive > 1.0:
		want_pitch += (drive - 1.0) * 0.18
	var want_db := lerpf(IDLE_DB, FULL_DB, blend)
	if car._local_driver():
		want_db += DRIVER_DB
	var k := 1.0 - exp(-9.0 * delta)
	pitch = lerpf(pitch, want_pitch, k)
	db = lerpf(db, want_db, k)
	player.pitch_scale = pitch
	player.volume_db = db
