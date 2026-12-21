extends Node
## #546: records what a map sounds like from a player's spot, for listening before a merge.
##   xvfb-run -a godot --path . --resolution 64x36 --write-movie /tmp/amb.avi --fixed-fps 30 \
##       res://tools/clip_ambience.tscn -- --map townhouses --pos -27,2,-28 --look -33,2,4 --secs 20
## Movie Maker writes the picture and the mixed audio; the ambience is the only thing that plays. The map
## itself is only loaded with `--picture 1`: sound needs no geometry, and software rendering of a whole map
## made a 20 s clip take longer than five minutes.
## #547: `--route x,y,z;x,y,z;...` (feet positions) walks the camera at eye height along those points at
## walking pace and plays the local player's own footsteps under it on the SFX bus, so a clip also hears how
## steps sit in the mix and which room's reverb they get. `--look` is ignored then: the camera faces where
## it walks.

const EYE := 1.6
const STEP_INTERVAL := 0.40 # PawnFeel: walking
const STEP_DB := -16.0 # PawnFeel: the local player's own steps

var _t := 0.0
var _secs := 20.0
var _cam: Camera3D
var _route: Array[Vector3] = []
var _leg := 0
var _speed := Player.WALK_SPEED
var _step: AudioStreamPlayer3D
var _step_t := 0.0
var _step_last := 0


func _ready() -> void:
	var args := {"map": "townhouses", "pos": "0,2,0", "look": "0,2,-10", "secs": "20", "picture": "0",
		"route": "", "speed": str(Player.WALK_SPEED)}
	var a := OS.get_cmdline_user_args()
	for i in a.size() - 1:
		if a[i].begins_with("--"):
			args[a[i].substr(2)] = a[i + 1]
	_secs = float(args.secs)
	_speed = float(args.speed)
	var id := StringName(args.map)
	var map := Node3D.new()
	if args.picture == "1":
		map = (load(str(Maps.info(id).scene)) as PackedScene).instantiate() as Node3D
	add_child(map)
	Game.menu_match = false
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.current = true
	if args.route != "":
		for p in String(args.route).split(";"):
			_route.append(_vec(p) + Vector3.UP * EYE)
		_cam.global_position = _route[0]
		_face(_route[mini(1, _route.size() - 1)])
		_step = AudioStreamPlayer3D.new()
		_step.bus = &"SFX"
		_step.unit_size = 7.0
		_step.max_distance = 24.0
		_step.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		_step.max_polyphony = 3
		_step.volume_db = STEP_DB
		_cam.add_child(_step)
		_step.position = Vector3.DOWN * EYE
	else:
		_cam.global_position = _vec(args.pos)
		_cam.look_at(_vec(args.look))
	var amb := MapAmbience.new()
	amb.name = "MapAmbience"
	amb.setup(id, hash([String(id), 1]))
	map.add_child(amb)
	print("CLIP: %s from %s for %.0f s" % [id, args.route if args.route != "" else args.pos, _secs])


func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _face(target: Vector3) -> void:
	var flat := Vector3(target.x, _cam.global_position.y, target.z)
	if flat.distance_to(_cam.global_position) > 0.01:
		_cam.look_at(flat)


## Walks the route; a step every STEP_INTERVAL while moving, never the same sound twice in a row.
func _walk(delta: float) -> void:
	if _leg >= _route.size() - 1:
		return
	var to := _route[_leg + 1]
	var pos := _cam.global_position
	var left := pos.distance_to(to)
	var go := _speed * delta
	if go >= left:
		_cam.global_position = to
		_leg += 1
		if _leg < _route.size() - 1:
			_face(_route[_leg + 1])
	else:
		_cam.global_position = pos + (to - pos) / left * go
	_step_t -= delta
	if _step_t > 0.0:
		return
	_step_t = STEP_INTERVAL
	var pick := randi() % (Player.STEP_SOUNDS.size() - 1)
	if pick >= _step_last:
		pick += 1
	_step_last = pick
	_step.stream = Player.STEP_SOUNDS[pick]
	_step.pitch_scale = randf_range(0.92, 1.08)
	_step.play()


func _process(delta: float) -> void:
	_t += delta
	if not _route.is_empty():
		_walk(delta)
	if _t >= _secs:
		get_tree().quit()
