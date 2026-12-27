class_name BlobShadow
extends MeshInstance3D
## The round shadow straight under a pawn (#631): it tells how high somebody is while jumping or
## surfing, on every quality level. Drawing only, one per crystal body: live pawns, killcam ghosts
## and, in first person, your own.
## It never gives anybody away: it stops at the first floor below, it is depth-tested, and it is
## only there while the body itself is drawn and the camera has a clear line to it. So no dark spot
## on the street under someone behind the edge of a roof.

const WORLD_MASK := 1
const DROP := 14.0 # m below the feet where it is gone
const SIZE := Vector2(1.0, 0.6) # m across, at the feet and at DROP
const DARK := Vector2(0.6, 0.2) # opacity, the same two
const LIFT := 0.02 # m off the floor
const FAR := 80.0 # m from the camera: a pixel or two, not worth the rays
const SEEN_EVERY := 0.05 # s between two looks along the camera's line
const POINTS: Array[float] = [1.5, 0.9, 0.2] # m above the feet: seen when one of these is

const SHADER := "
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
uniform float dark = 0.5;
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = dark * smoothstep(1.0, 0.25, length(UV * 2.0 - 1.0));
}
"

static var _shader: Shader
static var _quad: PlaneMesh

var _body: Node3D
var _mat := ShaderMaterial.new()
var _look := 0.0
var _seen := false


## One under `body`, on its parent: your own body is hidden in first person, the shadow is not.
static func attach(body: Node3D) -> void:
	var host := body.get_parent()
	if host == null or host.has_node("BlobShadow"):
		return
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
		_quad = PlaneMesh.new()
		_quad.size = Vector2.ONE
	var b := BlobShadow.new()
	b.name = "BlobShadow"
	b._body = body
	b._mat.shader = _shader
	b.mesh = _quad
	b.material_override = b._mat
	b.cast_shadow = SHADOW_CASTING_SETTING_OFF
	b.top_level = true
	b.visible = false
	b._look = randf() * SEEN_EVERY # not every pawn on the same frame
	host.add_child(b)


func _process(delta: float) -> void:
	_look -= delta
	visible = _place(get_viewport().get_camera_3d())


## Puts it on the floor under the pawn. False = nothing to show.
func _place(cam: Camera3D) -> bool:
	if cam == null or not is_instance_valid(_body):
		return false
	var own := _own_eyes(cam)
	if not own and not _body.is_visible_in_tree():
		_look = 0.0 # back in sight: look at once
		return false
	var feet := _body.global_position
	if own: # drawn between two ticks (PawnView), like the camera
		feet = cam.global_position + Vector3.DOWN * (get_parent() as Player).head.position.y
	elif not _in_view(cam, feet):
		return false
	var hit := _ray(feet + Vector3.UP * 0.5, feet + Vector3.DOWN * DROP)
	if hit.is_empty():
		return false
	var n: Vector3 = hit.normal
	if n.y < 0.2: # a wall, or the ray began inside something
		return false
	var k := clampf((feet.y - (hit.position as Vector3).y) / DROP, 0.0, 1.0)
	var side := n.cross(Vector3.BACK).normalized()
	var size := lerpf(SIZE.x, SIZE.y, k)
	global_transform = Transform3D(Basis(side * size, n * size, side.cross(n) * size), hit.position + n * LIFT)
	_mat.set_shader_parameter(&"dark", lerpf(DARK.x, DARK.y, k))
	return true


## Looking through this pawn's own camera.
func _own_eyes(cam: Camera3D) -> bool:
	var p := get_parent() as Player
	return p != null and p.is_local() and not p.is_dead and p.camera == cam and p.is_visible_in_tree()


func _in_view(cam: Camera3D, feet: Vector3) -> bool:
	var eye := cam.global_position
	if eye.distance_squared_to(feet) > FAR * FAR:
		return false
	if _look <= 0.0:
		_look = SEEN_EVERY
		_seen = false
		for y in POINTS:
			if _ray(eye, feet + Vector3.UP * y).is_empty():
				_seen = true
				break
	return _seen


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK))
