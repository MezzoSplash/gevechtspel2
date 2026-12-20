class_name HitChips
extends Node3D
## #528 point 2: a bullet that lands on a pawn reads as a hit on crystal, not as the orange wall spark.
## A burst of small crystal chips in the pawn's colour with an ice glow, thrown back along the
## surface normal, plus a short ice flash on the spot (bigger and gold on the head). Pure visuals, only
## for this machine's own rays, never on a dedicated server. Pooled like ImpactMarks: heavy fire reuses
## the oldest burst instead of adding nodes. Node /root/Game/HitChips.

const BURSTS := 16
const CHIPS := 7
const CHIP_LIFE := 0.32
const CHIP_SCALE := 0.18 # of CrystalMesh grenade_frag (a long thin shard)
const FLASH_LIFE := 0.07
const FLASH_SIZE := 0.24 # metres across: a brief star, not a ball over the pawn
const HEAD_FLASH_SIZE := 0.36
const HEAD_FLASH := Color(1.0, 0.86, 0.42) # warm gold, the headshot tick's colour family
const LIFT := 0.05 # off the body, so the flash is not inside the capsule

var _chips: Array[CPUParticles3D] = []
var _flashes: Array[MeshInstance3D] = []
var _flash_mats: Array[StandardMaterial3D] = []
var _flash_age := PackedFloat32Array()
var _next := 0


func _ready() -> void:
	set_process(false)


## A local ray hit `p` at `pos` with surface normal `normal`.
func add(pos: Vector3, normal: Vector3, p: Player) -> void:
	if Game.is_dedicated or not is_inside_tree() or p == null:
		return
	if _chips.is_empty():
		_build()
	var n := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var head := PawnVitals.point_hits_head(p, pos)
	var i := _next
	_next = (_next + 1) % BURSTS
	var c := _chips[i]
	c.global_transform = Transform3D(Basis.IDENTITY, pos + n * 0.02)
	c.direction = n
	c.color = Player.team_color(p.team_id).lerp(CrystalStyle.ICE, 0.35)
	c.restart()
	var f := _flashes[i]
	f.global_position = pos + n * LIFT
	var size := HEAD_FLASH_SIZE if head else FLASH_SIZE
	f.scale = Vector3.ONE * size
	_flash_mats[i].albedo_color = HEAD_FLASH if head else CrystalStyle.ICE
	_flash_age[i] = 0.0
	f.visible = true
	set_process(true)


func clear() -> void:
	for i in _flashes.size():
		_flash_age[i] = -1.0
		_flashes[i].visible = false
		_chips[i].emitting = false
	set_process(false)


func _process(delta: float) -> void:
	var live := false
	for i in _flashes.size():
		if _flash_age[i] < 0.0:
			continue
		_flash_age[i] += delta
		if _flash_age[i] >= FLASH_LIFE:
			_flash_age[i] = -1.0
			_flashes[i].visible = false
			continue
		live = true
		var k := 1.0 - _flash_age[i] / FLASH_LIFE
		_flash_mats[i].albedo_color.a = k
	if not live:
		set_process(false)


## Burst i is live: its flash is still showing (for checks).
func flash_visible(i: int) -> bool:
	return i < _flashes.size() and _flashes[i].visible


func _build() -> void:
	var chip_mat := StandardMaterial3D.new()
	chip_mat.vertex_color_use_as_albedo = true
	chip_mat.emission_enabled = true
	chip_mat.emission = CrystalStyle.ICE
	chip_mat.emission_energy_multiplier = 0.3
	chip_mat.roughness = 0.3
	var chip_mesh := CrystalMesh.part(&"grenade_frag").duplicate() as ArrayMesh
	chip_mesh.surface_set_material(0, chip_mat)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 1.0))
	scale_curve.add_point(Vector2(1.0, 0.25))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var tex := _flash_texture()
	_flash_age.resize(BURSTS)
	for i in BURSTS:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.amount = CHIPS
		p.lifetime = CHIP_LIFE
		p.explosiveness = 1.0
		p.local_coords = false
		p.mesh = chip_mesh
		p.spread = 55.0
		p.initial_velocity_min = 2.5
		p.initial_velocity_max = 5.0
		p.gravity = Vector3(0, -14, 0)
		p.angular_velocity_min = -720.0
		p.angular_velocity_max = 720.0
		p.particle_flag_rotate_y = true
		p.scale_amount_min = CHIP_SCALE * 0.7
		p.scale_amount_max = CHIP_SCALE * 1.2
		p.scale_amount_curve = scale_curve
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_chips.append(p)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true # the node scale is the flash size
		mat.albedo_texture = tex
		var f := MeshInstance3D.new()
		f.mesh = quad
		f.material_override = mat
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visible = false
		add_child(f)
		_flashes.append(f)
		_flash_mats.append(mat)
		_flash_age[i] = -1.0


## Bright core, soft rim: a short star of light on the crystal.
static func _flash_texture() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex
