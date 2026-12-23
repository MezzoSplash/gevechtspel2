class_name CrystalShatter
extends Node
## #321: a crystal body breaks at a kill. Every drawn part of the B1 figure (torso, chest plate,
## shoulders, head, visor, seams, pelvis, limbs, feet, hands) becomes a shard that flies off: away from
## the last hit, with the body's own speed on top (a kill on a surfer flies along), and a little
## outward from the chest so the figure comes apart instead of moving as one. A headshot breaks the
## head first: it leaves HEAD_LEAD earlier and harder. The seams dim in the team colour, and after
## LIFE - FADE the shards fade out and are freed.
##
## Cosmetic and local like PhysFx: nothing touches the simulation or the network, every machine breaks
## its own copy, a dedicated server breaks nothing. The live death (PawnVitals.apply_hurt_state) and the
## killcam's replay of it (Killcam._run_events) both come here, so the MVP kill ends on the same break.
## Capped: MAX shards alive (MAX_LOW on graphics Low); the oldest go first.

const MAX := 120 # shards alive at once: about five bodies (16 bots die a few at a time, not all at once)
const MAX_LOW := 48
const LIFE := 1.6 # s a shard lives
const FADE := 0.5 # s of it spent fading out
const SEAM_DIM := 1.0 # s for the seams' glow to die out
const HEAD_LEAD := 0.07 # s the head leaves before the rest on a headshot
const SPEED_SHOT := 3.5 # m/s away from the hit
const SPEED_BLAST := 9.0 # m/s at a blast centre (grenade, RC-XD)
const BLAST_RANGE := 6.0
const SPREAD := 2.2 # m/s outward from the chest, so the figure comes apart
const LIFT := 2.4 # m/s up
const CARRY := 0.85 # share of the body's own velocity the shards keep
const HEAD_KICK := 6.0 # m/s extra on the head at a headshot
const GRAVITY := 22.0
const BOUNCE := 0.3
const FRICTION := 6.0
const SPIN := 9.0 # rad/s, at most
const CHEST := 1.1 # m above the feet: the centre the shards spread from

static var _inst: CrystalShatter

var _shards: Array = [] # {node, vel, spin, axis, age, wait, glow}
var _glows: Array = [] # {mat, energy, age}: one dimmed copy of the seam material per break


static func get_fx() -> CrystalShatter:
	if Game.is_dedicated:
		return null
	if is_instance_valid(_inst) and _inst.is_inside_tree():
		return _inst
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return null
	_inst = CrystalShatter.new()
	_inst.name = "CrystalShatter"
	tree.current_scene.add_child(_inst)
	return _inst


static func clear() -> void:
	if is_instance_valid(_inst):
		_inst.reset()


static func cap() -> int:
	return MAX_LOW if Game.gfx_quality == 0 else MAX


## Shards alive now (checks).
static func count() -> int:
	return _inst._shards.size() if is_instance_valid(_inst) else 0


func reset() -> void:
	for s in _shards:
		if is_instance_valid(s.node):
			(s.node as Node).queue_free()
	_shards.clear()
	_glows.clear()


## Break `body` (a pawn's BodyMesh or a killcam ghost's copy of it). `from_pos`: the shooter or the
## blast (INF: unknown, then a random side). `vel`: the body's own velocity; INF reads the crystal's
## observed motion, which every machine has, also for a remote pawn. Returns the shards made, 0 when
## there is no crystal figure to break (then the caller keeps the old fall-over).
static func break_body(body: Node3D, from_pos: Vector3, headshot := false, vel := Vector3.INF) -> int:
	if body == null or not body.is_inside_tree() or not body.is_visible_in_tree():
		return 0 # a first-person body (the killcam's killer) or a hidden pawn: nothing anyone sees
	var crystal := body.get_node_or_null("Crystal") as CrystalBody
	if crystal == null:
		return 0
	var fx := get_fx()
	if fx == null:
		return 0
	if not vel.is_finite():
		vel = crystal._vel
	return fx._break(body, crystal, from_pos, headshot, vel)


func _break(body: Node3D, crystal: CrystalBody, from_pos: Vector3, headshot: bool, vel: Vector3) -> int:
	var parts: Array[MeshInstance3D] = []
	_collect(body, parts)
	if parts.is_empty():
		return 0
	var centre := body.global_position + Vector3.UP * CHEST
	var pawn := body.get_parent() as Node3D
	if pawn != null:
		centre = pawn.global_position + Vector3.UP * CHEST
	var away := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	var speed := SPEED_SHOT * 0.4
	if from_pos.is_finite():
		var flat := centre - from_pos
		var dist := flat.length()
		flat.y = 0.0
		if flat.length_squared() > 0.0001:
			away = flat
		speed = SPEED_SHOT + (SPEED_BLAST * (1.0 - dist / BLAST_RANGE) if dist < BLAST_RANGE else 0.0)
	away = away.normalized() if away.length_squared() > 0.0001 else Vector3.FORWARD
	var head := body.get_node_or_null("HeadMesh")
	# The seams dim on a copy: the glow material is shared with the live body and its respawn.
	var glow_copy: StandardMaterial3D = null
	if crystal.glow != null:
		glow_copy = crystal.glow.duplicate() as StandardMaterial3D
		_glows.append({"mat": glow_copy, "energy": glow_copy.emission_energy_multiplier, "age": 0.0})
	var made := 0
	for part in parts:
		var mat := part.get_active_material(0)
		var is_glow := mat != null and mat == crystal.glow
		var out := part.global_position - centre
		var v := vel * CARRY + away * speed * randf_range(0.7, 1.15) + Vector3.UP * LIFT * randf_range(0.6, 1.3)
		if out.length_squared() > 0.0001:
			v += out.normalized() * SPREAD * randf_range(0.5, 1.2)
		var on_head := head != null and (part == head or head.is_ancestor_of(part))
		var wait := 0.0
		if headshot:
			if on_head:
				v += away * HEAD_KICK + Vector3.UP * HEAD_KICK * 0.35
			else:
				wait = HEAD_LEAD
		fling(part.mesh, glow_copy if is_glow and glow_copy != null else mat, part.global_transform, v, wait, on_head)
		made += 1
	return made


## One shard on its way; the oldest makes room. Also for the Crystal Shield's (#617).
func fling(mesh: Mesh, mat: Material, at: Transform3D, vel: Vector3, wait := 0.0, on_head := false) -> void:
	while _shards.size() >= cap():
		var old: Dictionary = _shards.pop_front()
		if is_instance_valid(old.node):
			(old.node as Node).queue_free()
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.material_override = mat
	add_child(m)
	m.global_transform = at
	var axis := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	_shards.append({
		"node": m, "vel": vel, "spin": randf_range(0.4, 1.0) * SPIN,
		"axis": axis.normalized() if axis.length_squared() > 0.0001 else Vector3.UP,
		"age": 0.0, "wait": wait, "head": on_head,
	})


## Every drawn mesh under `n` (visible, with a mesh). The pawn's nametag and hit marker are no meshes.
func _collect(n: Node, out: Array[MeshInstance3D]) -> void:
	for c in n.get_children():
		var n3 := c as Node3D
		if n3 == null or not n3.visible:
			continue
		var m := c as MeshInstance3D
		if m != null and m.mesh != null:
			out.append(m)
		_collect(c, out)


func _physics_process(delta: float) -> void:
	step(delta)


## One step of every shard and seam (public so a check can drive it without frames).
func step(delta: float) -> void:
	for g in _glows:
		g.age += delta
		(g.mat as StandardMaterial3D).emission_energy_multiplier = float(g.energy) * maxf(1.0 - float(g.age) / SEAM_DIM, 0.0)
	_glows = _glows.filter(func(g: Dictionary) -> bool: return float(g.age) < SEAM_DIM)
	if _shards.is_empty():
		return
	var space := get_viewport().world_3d.direct_space_state
	var i := _shards.size() - 1
	while i >= 0:
		var s: Dictionary = _shards[i]
		var node := s.node as MeshInstance3D
		s.age += delta
		if s.age >= LIFE or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_shards.remove_at(i)
			i -= 1
			continue
		if s.age > LIFE - FADE:
			node.transparency = clampf((float(s.age) - (LIFE - FADE)) / FADE, 0.0, 1.0)
		if s.age >= s.wait:
			_move(s, node, space, delta)
		i -= 1


func _move(s: Dictionary, node: MeshInstance3D, space: PhysicsDirectSpaceState3D, delta: float) -> void:
	var vel: Vector3 = s.vel
	vel.y -= GRAVITY * delta
	var from := node.global_position
	var to := from + vel * delta
	var q := PhysicsRayQueryParameters3D.create(from, to + Vector3.DOWN * 0.05)
	q.collision_mask = 1 # the world, never a pawn
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		node.global_position = to
	else:
		var n: Vector3 = hit.normal
		node.global_position = (hit.position as Vector3) + n * 0.05
		vel = vel.bounce(n) * BOUNCE
		if n.y > 0.5:
			var h := Vector3(vel.x, 0.0, vel.z).move_toward(Vector3.ZERO, FRICTION * delta * 10.0)
			vel = Vector3(h.x, vel.y if absf(vel.y) > 0.6 else 0.0, h.z)
			s.spin = float(s.spin) * 0.5
	s.vel = vel
	node.global_basis = Basis((s.axis as Vector3), float(s.spin) * delta) * node.global_basis
