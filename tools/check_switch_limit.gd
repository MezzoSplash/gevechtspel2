extends "res://tools/_check_base.gd"
## #576: a client that floods weapon switches. The others hear a budget's worth and then where it ended, the
## server keeps following the gun (or its shots would be refused), and hands at a normal pace lose nothing.
## Also: the FFA spawn pick draws from the match RNG, so a seeded replay spawns the same.

const PEER := 2

class Sender extends "res://tools/_spy_api.gd":
	func _get_remote_sender_id() -> int:
		return PEER


var _spy: MultiplayerAPIExtension


func _switches() -> Array:
	return _spy.sent.filter(func(c: Array) -> bool: return c[0] == &"sync_weapon")


func _ready() -> void:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = PEER
	p.name = "P2"
	p.loadout = PlayerClasses.default_loadout()
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	await get_tree().physics_frame
	Game.is_offline = false
	_spy = Sender.new()
	_spy.install(get_tree())
	var guns := [String(p.loadout.primary), String(p.loadout.secondary)]
	p.weapon.equip_remote(StringName(guns[0]))

	for i in 10:
		Combat.request_switch(Game, guns[(i + 1) % 2])
	_ok(_switches().size() == 10, "10 switches in a row all reach the others (%d)" % _switches().size())
	Game.rpc_budget.clear()
	_spy.sent.clear()
	for i in 1001:
		Combat.request_switch(Game, guns[(i + 1) % 2])
	var n := _switches().size()
	_ok(n >= 20 and n <= 60, "1001 switches at once: the others hear %d" % n)
	_ok(String(p.weapon.def.id) == guns[1], "the server holds the last gun (%s)" % p.weapon.def.id)
	await get_tree().create_timer(0.5).timeout
	var last: Array = _spy.last(&"sync_weapon", PEER)
	_ok(last.size() > 1 and str(last[1]) == guns[1], "and so do the others in the end (%s)" % [last])
	_ok(_switches().size() <= n + 1, "with one message, not one per dropped switch (%d)" % (_switches().size() - n))
	_spy.uninstall(get_tree())
	Game.is_offline = true

	var state := Game.rng().state
	var m := Node.new()
	m.set_script(load("res://tools/_spawn_stub.gd"))
	add_child(m)
	Game.map_id = &"quay"
	MainSpawn.ffa_spawn(m, null)
	_ok(Game.rng().state != state, "the FFA spawn pick draws from the match RNG")
	print("SWITCH LIMIT CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()
