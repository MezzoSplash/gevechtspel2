class_name RcXdBody
extends RefCounted
## #317: the RC-XD's body — the GLB model scaled onto the hitbox, the roof bar that tells the teams
## apart, and the animation that leans the car on throttle and brake, rolls it in a turn and bobs it
## after a landing. Split out of `scripts/rc_xd.gd` as a pure move: the bodies are the old RcXd
## methods with the car passed in, and the animation state stays on the car, because the driving step
## writes into it.

const TILT_PITCH := 0.010 # rad of nose up per m/s² of forward accel
const TILT_ROLL := 0.012 # rad of roll per m/s² of sideways accel
const TILT_MAX := 0.16
const SPRING := 140.0
const DAMP := 13.0
const BODY_SCENE := preload("res://assets/gadgets/RCExplody.glb")


func build(car: RcXd) -> void:
	car._tilt_node = make(car.owner_team)
	car.add_child(car._tilt_node)


## The model on its tilt node, for the match and for the killcam (#624). Scaled onto the existing
## hitbox: shots still use `RcXd.WIDTH` / `HEIGHT` / `LENGTH`.
static func make(team: int) -> Node3D:
	var tilt := Node3D.new()
	tilt.name = "Tilt"
	var model := BODY_SCENE.instantiate() as Node3D
	model.name = "Body"
	model.rotation.y = PI
	tilt.add_child(model)
	var bounds := mesh_bounds(model)
	var span := maxf(bounds.size.z, 0.05)
	model.scale = Vector3.ONE * (RcXd.LENGTH / span)
	bounds = mesh_bounds(model)
	var mid := bounds.get_center()
	model.position -= Vector3(mid.x, bounds.position.y + RcXd.HEIGHT * 0.5, mid.z)
	team_mark(tilt, team, -RcXd.HEIGHT * 0.5 + bounds.size.y)
	return tilt


## The whole subtree in the model's own space: a GLB nests meshes under plain nodes.
static func mesh_bounds(model: Node3D) -> AABB:
	var acc := AABB()
	var has := false
	var stack: Array = [[model, model.transform]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is MeshInstance3D and (node as MeshInstance3D).mesh:
			var box: AABB = xf * (node as MeshInstance3D).mesh.get_aabb()
			acc = box if not has else acc.merge(box)
			has = true
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, xf * (child as Node3D).transform])
			else:
				stack.append([child, xf])
	return acc if has else AABB(Vector3.ZERO, Vector3.ONE)


## The GLB uses one paint for both teams. The roof bar is how you tell them apart.
static func team_mark(tilt: Node3D, team: int, top_y: float) -> void:
	var mark := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.02, 0.36)
	mark.mesh = box
	var paint := Player.team_color(team)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = paint
	mat.emission_enabled = true
	mat.emission = paint
	mat.emission_energy_multiplier = 0.8
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mark.material_override = mat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.position = Vector3(0.0, top_y - 0.005, 0.0)
	tilt.add_child(mark)


## Pitch on throttle and brake, roll in a turn, a bob after landing. Body only.
func animate(car: RcXd, delta: float) -> void:
	if car._tilt_node == null or delta <= 0.0:
		return
	var accel := (car.velocity - car._prev_body_vel) / delta
	car._prev_body_vel = car.velocity
	var basis_now := Basis(Vector3.UP, car.rotation.y)
	var fwd := -basis_now.z
	var right := basis_now.x
	var a_long := clampf(accel.dot(fwd), -40.0, 40.0)
	var a_side := clampf(accel.dot(right), -40.0, 40.0)
	var target := Vector2(
		clampf(a_long * TILT_PITCH, -TILT_MAX, TILT_MAX),
		clampf(a_side * TILT_ROLL, -TILT_MAX, TILT_MAX))
	car._tilt_v += ((target - car._tilt) * SPRING - car._tilt_v * DAMP) * delta
	car._tilt += car._tilt_v * delta
	car._bob_v += (-car._bob * SPRING - car._bob_v * DAMP) * delta
	car._bob = clampf(car._bob + car._bob_v * delta, -0.12, 0.12)
	# Lie on the floor under the car (ramps), in the car's own yaw frame.
	var up := Vector3.UP
	if car.authority_sim or car.predict:
		if car.is_on_floor():
			up = car.get_floor_normal()
	else:
		var q := PhysicsRayQueryParameters3D.create(car.global_position, car.global_position + Vector3.DOWN * (RcXd.HEIGHT * 0.5 + 0.35))
		q.collision_mask = 1
		var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			up = hit.normal
	var local_up := basis_now.inverse() * up
	car._floor_up = car._floor_up.lerp(local_up, 1.0 - exp(-12.0 * delta)).normalized()
	var align := Basis(Quaternion(Vector3.UP, car._floor_up))
	car._tilt_node.basis = align * Basis.from_euler(Vector3(car._tilt.x, 0.0, car._tilt.y))
	car._tilt_node.position.y = car._bob
