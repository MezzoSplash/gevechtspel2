class_name CrystalHands
extends Node3D
## Two detached floating crystal hands that hold the gun (B1 body, replaces the #165 box arms).
## Purely visual and client-side: every machine places its own copy from the pawn's weapon node.
## Right hand on the grip, left on the foregrip. `reach` can pull one hand elsewhere (the wall-run
## touch); the pose driver sets it. Same script for the third-person body and the viewmodel.
## #526: the grip used to be one fixed point 6 cm behind the gun's origin. fit_model scales every gun
## to its own length, so on a long gun that point was the stock. Now each gun has its grip and
## foregrip as a share of its length from the rear (GRIPS); the gun models themselves are untouched.

## Per gun: [grip, foregrip] as a share of WeaponModel.held_length from the rear end, then the height
## of each under the gun's axis (m, unscaled). Read off the first-person shots (tools/shot_view_hands).
## Handguns: the support hand cups the shooting hand, just in front of and under it.
const GRIPS := {
	&"rifle": [0.36, 0.66, -0.05, -0.035],
	&"smg": [0.40, 0.68, -0.05, -0.035],
	&"shotgun": [0.30, 0.64, -0.045, -0.035],
	&"slug": [0.30, 0.64, -0.045, -0.035],
	&"sniper": [0.34, 0.60, -0.05, -0.035],
	&"lmg": [0.38, 0.62, -0.05, -0.04],
	&"pistol": [0.20, 0.28, -0.06, -0.08],
	&"revolver": [0.18, 0.26, -0.06, -0.08],
}
const DEFAULT_GRIP := [0.32, 0.62, -0.045, -0.035]

var weapon: Weapon
## Optional override per hand: [point in this node's space, weight 0..1]. Empty = on the gun.
var reach: Array = [[Vector3.ZERO, 0.0], [Vector3.ZERO, 0.0]]
var _hands: Array[Node3D] = []
var _view := false
var _size := 1.0


## Third-person hands under `parent` (the crystal body).
static func attach_body(parent: Node3D, w: Weapon, glow: Material) -> CrystalHands:
	return _make(parent, "Hands", w, glow, 1.0, false)


## First-person hands under `cam`: smaller, they sit centimetres from the lens.
static func attach_view(cam: Node3D, w: Weapon, glow: Material) -> CrystalHands:
	return _make(cam, "ViewHands", w, glow, 0.6, true)


static func _make(parent: Node3D, n: String, w: Weapon, glow: Material, size: float, view: bool) -> CrystalHands:
	var h := CrystalHands.new()
	h.name = n
	h.weapon = w
	h._view = view
	h._size = size
	parent.add_child(h)
	var shell := CrystalMesh.shell_material()
	if view:
		# #526: centimetres from the lens a flat-lit shard read as a plaster cube. A cool rim and a
		# bit more gloss make the facets read as cut crystal.
		shell.rim_enabled = true
		shell.rim = 0.6
		shell.rim_tint = 0.4
		shell.roughness = 0.22
		shell.albedo_color = Color(0.80, 0.86, 0.94)
	for i in 2:
		var hand := Node3D.new()
		h.add_child(hand)
		CrystalBody.mesh_part(hand, &"hand", shell).rotation.x = -PI / 2 # point along the gun
		var wrist := CrystalBody.mesh_part(hand, &"wrist", glow) # glowing band, not a loose cube
		wrist.rotation.x = -PI / 2
		wrist.position = Vector3(0, 0, 0.075)
		h._hands.append(hand)
	return h


## Grip and foregrip in this node's local space, or [] without a gun.
func hand_targets() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if weapon == null or not is_instance_valid(weapon):
		return out
	var id: StringName = weapon.def.id if weapon.def else &""
	var g: Array = GRIPS.get(id, DEFAULT_GRIP)
	var length := WeaponModel.held_length(id)
	var rear := WeaponModel.REAR_T * length # +Z is toward the stock
	var wt := weapon.global_transform
	var inv := global_transform.affine_inverse()
	out.append(inv * (wt * Vector3(0.0, float(g[3]), rear - float(g[1]) * length))) # left: foregrip
	out.append(inv * (wt * Vector3(0.0, float(g[2]), rear - float(g[0]) * length))) # right: grip
	return out


## Where hand `i` goes to point at `world_at`: `arm` metres from its grip toward it, in this node's
## space. `reach` lerps to a point, so it cannot take a far target (a grapple anchor 20 m off) directly:
## the hand would fly most of the way there.
func reach_toward(i: int, world_at: Vector3, arm: float) -> Vector3:
	var t := hand_targets()
	if t.size() <= i:
		return Vector3.ZERO
	var d := to_local(world_at) - t[i]
	return t[i] + d.normalized() * arm if d.length_squared() > 1e-6 else t[i]


## Hand `i` position right now (for checks).
func hand_position(i: int) -> Vector3:
	return _hands[i].position


func _process(_delta: float) -> void:
	# A duplicate (corpse, fall icon) copies this node without its hand list: it keeps its last pose.
	if _hands.is_empty() or not is_visible_in_tree():
		return
	var t := hand_targets()
	var show := t.size() == 2 and (weapon.model_shown() if _view else true)
	for i in 2:
		_hands[i].visible = show
	if not show:
		return
	var aim := weapon.global_transform.basis.z
	var look := Basis.looking_at(global_transform.basis.inverse() * -aim, Vector3.UP) if absf(aim.y) < 0.98 else Basis()
	for i in 2:
		var w := float(reach[i][1])
		_hands[i].position = t[i].lerp(reach[i][0], w)
		_hands[i].basis = look.scaled(Vector3.ONE * _size)
