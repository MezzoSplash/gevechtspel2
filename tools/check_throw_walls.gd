extends "res://tools/_check_base.gd"
## #571: a frag and a knife thrown while standing against a wall stay on the thrower's side. The hand reaches
## past the 0.4 m body, so the throw used to start inside the wall and flew on behind it.
## - the player's own throw (PawnKit), walls 0.2 to 1.0 m thick, straight on and at an angle, and a low ceiling;
## - the server's throw (Throwables) with an origin a client claims to be behind the wall;
## - a bot does not count a throw into the wall in front of it as clear;
## - in the open the throw starts exactly where it always did.

const FACE := -0.4 # the wall face touches the body
const TICKS := 40


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	body.position = at
	add_child(body)
	return body


func _ready() -> void:
	_box(Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = 1
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	await get_tree().physics_frame
	await _open_field(p)
	for thick: float in [0.2, 0.3, 0.5, 1.0]:
		var wall := _box(Vector3(12, 8, thick), Vector3(0, 3, FACE - thick * 0.5))
		await get_tree().physics_frame
		for yaw: float in [0.0, 40.0, -40.0]:
			await _throw(p, "%.1f m wall, %d degrees" % [thick, yaw], yaw, 0.0, func(at: Vector3) -> bool: return at.z > FACE)
		await _server(p, thick)
		if thick == 0.2:
			_bot(p)
		wall.free()
	var roof := _box(Vector3(12, 0.3, 12), Vector3(0, 1.85 + 0.15, 0))
	await get_tree().physics_frame
	await _throw(p, "low ceiling, straight up", 0.0, 89.0, func(at: Vector3) -> bool: return at.y < 1.85)
	roof.free()
	print("THROW WALLS CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


## The node a throw just added, or null.
func _thrown(group: String) -> Node3D:
	var all := get_tree().get_nodes_in_group(group)
	return null if all.is_empty() else all.back() as Node3D


## Follows one projectile and tells whether it was on the right side at every step.
func _stays(thing: Node3D, inside: Callable) -> bool:
	if thing == null:
		return false
	var ok: bool = inside.call(thing.global_position)
	for i in TICKS:
		await get_tree().physics_frame
		if not is_instance_valid(thing):
			break
		ok = ok and inside.call(thing.global_position)
	if is_instance_valid(thing):
		thing.free()
	return ok


func _throw(p: Player, label: String, yaw: float, pitch: float, inside: Callable) -> void:
	p.rotation_degrees.y = yaw
	p.head.rotation_degrees.x = pitch
	p.grenades = 1
	p.knives = 1
	PawnKit.try_throw_grenade(p)
	_ok(await _stays(_thrown("grenade"), inside), "frag stays on this side: %s" % label)
	Throwables.throw_knife(Game, p, _hand(p, 0.5, 0.12), -p.camera.global_basis.z)
	_ok(await _stays(_thrown("knife"), inside), "knife stays on this side: %s" % label)
	p.rotation_degrees.y = 0.0
	p.head.rotation_degrees.x = 0.0


func _hand(p: Player, ahead: float, side: float) -> Vector3:
	return p.camera.global_position - p.camera.global_basis.z * ahead + p.camera.global_basis.x * side


## A client says where its throw starts. The server must not take a point past the wall.
func _server(p: Player, thick: float) -> void:
	var behind := _hand(p, 0.4 + thick + 0.2, 0.0)
	var inside := func(at: Vector3) -> bool: return at.z > FACE
	p.grenades = 1
	p.knives = 1
	Throwables.throw_grenade(Game, p, behind, Vector3.FORWARD)
	_ok(await _stays(_thrown("grenade"), inside), "server: a frag claimed behind the %.1f m wall starts in front of it" % thick)
	Throwables.throw_knife(Game, p, behind, Vector3.FORWARD)
	_ok(await _stays(_thrown("knife"), inside), "server: a knife claimed behind the %.1f m wall starts in front of it" % thick)


func _bot(p: Player) -> void:
	var brain := BotBrain.new()
	brain.pawn = p
	brain.style = BotStyle.by_id(&"chaos")
	p.grenades = 1
	var from := p.head.global_position
	var threw := BotGrenade.throw_pitched(brain, from, Vector3(0, 0, -10), Vector3(0, 0.4, -10), 0.1)
	_ok(not threw and p.grenades == 1, "a bot keeps its frag when it stands against a wall")
	var nade := _thrown("grenade")
	if nade:
		nade.free()


func _open_field(p: Player) -> void:
	p.grenades = 1
	p.knives = 1
	PawnKit.try_throw_grenade(p)
	var nade := _thrown("grenade")
	_ok(nade != null and nade.global_position.is_equal_approx(_hand(p, 0.6, 0.0)), "open field: the frag starts 0.6 m ahead, as before")
	if nade:
		nade.free()
	PawnKit.try_throw_knife(p)
	var knife := _thrown("knife")
	_ok(knife != null and knife.global_position.is_equal_approx(_hand(p, 0.5, 0.12)), "open field: the knife starts at the right hand, as before")
	if knife:
		knife.free()
	await get_tree().physics_frame
