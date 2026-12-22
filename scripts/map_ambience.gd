class_name MapAmbience
extends Node3D
## Map ambiance (#546): a looping 2D bed, fixed 3D point sources and now-and-then one-shots around the
## listener, all on the "Ambience" bus (its own slider, straight to Master, not through the SFX
## compressor). Data from AmbienceDefs. Pure client-side sound: no RNG of the match is used (own
## RandomNumberGenerator), and a dedicated or headless machine never builds one (`wanted`).
## 3D players hear from the current camera, so spectate and the killcam get it too.

const BUS := &"Ambience"
## Last stretch (MatchAudio's looping final cue): the bus goes this much down, over DUCK_TIME seconds.
const DUCK_DB := -5.0
const DUCK_TIME := 1.5
## Menu backdrop: the menu song plays, the ambience is out of the way.
const MENU_DB := -60.0
const ONESHOT_VOICES := 2

var map_id: StringName
var config: Dictionary
var bed: AudioStreamPlayer
var points: Array[AudioStreamPlayer3D] = []
var _point_wait: Array[float] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _voice_i := 0
var _rng := RandomNumberGenerator.new()
var _next_oneshot := -1.0
var _clock := 0.0
var _duck := 0.0
## #547: the reverb of the room the listener is in (null for a map without zones).
var reverb: ReverbZones


## Ambience is for a screen with speakers: never on a dedicated server or a headless run.
static func wanted() -> bool:
	return not Game.is_dedicated and not Game.display_headless()


## Builds the ambience of `map_id` under `map_node` (Main._load_map). Null where it is not wanted.
static func attach(map_node: Node3D, id: StringName) -> MapAmbience:
	if not wanted() or map_node == null:
		return null
	var a := MapAmbience.new()
	a.name = "MapAmbience"
	a.setup(id, seed_for(id))
	map_node.add_child(a)
	return a


## Per match: a replay (Game.rng_seed) hears the same one-shots every time, normal play a new order.
static func seed_for(id: StringName) -> int:
	var salt := Game.rng_seed if Game.rng_seed != 0 else Time.get_ticks_usec()
	return hash([String(id), salt])


## A looping copy of a stream. A WAV has no loop point of its own here (the importer's loop params do
## not survive the import, see Player.looped_wind), so the loop is set in code: forward, whole file.
static func looped(s: AudioStream) -> AudioStream:
	if s is AudioStreamWAV:
		var w := (s as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		# Samples, not bytes: these are imported as QOA, whose data is a fifth of the size. Counting its
		# bytes as samples jumped back to the start at 40% of every loop.
		w.loop_end = roundi(w.get_length() * w.mix_rate)
		return w
	if s is AudioStreamOggVorbis:
		var o := (s as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		o.loop = true
		return o
	return s


## The bus's ducking stage (an Amplify effect, so the slider keeps the bus volume to itself).
static func duck_effect() -> AudioEffectAmplify:
	var idx := AudioServer.get_bus_index(BUS)
	if idx < 0 or AudioServer.get_bus_effect_count(idx) == 0:
		return null
	return AudioServer.get_bus_effect(idx, 0) as AudioEffectAmplify


## `cfg` overrides the map's AmbienceDefs entry (check_ambience feeds its own).
func setup(id: StringName, rng_seed: int, cfg: Dictionary = {}) -> void:
	map_id = id
	config = cfg if not cfg.is_empty() else AmbienceDefs.config(id)
	_rng.seed = rng_seed
	var bed_path := str(config.get("bed", ""))
	if bed_path != "":
		bed = AudioStreamPlayer.new()
		bed.name = "Bed"
		bed.bus = BUS
		bed.stream = looped(load(bed_path))
		bed.volume_db = float(config.get("bed_db", AmbienceDefs.BED_DB))
		add_child(bed)
	for p: Dictionary in config.get("points", []):
		var sp := AudioStreamPlayer3D.new()
		sp.name = str(p.get("name", "Point"))
		sp.bus = BUS
		var every: Vector2 = p.get("every", Vector2.ZERO)
		var stream: AudioStream = load(str(p.sound))
		sp.stream = stream if every != Vector2.ZERO else looped(stream)
		sp.position = p.pos
		sp.volume_db = float(p.get("db", -6.0))
		sp.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		sp.unit_size = float(p.get("unit", 4.0))
		sp.max_distance = float(p.get("max", 40.0))
		sp.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(sp)
		points.append(sp)
		_point_wait.append(_rng.randf_range(every.x, every.y) if every != Vector2.ZERO else -1.0)
	var shots: Dictionary = config.get("oneshots", {})
	if not shots.is_empty():
		for i in ONESHOT_VOICES:
			var v := AudioStreamPlayer3D.new()
			v.name = "OneShot%d" % i
			v.bus = BUS
			v.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
			v.unit_size = float(shots.get("unit", 12.0))
			v.max_distance = 400.0
			v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
			add_child(v)
			_voices.append(v)
		_next_oneshot = _wait(shots.get("every", Vector2(8, 25)))
	var zones: Array = config.get("zones", [])
	if not zones.is_empty():
		reverb = ReverbZones.new()
		reverb.name = "ReverbZones"
		reverb.setup(zones)
		add_child(reverb)


func _ready() -> void:
	if bed:
		bed.play(_rng.randf() * maxf(bed.stream.get_length() - 0.1, 0.0))
	for i in points.size():
		if _point_wait[i] < 0.0:
			points[i].play(_rng.randf() * maxf(points[i].stream.get_length() - 0.1, 0.0))


func _wait(every: Vector2) -> float:
	return _clock + _rng.randf_range(every.x, every.y)


## The next one-shot: which sound, where relative to the listener, and when the one after it comes.
func roll_oneshot() -> Dictionary:
	var shots: Dictionary = config.get("oneshots", {})
	var sounds: Array = shots.get("sounds", [])
	if sounds.is_empty():
		return {}
	var dist: Vector2 = shots.get("dist", Vector2(25, 60))
	var height: Vector2 = shots.get("height", Vector2(2, 15))
	var ang := _rng.randf() * TAU
	var d := _rng.randf_range(dist.x, dist.y)
	return {
		"sound": str(sounds[_rng.randi() % sounds.size()]),
		"offset": Vector3(cos(ang) * d, _rng.randf_range(height.x, height.y), sin(ang) * d),
		"pitch": _rng.randf_range(0.94, 1.06),
		"wait": _rng.randf_range(float(shots.get("every", Vector2(8, 25)).x), float(shots.get("every", Vector2(8, 25)).y)),
	}


## Where the listener is: the camera that renders (player, spectate, killcam), else the map origin.
func _listener() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam else global_position


## The bus level the ambience wants right now: down in the last stretch, out in the menu.
static func target_duck() -> float:
	if Game.menu_match:
		return MENU_DB
	if Game._tension_final and Game._tension != null and Game._tension.playing:
		return DUCK_DB
	return 0.0


func _process(delta: float) -> void:
	_clock += delta
	var target := target_duck()
	var rate := absf(DUCK_DB) / DUCK_TIME
	if target <= MENU_DB or _duck <= MENU_DB:
		_duck = target # in and out of the menu backdrop the music fades; no slow slide from -60
	else:
		_duck = move_toward(_duck, target, rate * delta)
	var amp := duck_effect()
	if amp:
		amp.volume_db = _duck
	if _duck <= MENU_DB:
		return
	for i in points.size():
		if _point_wait[i] >= 0.0 and _clock >= _point_wait[i]:
			points[i].play()
			var every: Vector2 = config.points[i].every
			_point_wait[i] = _wait(every)
	if _next_oneshot >= 0.0 and _clock >= _next_oneshot:
		var r := roll_oneshot()
		if r.is_empty():
			_next_oneshot = -1.0
			return
		var v := _voices[_voice_i % _voices.size()]
		_voice_i += 1
		v.stream = load(r.sound)
		v.volume_db = float(config.oneshots.get("db", -8.0))
		v.pitch_scale = r.pitch
		v.global_position = _listener() + r.offset
		v.play()
		_next_oneshot = _clock + float(r.wait)
