extends Node
## #617, server half of tools/net_streaks.sh: a normal dedicated server that also hits whoever wears a
## whole Crystal Shield, twice (15, then 60), through the ordinary damage path. Everything the clients
## see of it comes over the network. Not a check on its own.
const FIRST_HIT := 3.0 # s after the shield went up
const SECOND_HIT := 5.0

var _t := 0.0


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game


func _physics_process(delta: float) -> void:
	for p in Game.players():
		if CrystalShield.for_owner(p.peer_id) == null:
			continue
		var was := _t
		_t += delta
		p._spawn_protect = 0.0
		if was < FIRST_HIT and _t >= FIRST_HIT:
			p.apply_hit(p.global_position, Vector3.UP, 15.0, false, 0, &"rifle")
		elif was < SECOND_HIT and _t >= SECOND_HIT:
			p.apply_hit(p.global_position, Vector3.UP, 60.0, false, 0, &"rifle")
