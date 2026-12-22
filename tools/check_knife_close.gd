extends "res://tools/_check_base.gd"
## #584: a knife thrown at someone who stands right against you hits. It starts 0.5 m ahead of the eye, which
## up close is inside the other body, and a ray that starts inside a body does not hit it. Real throws, with the
## player's own key handler (PawnKit) and through the server's own entry (Throwables).
##   godot --headless --path . res://tools/check_knife_close.tscn   → "KNIFE CLOSE CHECK OK"

const TICKS := 12 # 0.2 s: 6 m of flight
const PLATE := 1000.0 # armour that takes the whole hit: nobody dies, so no killcam or respawn in between

var _me: Player


func _pawn(id: int, team: int) -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = id
	p.name = "P%d" % id
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.team_id = team
	return p


## Everyone unhurt; `at` is per pawn: metres ahead of the thrower (negative = behind).
func _place(at: Dictionary) -> void:
	for p: Player in at:
		p._spawn_protect = 0.0
		p.armour = PLATE
		p.global_position = Vector3(0, 0, -float(at[p]))
	while _me.weapon.is_throwing(): # the hand is still busy with the throw before: it would refuse this one
		await get_tree().physics_frame
	_me.knives = 1
	await get_tree().physics_frame
	await get_tree().physics_frame


func _fly() -> void:
	if _me.knives != 0:
		_ok(false, "the knife was thrown")
	for i in TICKS:
		await get_tree().physics_frame
	for k in get_tree().get_nodes_in_group("knife"):
		k.free()


func _hurt(p: Player) -> bool:
	return p.armour < PLATE


func _ready() -> void:
	Game.mode = Game.MODE_TDM
	_me = _pawn(1, 0)
	var mate := _pawn(2, 0)
	var foe := _pawn(3, 1)
	await get_tree().physics_frame
	var away := 60.0

	for d: float in [0.2, 0.4, 0.6, 0.8, 0.85, 0.95, 1.2, 3.0]:
		await _place({_me: 0.0, mate: away, foe: d})
		PawnKit.try_throw_knife(_me)
		await _fly()
		_ok(_hurt(foe), "own throw, enemy %.2f m ahead: hit" % d)
		_ok(not _hurt(_me), "and the thrower is not hurt")

	for d: float in [0.4, 0.6, 0.8]:
		await _place({_me: 0.0, mate: away, foe: -d})
		PawnKit.try_throw_knife(_me)
		await _fly()
		_ok(not _hurt(foe), "enemy %.2f m behind the thrower: not hit" % d)

	for d: float in [0.4, 0.8, 3.0]:
		await _place({_me: 0.0, mate: d, foe: away})
		PawnKit.try_throw_knife(_me)
		await _fly()
		_ok(not _hurt(mate), "teammate %.2f m ahead: not hit" % d)
		await _place({_me: 0.0, mate: d, foe: d + 0.3})
		PawnKit.try_throw_knife(_me)
		await _fly()
		_ok(_hurt(foe) and not _hurt(mate), "teammate %.2f m ahead with an enemy behind them: only the enemy" % d)

	# A client's throw: the server's copy of the thrower trails or leads the origin the client sends.
	for lag: float in [-0.4, 0.4]:
		await _place({_me: 0.0, mate: away, foe: 0.8 + lag})
		var eye := _me.camera.global_position + Vector3(0.12, 0.0, -0.5 - lag)
		Throwables.throw_knife(Game, _me, eye, Vector3.FORWARD)
		await _fly()
		_ok(_hurt(foe), "server: thrower %.1f m off from the claimed origin, enemy 0.8 m ahead of it: hit" % lag)

	# A wall between two bodies that touch it still stops the knife.
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 6, 0.1)
	col.shape = box
	wall.add_child(col)
	wall.position = Vector3(0, 1, -0.45)
	add_child(wall)
	await _place({_me: 0.0, mate: away, foe: 0.9})
	PawnKit.try_throw_knife(_me)
	await _fly()
	_ok(not _hurt(foe), "a 0.1 m wall between the two: not hit")
	print("KNIFE CLOSE CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()
