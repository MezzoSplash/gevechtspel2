class_name MeteorFx
extends Node3D
## What you see and hear of a Meteor (#619): crystal around the rider with a tail behind it (not in the
## rider's own view), and the marker on the floor. The rider has it while aiming, everybody else as soon
## as the fall begins. Lives under the Meteor node, so it stands in world space and goes away with it.

const HOT := Color(1.0, 0.5, 0.16)
const SHARDS := 7
const MARK_R := 3.2 # m: about where the blast still kills
const BEAM_H := 9.0
const SFX_LAUNCH := preload("res://assets/sounds/meteor_launch.wav")
const SFX_FALL := preload("res://assets/sounds/meteor_fall.wav")

var falling := false
var _rider: Node3D
var _rock: Node3D
var _tail: CPUParticles3D
var _mark: Node3D
var _t := 0.0


## `own`: seen from the rider's own eyes. The killcam plays it on a ghost, quiet when the clip opens halfway.
func launch(rider: Node3D, own: bool, loud := true) -> void:
	_rider = rider
	if not own:
		_build_rock()
	if loud:
		_say(SFX_LAUNCH, rider.global_position, 16.0)


func fall(spot: Vector3) -> void:
	falling = true
	mark(spot)
	_say(SFX_FALL, spot, 22.0)


## The landing spot: a ring over the floor, crystal teeth that point in, and a beam to find it by.
func mark(spot: Vector3) -> void:
	if _mark == null:
		_mark = Node3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = MARK_R - 0.1
		ring.outer_radius = MARK_R + 0.1
		ring.rings = 40
		ring.ring_segments = 4
		_add(_mark, ring, _glow(0.9)).scale.y = 0.25
		for i in 4:
			var tooth := _add(_mark, CrystalMesh.part(&"shield_shard"), _glow(0.75))
			var a := TAU * i / 4.0
			tooth.rotation = Vector3(PI * 0.5, a, 0.0)
			tooth.position = Vector3(sin(a), 0.0, cos(a)) * (MARK_R * 0.7)
			tooth.scale = Vector3.ONE * 2.2
		var beam := CylinderMesh.new()
		beam.top_radius = 0.02
		beam.bottom_radius = 0.16
		beam.height = BEAM_H
		beam.radial_segments = 6
		beam.rings = 1
		_add(_mark, beam, _glow(0.35)).position.y = BEAM_H * 0.5
		add_child(_mark)
	_mark.global_position = spot + Vector3.UP * 0.08


func _build_rock() -> void:
	_rock = Node3D.new()
	for i in SHARDS:
		var a := TAU * i / SHARDS
		var m := _add(_rock, CrystalMesh.part(&"shield_shard"), _glow(0.8))
		m.position = Vector3(sin(a) * 0.6, 0.25, cos(a) * 0.6)
		m.rotation = Vector3(-0.5, a, 0.0) # leaning in to a point below the feet
		m.scale = Vector3.ONE * 1.8
	add_child(_rock)
	_tail = CPUParticles3D.new()
	_tail.amount = 48
	_tail.lifetime = 0.7
	_tail.gravity = Vector3.ZERO
	_tail.spread = 25.0
	_tail.initial_velocity_max = 1.2
	_tail.scale_amount_min = 0.4
	_tail.scale_amount_max = 1.0
	_tail.scale_amount_curve = Curve.new()
	_tail.scale_amount_curve.add_point(Vector2(0.0, 1.0))
	_tail.scale_amount_curve.add_point(Vector2(1.0, 0.0))
	_tail.mesh = CrystalMesh.part(&"shield_shard")
	_tail.material_override = _glow(0.7)
	_tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tail)
	_follow()


func _process(delta: float) -> void:
	tick(delta)


## The killcam calls this with its own clock; `rate` is the replay speed.
func tick(delta: float, rate := 1.0) -> void:
	_t += delta
	_follow()
	if _tail:
		_tail.speed_scale = rate
	if _rock:
		_rock.rotation.y += 5.0 * delta
	if _mark:
		_mark.rotation.y -= 1.6 * delta
		_mark.scale = Vector3.ONE * (1.0 + 0.05 * sin(_t * 18.0))


func _follow() -> void:
	if _rock and is_instance_valid(_rider):
		_rock.global_position = _rider.global_position
		_tail.global_position = _rider.global_position + Vector3.UP


func _glow(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(HOT, alpha)
	return m


func _add(to: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(m)
	return m


func _say(stream: AudioStream, at: Vector3, size: float) -> void:
	var sfx := AudioStreamPlayer3D.new()
	sfx.stream = stream
	sfx.bus = "SFX"
	sfx.unit_size = size
	sfx.max_distance = 90.0
	add_child(sfx)
	sfx.global_position = at
	sfx.play()
