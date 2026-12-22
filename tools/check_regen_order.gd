extends "res://tools/_check_base.gd"
## #572: a regen value waiting for its 0.25 s batch must not reach the clients after a newer HP value.
## Order per case: regen puts a value in the batch, then a hit, a heal, a respawn or a death by the match
## rules changes the HP, then the batch goes out. Nothing in that batch may differ from the HP the server has.


func _ready() -> void:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = 2 # someone else's pawn, as on a dedicated server
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	await get_tree().physics_frame
	Game.is_offline = false
	_case(p, "a hit", func() -> void: p.apply_hit(p.global_position, Vector3.UP, 30.0, false))
	_case(p, "a heal", func() -> void: Pickups.apply(Game, p, &"heal"))
	_case(p, "a respawn", func() -> void: Game.respawn_pawn(p))
	_case(p, "a kill", func() -> void: p.apply_hit(p.global_position, Vector3.UP, 500.0, false))
	print("REGEN ORDER CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


func _case(p: Player, what: String, change: Callable) -> void:
	p.is_dead = false
	p._spawn_protect = 0.0
	p.set_armour(0.0)
	Game.set_hp(p, 40.0)
	p.since_hurt = Player.REGEN_DELAY
	Game._regen_sync_t = 1.0 # the batch is not due yet
	Combat.tick_regen(Game, 0.05)
	var waiting := float(Game._regen_dirty.get(p.peer_id, -1.0))
	_ok(waiting > 40.0 and is_equal_approx(waiting, Game.hp_of(p)), "before %s: regen %.2f waits for its batch" % [what, waiting])
	change.call()
	var now: float = Game.hp_of(p)
	_ok(absf(now - waiting) > 1.0, "%s changed the HP to %.1f" % [what, now])
	var sent := float(Game._regen_dirty.get(p.peer_id, now))
	_ok(is_equal_approx(sent, now), "after %s the batch holds no older value (%.2f, server has %.2f)" % [what, sent, now])
