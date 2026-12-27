class_name ImpactMarks
extends Node3D
## Bullet marks on world geometry: a small quad flat on the surface, debris and a short sound, all
## picked per surface (#528 point 3, SurfaceKind): stone gets a dark mark, grey dust and a chip
## crack; metal a light scuffed dent, orange sparks and a ping; wood a brown mark, splinters and a
## thwack. Pure visuals, never on a dedicated server, never on players. Pooled: once POOL marks are
## out, the oldest one is reused, so heavy fire never adds nodes. Node /root/Game/ImpactMarks.
## Marks stay LIFE seconds (#634), so they are drawn as one MultiMesh per texture (two draw calls for
## all of them), and one CELL of a wall holds one mark: a full magazine into one spot stays a group of
## holes, not a black smear, and does not push the rest of the fight out of the pool.

const POOL := 256
const PUFFS := 16
const LIFE := 18.0 # seconds a mark stays
const FADE := 3.0 # the last part of LIFE fades out
const TICK := 0.05 # seconds between two passes over the marks: a slow fade needs no more
const CELL := 0.08 # metres: a hit this close to a mark renews it
const HIDDEN := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
const SIZE := 0.13 # metres across
const ALPHA := 0.9
const LIFT := 0.006 # off the surface, against z-fighting
const PUFF_LIFE := 0.35
const WORLD_MASK := 1
const NET_SNAP := 0.25 # remote tracer end must be this close to a wall to leave a mark
const BURSTS := 8 # spark and splinter emitters each
const VOICES := 6 # impact sound players
const SOUND_GAP := 0.035 # seconds between two impact sounds (a shotgun blast plays one, not eight)
const SOUND_DB := -9.0
## Per SurfaceKind (STONE, METAL, WOOD).
const MARK_TINT: Array[Color] = [Color(1, 1, 1), Color(1, 1, 1), Color(0.95, 0.72, 0.5)]
const MARK_SCALE: Array[float] = [1.0, 0.75, 0.9]
const PUFF_COLOR: Array[Color] = [Color(0.62, 0.58, 0.52, 0.75), Color(0.55, 0.55, 0.56, 0.4), Color(0.58, 0.45, 0.3, 0.6)]
const SPARK_COLOR := Color(1.0, 0.72, 0.28)
const SPLINTER_COLOR := Color(0.52, 0.37, 0.22)
const SOUNDS: Array[Array] = [
	[preload("res://assets/sounds/impact_stone_0.wav"), preload("res://assets/sounds/impact_stone_1.wav"), preload("res://assets/sounds/impact_stone_2.wav")],
	[preload("res://assets/sounds/impact_metal_0.wav"), preload("res://assets/sounds/impact_metal_1.wav"), preload("res://assets/sounds/impact_metal_2.wav")],
	[preload("res://assets/sounds/impact_wood_0.wav"), preload("res://assets/sounds/impact_wood_1.wav"), preload("res://assets/sounds/impact_wood_2.wav")],
]

var _layers: Array[MultiMesh] = [] # the dark mark (stone, wood) and the metal dent; mark i is instance i in one
var _kinds := PackedInt32Array() # SurfaceKind per mark
var _cells := {} # Vector4i (cell, side it faces) -> mark
var _cell_of: Array[Vector4i] = []
var _wait := 0.0
var _age := PackedFloat32Array() # below 0: free
var _next := 0
var _live := 0
var _puffs: Array[CPUParticles3D] = []
var _next_puff := 0
var _sparks: Array[CPUParticles3D] = []
var _splinters: Array[CPUParticles3D] = []
var _next_burst := 0
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice := 0
var _last_sound_ms := -1000
var last_kind := -1 # SurfaceKind of the latest hit, for checks


func _ready() -> void:
	set_process(false)


## A hit from this machine's own rays (local shots, bots on the authority).
func add(pos: Vector3, normal: Vector3, collider: Object = null) -> void:
	if Game.is_dedicated or not is_inside_tree():
		return
	if collider is Player:
		return
	if normal.length_squared() < 0.0001:
		return
	if _layers.is_empty():
		_build()
	var n := normal.normalized()
	var mat := SurfaceKind.material_of(collider, pos, n)
	var kind := SurfaceKind.of_cached(mat)
	last_kind = kind
	_debris(pos + n * 0.02, n, kind)
	_sound(pos, kind)
	if _moves(collider) or not SurfaceKind.keeps_mark(mat):
		return
	var cell := _cell(pos, n)
	if _cells.has(cell):
		var old: int = _cells[cell]
		if _kinds[old] == kind:
			_age[old] = 0.0
			_layers[_layer(kind)].set_instance_color(old, Color(MARK_TINT[kind], ALPHA))
			return
		_free_mark(old)
	while _live < POOL and _age[_next] >= 0.0: # a renewed mark outlives its neighbours in the pool
		_next = (_next + 1) % POOL
	var i := _next
	_next = (_next + 1) % POOL
	if _age[i] >= 0.0:
		_free_mark(i)
	_live += 1
	_age[i] = 0.0
	_kinds[i] = kind
	_cells[cell] = i
	_cell_of[i] = cell
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3.FORWARD
	var basis := Basis.looking_at(-n, up).rotated(n, randf() * TAU)
	var size := randf_range(0.8, 1.2) * MARK_SCALE[kind]
	var layer := _layers[_layer(kind)]
	layer.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE * size), pos + n * LIFT))
	layer.set_instance_color(i, Color(MARK_TINT[kind], ALPHA))
	set_process(true)


## A drone, car or loose prop: debris and sound, but a mark would stay hanging in the air.
static func _moves(collider: Object) -> bool:
	return collider is RigidBody3D or collider is CharacterBody3D or collider is AnimatableBody3D


static func _layer(kind: int) -> int:
	return 1 if kind == SurfaceKind.METAL else 0


## The spot on the wall: grid cell plus the side it faces, so both faces of a corner keep their own.
static func _cell(pos: Vector3, n: Vector3) -> Vector4i:
	var c := Vector3i((pos / CELL).floor())
	var axis := n.abs().max_axis_index()
	return Vector4i(c.x, c.y, c.z, axis * 2 + int(n[axis] > 0.0))


func _free_mark(i: int) -> void:
	_age[i] = -1.0
	_cells.erase(_cell_of[i])
	_layers[_layer(_kinds[i])].set_instance_transform(i, HIDDEN)
	_live -= 1


## Someone else's shot: only the tracer end is known, so find the wall (and its normal) with a ray.
func add_from_tracer(from: Vector3, to: Vector3) -> void:
	if Game.is_dedicated or not is_inside_tree():
		return
	var dir := to - from
	if dir.length_squared() < 0.0025:
		return
	dir = dir.normalized()
	var query := PhysicsRayQueryParameters3D.create(from, to + dir * NET_SNAP)
	query.collision_mask = WORLD_MASK
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or (hit.position as Vector3).distance_to(to) > NET_SNAP:
		return
	add(hit.position, hit.normal, hit.collider)


func clear() -> void:
	for i in _age.size():
		if _age[i] >= 0.0:
			_free_mark(i)
	for p in _puffs + _sparks + _splinters:
		p.emitting = false
	for v in _voices:
		v.stop()
	set_process(false)


func _process(delta: float) -> void:
	_wait += delta
	if _wait < TICK:
		return
	var step := _wait
	_wait = 0.0
	for i in POOL:
		var age := _age[i]
		if age < 0.0:
			continue
		age += step
		if age >= LIFE:
			_free_mark(i)
			continue
		_age[i] = age
		if age > LIFE - FADE:
			var kind := _kinds[i]
			_layers[_layer(kind)].set_instance_color(i, Color(MARK_TINT[kind], ALPHA * (LIFE - age) / FADE))
	if _live <= 0:
		set_process(false)


func _build() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(SIZE, SIZE)
	_age.resize(POOL)
	_age.fill(-1.0)
	_kinds.resize(POOL)
	_cell_of.resize(POOL)
	for tex in [_mark_texture(), _dent_texture()]:
		var mat := StandardMaterial3D.new()
		mat.roughness = 1.0 # lit like the wall: an unlit dent would glow in the shade for LIFE seconds
		mat.metallic_specular = 0.0
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_texture = tex
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.render_priority = -1 # one box for the whole map: draw before smoke and glass, never over them
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		mm.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0) # no recount of the box per hit
		mm.instance_count = POOL
		for i in POOL:
			mm.set_instance_transform(i, HIDDEN)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_layers.append(mm)
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff_mat.vertex_color_use_as_albedo = true
	var puff_mesh := QuadMesh.new()
	puff_mesh.size = Vector2(0.05, 0.05)
	puff_mesh.material = puff_mat
	var ramp := Gradient.new() # white, tinted per surface through CPUParticles3D.color
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	for i in PUFFS:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.amount = 6
		p.lifetime = PUFF_LIFE
		p.explosiveness = 1.0
		p.local_coords = false
		p.mesh = puff_mesh
		p.spread = 35.0
		p.initial_velocity_min = 0.8
		p.initial_velocity_max = 2.0
		p.gravity = Vector3(0, -2.5, 0)
		p.damping_min = 3.0
		p.damping_max = 5.0
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.4
		p.color_ramp = ramp
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_puffs.append(p)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0.2))
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = SPARK_COLOR
	var spark_mesh := BoxMesh.new() # a streak along its velocity (particle_flag_align_y)
	spark_mesh.size = Vector3(0.012, 0.07, 0.012)
	spark_mesh.material = spark_mat
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = SPLINTER_COLOR
	wood_mat.roughness = 0.9
	var splinter_mesh := BoxMesh.new()
	splinter_mesh.size = Vector3(0.012, 0.05, 0.02)
	splinter_mesh.material = wood_mat
	for i in BURSTS:
		var s := _burst(spark_mesh, 9, 0.2, 45.0, 4.0, 9.0, -12.0, shrink)
		s.particle_flag_align_y = true
		_sparks.append(s)
		var w := _burst(splinter_mesh, 6, 0.45, 50.0, 1.8, 4.0, -14.0, shrink)
		w.particle_flag_rotate_y = true
		w.angular_velocity_min = -540.0
		w.angular_velocity_max = 540.0
		_splinters.append(w)
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.bus = &"SFX"
		v.volume_db = SOUND_DB
		v.unit_size = 3.0
		v.max_distance = 30.0
		add_child(v)
		_voices.append(v)


func _burst(mesh: Mesh, amount: int, life: float, spread: float, v_min: float, v_max: float,
		gravity: float, scale_curve: Curve) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 1.0
	p.local_coords = false
	p.mesh = mesh
	p.spread = spread
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.gravity = Vector3(0, gravity, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.scale_amount_curve = scale_curve
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _debris(pos: Vector3, n: Vector3, kind: int) -> void:
	var p := _puffs[_next_puff]
	_next_puff = (_next_puff + 1) % _puffs.size()
	p.color = PUFF_COLOR[kind]
	_fire(p, pos, n)
	if kind == SurfaceKind.METAL:
		_fire(_sparks[_next_burst], pos, n)
		_next_burst = (_next_burst + 1) % BURSTS
	elif kind == SurfaceKind.WOOD:
		_fire(_splinters[_next_burst], pos, n)
		_next_burst = (_next_burst + 1) % BURSTS


func _fire(p: CPUParticles3D, pos: Vector3, n: Vector3) -> void:
	p.global_transform = Transform3D(Basis.IDENTITY, pos)
	p.direction = n
	p.restart()


func _sound(pos: Vector3, kind: int) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_sound_ms < int(SOUND_GAP * 1000.0):
		return
	_last_sound_ms = now
	var v := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	var pool: Array = SOUNDS[kind]
	v.stream = pool[randi() % pool.size()]
	v.pitch_scale = randf_range(0.92, 1.08)
	v.global_position = pos
	v.play()


## Dark centre, soft sooty rim, transparent edge.
static func _mark_texture() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.32, 0.55, 1.0])
	g.colors = PackedColorArray([
		Color(0.02, 0.02, 0.02, 1.0),
		Color(0.06, 0.055, 0.05, 0.95),
		Color(0.14, 0.12, 0.1, 0.45),
		Color(0.2, 0.18, 0.15, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


## Metal: a small dark pit inside a light scuffed ring.
static func _dent_texture() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.3, 0.6, 1.0])
	g.colors = PackedColorArray([
		Color(0.08, 0.08, 0.09, 1.0),
		Color(0.2, 0.2, 0.21, 0.95),
		Color(0.78, 0.78, 0.76, 0.8),
		Color(0.55, 0.55, 0.54, 0.35),
		Color(0.5, 0.5, 0.5, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex
