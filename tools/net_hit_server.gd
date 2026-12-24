extends Node
## #628, server half of tools/net_hit.sh: a normal dedicated server that puts its client and its one bot on
## an open strip, DIST apart, and keeps that bot still and alive, so every shot of the client is a hit.
## Not a check on its own.
const SHOOTER := Vector3(-14.0, 0.05, 28.0) # a strip of the quay with nothing in the way, along +x
const DIST := 8.0

var _placed := false


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game


func _physics_process(_delta: float) -> void:
	if Game.play_locked() or not Game._round_active or Game.players().size() != 2:
		return
	var bots := Game.players().filter(func(p: Player) -> bool: return p.is_bot)
	var humans := Game.players().filter(func(p: Player) -> bool: return not p.is_bot)
	if bots.size() != 1 or humans.size() != 1:
		return
	var bot: Player = bots[0]
	var east := Basis(Vector3.UP, -PI / 2.0)
	if not _placed:
		_placed = true
		bot.set_physics_process(false)
		Game.broadcast_respawn.rpc(bot.peer_id, Transform3D(east, SHOOTER + Vector3(DIST, 0, 0)))
		Game.broadcast_respawn.rpc(humans[0].peer_id, Transform3D(east, SHOOTER))
	bot._spawn_protect = 0.0
	Game.set_hp(bot, Player.MAX_HP)
