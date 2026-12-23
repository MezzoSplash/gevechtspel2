extends Node
## #624, server half of tools/net_killcam.sh: a normal dedicated server that puts its two clients on an
## open strip, FAR apart, and lets the first kill end the round, so that kill is the final killcam. The
## client that picked the UAV is the killer. Not a check on its own.
const KILLER := Vector3(-14.0, 0.05, 28.0) # a strip of the quay with nothing in the way, along +x
const FAR := 16.0

var _placed := false


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game


func _physics_process(_delta: float) -> void:
	if _placed or Game.play_locked() or not Game._round_active or Game.players().size() != 2:
		return
	var killer := 0
	var victim := 0
	for p in Game.players():
		match (Game.streak_choices.get(p.peer_id, []) as Array).slice(0, 1):
			[&"uav"]: killer = p.peer_id
			[&"shield"]: victim = p.peer_id
	if killer == 0 or victim == 0:
		return
	_placed = true
	Game.kill_limit = 1
	var east := Basis(Vector3.UP, -PI / 2.0)
	Game.broadcast_respawn.rpc(killer, Transform3D(east, KILLER))
	Game.broadcast_respawn.rpc(victim, Transform3D(east, KILLER + Vector3(FAR, 0, 0)))
