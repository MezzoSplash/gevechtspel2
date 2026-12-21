extends Node3D
## Snelheid zichtbaar op andere spelers (#326): een gloed op de naden en een korte trail.
##
## Alles wordt lokaal getekend uit wat er al is: de positie van de pawn en de snelheid die de
## client zelf uit positiedelta's haalt (`Player._obs_speed`). Er gaat dus niets nieuws over de lijn
## en NET_VERSION blijft staan. De gloed en de trail gebruiken gewone, diepte-geteste materialen,
## dus je ziet ze niet door muren heen en de kijker krijgt er geen voordeel van.
##
## De gloed gaat naar de eigen naden van het kristallen lichaam (CrystalBody.set_speed_glow), dus
## daar komt geen mesh bij. Wat hier overblijft is de trail: één draw call per pawn.
# Only faster than a plain sprint (Player.SPRINT_SPEED 11.4) shows anything: a running player is
# not a fast player (playtest). Same line as the carry threshold.
const START_SPEED := 12.5 # m/s: under this, no glow and no trail at all
const FULL_SPEED := 20.0
const MAX_ALPHA := 0.22
const SEGMENTS := 10
const SEG_LIFE := 0.22 # s
const SEG_SIZE := Vector3(0.1, 0.1, 0.7)

var _trail: MultiMeshInstance3D = null
var _segs: Array[Dictionary] = [] # {pos, age}
var _level := 0.0


func _ready() -> void:
	var quad := BoxMesh.new()
	quad.size = SEG_SIZE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = 0
	_trail = MultiMeshInstance3D.new()
	_trail.name = "SpeedTrail"
	_trail.multimesh = mm
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.vertex_color_use_as_albedo = true
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.material_override = tm
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The segments are stored in world space, so the trail must not move with the pawn: as a child it
	# added the pawn's transform a second time and the trail drew far outside the map (playtest).
	_trail.top_level = true
	add_child(_trail)
	_trail.global_transform = Transform3D.IDENTITY
	_trail.visible = false


## Per frame vanaf de pawn: `speed` is de snelheid die de client al kent, `at` de pawn-positie.
func tick(speed: float, at: Vector3, delta: float, body: CrystalBody = null) -> void:
	var target := clampf((speed - START_SPEED) / maxf(FULL_SPEED - START_SPEED, 0.001), 0.0, 1.0)
	_level = lerpf(_level, target, 1.0 - exp(-8.0 * delta))
	var on := _level > 0.02
	_trail.visible = on
	if body != null:
		body.set_speed_glow(_level)
	if not on:
		_segs.clear()
		return
	# Trail: één segment per frame, met de richting van de beweging.
	if _segs.is_empty() or _segs[-1]["pos"].distance_to(at) > 0.35:
		_segs.append({"pos": at + Vector3(0, 1.0, 0), "age": 0.0})
	for s in _segs:
		s["age"] = float(s["age"]) + delta
	while _segs.size() > 0 and float(_segs[0]["age"]) > SEG_LIFE:
		_segs.pop_front()
	while _segs.size() > SEGMENTS:
		_segs.pop_front()
	var mm := _trail.multimesh
	mm.instance_count = _segs.size()
	for i in _segs.size():
		var s: Dictionary = _segs[i]
		var fade: float = 1.0 - float(s["age"]) / SEG_LIFE
		var prev: Vector3 = (_segs[i - 1]["pos"] as Vector3) if i > 0 else (s["pos"] as Vector3)
		var dir: Vector3 = (s["pos"] as Vector3) - prev
		var basis := Basis()
		if dir.length() > 0.01:
			# #554: straight up or down (a drop, a dive) is colinear with UP; looking_at then warns every frame.
			var n := dir.normalized()
			basis = Basis.looking_at(n, Vector3.BACK if absf(n.y) > 0.99 else Vector3.UP)
		mm.set_instance_transform(i, Transform3D(basis, s["pos"]))
		mm.set_instance_color(i, Color(0.45, 0.8, 1.0, fade * _level * 0.3))
