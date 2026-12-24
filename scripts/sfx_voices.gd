class_name SfxVoices
extends AudioStreamPlayer
## #628: one player for many short sounds at once. Every voice has its own sound, volume and pitch, so
## the next hit never cuts off or re-pitches the one that is still ringing (a plain AudioStreamPlayer
## does both when its stream or pitch changes).

const VOICES := 24
const LOG_MAX := 64

## The last voices as [stream, db, pitch], oldest first. For the checks.
var played: Array = []
## Times a voice found no room. For the checks.
var dropped := 0


func _init() -> void:
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = VOICES
	stream = poly


func voice(sound: AudioStream, db: float = 0.0, pitch: float = 1.0) -> void:
	if sound == null or not is_inside_tree():
		return
	if not playing:
		play()
	var pb := get_stream_playback() as AudioStreamPlaybackPolyphonic
	if pb == null or pb.play_stream(sound, 0.0, db, pitch) == AudioStreamPlaybackPolyphonic.INVALID_ID:
		dropped += 1
	played.append([sound, db, pitch])
	if played.size() > LOG_MAX:
		played.pop_front()
