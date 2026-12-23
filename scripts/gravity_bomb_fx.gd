class_name GravityBombFx
extends Node3D
## What you see and hear of a Gravity Bomb (#620): a cut crystal that spins in the air; on the floor it
## hangs over its spot while rings and splinters run in from the edge of the pull. The colour goes from
## ice to hot as the blast comes closer. A child of the bomb, gone with it.

const HOT := Color(1.0, 0.42, 0.12)
const RINGS := 3
const RING_S := 0.7 # s a ring takes from the edge to the middle
const SHARDS := 8
const HOVER := 0.75 # m
const SFX_THROW := preload("res://assets/sounds/knife_throw.wav")
const SFX_PULL := preload("res://assets/sounds/gravity_pull.wav")

var _core: MeshInstance3D
var _skin: StandardMaterial3D
var _glow: StandardMaterial3D # rings, splinters and the edge share it, so they change colour together
var _edge: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _shards: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _total := 0.0
var _t := 0.0


func _ready() -> void:
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_skin = StandardMaterial3D.new() # lit, so the cut faces show, with a glow of its own
	_skin.roughness = 0.3
	_skin.emission_enabled = true
	_skin.emission_energy_multiplier = 0.55
	_tint(CrystalStyle.ICE)
	_core = _add(CrystalMesh.part(&"grenade"), _skin)
	_core.scale = Vector3.ONE * 1.8
	_say(SFX_THROW, 8.0)


func pull(seconds: float) -> void:
	_total = maxf(seconds, 0.01)
	_t = 0.0
	_core.position.y = HOVER
	_core.scale = Vector3.ONE * 2.6
	_edge = _add(CrystalMesh.ring_mesh(0.985, 1.0, 64), _glow)
	_edge.scale = Vector3.ONE * GravityBomb.PULL_R
	_edge.position.y = 0.06
	for i in RINGS:
		_rings.append(_add(CrystalMesh.ring_mesh(0.95, 1.0, 48), _glow))
	for i in SHARDS:
		_shards.append(_add(CrystalMesh.part(&"grenade_frag"), _glow))
	_light = OmniLight3D.new()
	_light.omni_range = GravityBomb.PULL_R
	_light.light_energy = 2.0
	_light.position.y = HOVER
	add_child(_light)
	_say(SFX_PULL, 18.0)


func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	_t += delta
	_core.rotation.y += (7.0 if _total == 0.0 else 4.0 + 14.0 * _t / _total) * delta
	if _total == 0.0:
		_core.rotation.x += 5.0 * delta
		return
	var x := clampf(_t / _total, 0.0, 1.0)
	var c := CrystalStyle.ICE.lerp(HOT, smoothstep(0.35, 0.95, x))
	_tint(c)
	_light.light_color = c
	_light.light_energy = 2.0 + 5.0 * x
	_core.rotation.x = 0.0
	_core.position.y = HOVER + 0.06 * sin(_t * 9.0)
	for i in _rings.size():
		var u := fposmod(_t / RING_S + float(i) / RINGS, 1.0)
		_rings[i].scale = Vector3.ONE * lerpf(GravityBomb.PULL_R, 0.4, u * u)
		_rings[i].position.y = 0.05 + 0.25 * u
	for i in _shards.size():
		var u := fposmod(_t / 0.9 + float(i * 3 % SHARDS) / SHARDS, 1.0)
		var a := TAU * i / SHARDS + 2.4 * u # they spiral in
		var out := Vector3(cos(a), 0.0, sin(a))
		_shards[i].position = out * lerpf(GravityBomb.PULL_R * 0.9, 0.3, u * u) + Vector3.UP * lerpf(0.3, HOVER, u)
		_shards[i].basis = Basis(Vector3.UP.cross(-out).normalized(), -out, Vector3.UP).scaled(Vector3.ONE * lerpf(1.6, 0.7, u))


func _tint(c: Color) -> void:
	_skin.albedo_color = c
	_skin.emission = c
	_glow.albedo_color = Color(c, 0.75)


func _add(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m


func _say(stream: AudioStream, size: float) -> void:
	var sfx := AudioStreamPlayer3D.new()
	sfx.stream = stream
	sfx.bus = "SFX"
	sfx.unit_size = size
	sfx.max_distance = 80.0
	add_child(sfx)
	sfx.play()
