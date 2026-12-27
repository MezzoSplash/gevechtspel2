class_name MapAir
extends Node3D
## Movement in the air (#632): smoke from chimneys, sparks at Foundry's hot metal, dust in the sunlight.
## Looks only: no collision, no match RNG, and a dedicated or headless machine never builds it (`attach`).
##
## Smoke must not hide a player. So a source is either outside the arena walls, or it starts well above
## the roof and is `thin`. The maps are a half-turn mirror, so a source inside has its twin at (-x, y, -z).
## `check_map_air` holds both. Low keeps half of the smoke and drops the sparks and the dust.

const WIND := Vector3(0.55, 0.0, 0.3) # m/s, the same on every map
const DUST_SHADER := "res://shaders/air_dust.gdshader"
const SMOKE_COLOR := Color(0.62, 0.56, 0.53)
const SPARK_COLOR := Color(2.4, 0.75, 0.12) # over 1: glows on Medium and up

## Per map: smoke [{at, size (m, a puff at the top), thin}], sparks [{at, box, amount}], dust (motes).
const MAPS := {
	&"foundry": {
		"smoke": [
			{"at": Vector3(38.0, 30.0, 30.0), "size": 7.0},
			{"at": Vector3(-38.0, 30.0, -30.0), "size": 7.0},
			{"at": Vector3(0.0, 18.0, 0.0), "size": 4.5},
		],
		"sparks": [
			{"at": Vector3(0.0, 1.36, 3.4), "box": Vector3(0.35, 0.02, 0.3), "amount": 26},
			{"at": Vector3(6.5, 3.05, 19.6), "box": Vector3(0.9, 0.02, 0.9), "amount": 12},
			{"at": Vector3(-6.5, 3.05, -19.6), "box": Vector3(0.9, 0.02, 0.9), "amount": 12},
		],
		"dust": 220,
	},
	&"townhouses": {
		"smoke": [
			{"at": Vector3(-34.0, 23.5, 4.0), "size": 4.5},
			{"at": Vector3(33.8, 27.4, -4.2), "size": 3.8},
		],
		"dust": 140,
	},
	&"rooftops": {
		"smoke": [
			{"at": Vector3(-10.94, 8.7, 27.0), "size": 1.8, "thin": true},
			{"at": Vector3(10.94, 8.7, -27.0), "size": 1.8, "thin": true},
		],
		"dust": 140,
	},
	&"quay": {
		# A ship on the other side of the harbour wall.
		"smoke": [
			{"at": Vector3(53.0, 10.0, -14.0), "size": 5.5},
			{"at": Vector3(-53.0, 10.0, 14.0), "size": 5.5},
		],
		"dust": 110,
	},
	&"skyline": {
		# Steam on roofs of the city around the arena (Backdrop: Tower01, 12, 23 and 35).
		"smoke": [
			{"at": Vector3(14.9, 19.3, 107.1), "size": 8.0},
			{"at": Vector3(72.7, 22.6, -7.9), "size": 7.0},
			{"at": Vector3(-5.1, 27.5, -137.0), "size": 9.0},
			{"at": Vector3(-78.9, 19.3, 3.3), "size": 7.0},
		],
		"dust": 80,
	},
}

const SMOKE_AMOUNT := 32
const SMOKE_LIFE := 11.0
const SMOKE_RISE := Vector2(1.5, 2.1) # m/s
const ALPHA := 0.36
const ALPHA_THIN := 0.16

var smoke: Array[GPUParticles3D] = []
var sparks: Array[GPUParticles3D] = []
var dust: MultiMeshInstance3D
var _dust_full := 0
var _level := -1


## Builds the air of `map_id` under `map_node` (Main._load_map). Null where nobody looks at it.
static func attach(map_node: Node3D, map_id: StringName) -> MapAir:
	if map_node == null or Game.is_dedicated or Game.display_headless():
		return null
	var a := MapAir.new()
	a.name = "MapAir"
	a.setup(map_id)
	map_node.add_child(a)
	return a


func setup(map_id: StringName) -> void:
	var cfg: Dictionary = MAPS.get(map_id, {})
	var puff := _puff_mesh()
	for s: Dictionary in cfg.get("smoke", []):
		smoke.append(_smoke(s, puff))
	for s: Dictionary in cfg.get("sparks", []):
		sparks.append(_sparks(s))
	_dust_full = int(cfg.get("dust", 0))
	if _dust_full > 0:
		_dust()
	apply(Game.gfx_quality)


## Follows the Graphics setting, also when it changes in the middle of a match.
func _process(_delta: float) -> void:
	if _level != Game.gfx_quality:
		apply(Game.gfx_quality)


func apply(level: int) -> void:
	_level = level
	for p in smoke:
		p.amount_ratio = 0.5 if level == Gfx.LOW else 1.0
	for p in sparks:
		p.visible = level > Gfx.LOW
		p.emitting = p.visible
	if dust:
		dust.visible = level > Gfx.LOW
		dust.multimesh.visible_instance_count = _dust_full if level >= Gfx.HIGH else _dust_full / 2


func _smoke(s: Dictionary, puff: Mesh) -> GPUParticles3D:
	var top := float(s.size)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = top * 0.06
	m.direction = Vector3.UP
	m.spread = 6.0
	m.initial_velocity_min = SMOKE_RISE.x
	m.initial_velocity_max = SMOKE_RISE.y
	m.gravity = WIND * 0.22 # the wind takes it along, more the higher it gets
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.angular_velocity_min = -9.0
	m.angular_velocity_max = 9.0
	m.scale_min = top * 0.75
	m.scale_max = top
	m.scale_curve = _curve([Vector2(0.0, 0.25), Vector2(0.35, 0.55), Vector2(1.0, 1.0)])
	var a := ALPHA_THIN if s.get("thin", false) else ALPHA
	m.color_ramp = _ramp([0.0, 0.06, 0.4, 1.0], [
		Color(SMOKE_COLOR, 0.0), Color(SMOKE_COLOR.darkened(0.25), a), Color(SMOKE_COLOR, a * 0.6), Color(SMOKE_COLOR.lightened(0.15), 0.0)])
	var p := _particles(m, puff, SMOKE_AMOUNT, SMOKE_LIFE)
	p.position = s.at
	p.preprocess = SMOKE_LIFE # already there when the map appears
	var h := SMOKE_RISE.y * SMOKE_LIFE
	p.visibility_aabb = AABB(Vector3(-top, -1.0, -top), Vector3(top * 2.0 + 9.0, h + top, top * 2.0 + 6.0))
	return p


func _sparks(s: Dictionary) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = s.box
	m.direction = Vector3.UP
	m.spread = 38.0
	m.initial_velocity_min = 1.2
	m.initial_velocity_max = 3.4
	m.gravity = Vector3(0.0, -7.0, 0.0)
	m.particle_flag_align_y = true
	m.scale_min = 0.6
	m.scale_max = 1.2
	m.scale_curve = _curve([Vector2(0.0, 1.0), Vector2(1.0, 0.2)])
	var streak := BoxMesh.new()
	streak.size = Vector3(0.014, 0.08, 0.014)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = SPARK_COLOR
	streak.material = mat
	var p := _particles(m, streak, int(s.amount), 0.85)
	p.position = s.at
	p.randomness = 1.0
	p.preprocess = 0.85
	p.fixed_fps = 60
	p.visibility_aabb = AABB(Vector3(-3.0, -3.0, -3.0), Vector3(6.0, 6.0, 6.0))
	return p


func _particles(m: ParticleProcessMaterial, mesh: Mesh, amount: int, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.process_material = m
	p.draw_pass_1 = mesh
	p.amount = amount
	p.lifetime = life
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _dust() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mat := ShaderMaterial.new()
	mat.shader = load(DUST_SHADER)
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = _dust_full
	for i in _dust_full:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	dust = MultiMeshInstance3D.new()
	dust.name = "Dust"
	dust.multimesh = mm
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0) # the shader puts it at the camera
	add_child(dust)


static func _puff_mesh() -> QuadMesh:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true # else every puff is one metre
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	var q := QuadMesh.new()
	q.material = mat
	return q


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t


static func _ramp(offsets: Array, colors: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t
