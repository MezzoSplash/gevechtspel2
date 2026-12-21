extends Node
## #546: records what a map sounds like from a player's spot, for listening before a merge.
##   xvfb-run -a godot --path . --resolution 64x36 --write-movie /tmp/amb.avi --fixed-fps 30 \
##       res://tools/clip_ambience.tscn -- --map townhouses --pos -27,2,-28 --look -33,2,4 --secs 20
## Movie Maker writes the picture and the mixed audio; the ambience is the only thing that plays. The map
## itself is only loaded with `--picture 1`: sound needs no geometry, and software rendering of a whole map
## made a 20 s clip take longer than five minutes.

var _t := 0.0
var _secs := 20.0


func _ready() -> void:
	var args := {"map": "townhouses", "pos": "0,2,0", "look": "0,2,-10", "secs": "20", "picture": "0"}
	var a := OS.get_cmdline_user_args()
	for i in a.size() - 1:
		if a[i].begins_with("--"):
			args[a[i].substr(2)] = a[i + 1]
	_secs = float(args.secs)
	var id := StringName(args.map)
	var map := Node3D.new()
	if args.picture == "1":
		map = (load(str(Maps.info(id).scene)) as PackedScene).instantiate() as Node3D
	add_child(map)
	Game.menu_match = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = _vec(args.pos)
	cam.look_at(_vec(args.look))
	cam.current = true
	var amb := MapAmbience.new()
	amb.name = "MapAmbience"
	amb.setup(id, hash([String(id), 1]))
	map.add_child(amb)
	print("CLIP: %s from %s for %.0f s" % [id, args.pos, _secs])


func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _process(delta: float) -> void:
	_t += delta
	if _t >= _secs:
		get_tree().quit()
