extends Node
## #620, server half of tools/net_gravity.sh: a normal dedicated server that puts the two clients in
## place for each throw and prints where the bomb comes down. The client that picked the Gravity Bomb
## throws, the other stands 5 m from where it lands. Not a check on its own.
const ROUNDS := 3
const PAUSE := 2.5 # s after a bomb, longer than the respawn
const THROWER := Vector3(-18.0, 0.05, 28.0) # a strip of the quay with nothing in the way, along +x
const FOE := Vector3(-2.0, 0.05, 28.0)

var _down := false
var _round := 0
var _quiet := 0.0


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game


func _physics_process(delta: float) -> void:
	var down := false
	for b: GravityBomb in GravityBomb._live.values():
		_quiet = 0.0
		down = b.phase == GravityBomb.Phase.PULL
		if down and not _down:
			print("[gravity] spot %s" % b.global_position)
	_down = down
	_quiet += delta
	if _round >= ROUNDS or _quiet < PAUSE or Game.play_locked() or not Game._round_active:
		return
	var thrower := 0
	var foe := 0
	for p in Game.players():
		if p.is_dead:
			return
		match (Game.streak_choices.get(p.peer_id, []) as Array).slice(0, 2):
			[&"uav", &"gravity"]:
				thrower = p.peer_id
			[&"shield", &"gravity"]:
				foe = p.peer_id
	if thrower == 0 or foe == 0:
		return
	_round += 1
	_quiet = -5.0 # until it is thrown
	var east := Basis(Vector3.UP, -PI / 2.0)
	Game.broadcast_respawn.rpc(thrower, Transform3D(east, THROWER))
	Game.broadcast_respawn.rpc(foe, Transform3D(east, FOE))
