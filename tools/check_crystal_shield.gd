extends "res://tools/_check_base.gd"
## Crystal Shield (#617): 50 armour on top of what you wear (90 with a plate), the outer layer, until it
## breaks or you die; a plate never lowers it; a whole one keeps the charge; the ring thins out with it.
##   godot --headless --path . res://tools/check_crystal_shield.tscn
const PAWN := preload("res://scenes/player.tscn")

var _me: Player


func _ready() -> void:
	Game.is_offline = true
	Game.round_frozen = false
	_me = PAWN.instantiate() as Player
	_me.name = "1"
	_me.peer_id = 1
	add_child(_me)
	await get_tree().physics_frame
	_me._spawn_protect = 0.0
	Game.set_hp(_me, Player.MAX_HP)
	Game.streak_choices[1] = [&"shield", &"rcxd", &"los"]

	_ok(_fire() and is_equal_approx(_me.armour, 50.0), "the streak gives 50 armour (%.0f)" % _me.armour)
	_ok(_ring() == 10, "with ten shards round the body (%d)" % _ring())
	_ok(not _fire() and is_equal_approx(_me.armour, 50.0), "a whole shield does nothing and keeps the charge")

	_hit(15.0)
	_ok(is_equal_approx(_me.armour, 35.0) and Game.hp_of(_me) == Player.MAX_HP, "a hit wears it down before HP (%.0f)" % _me.armour)
	_ok(_ring() == 7, "and three shards are gone (%d left)" % _ring())
	_ok(Pickups.apply(Game, _me, &"shield") and is_equal_approx(_me.armour, 75.0), "a plate goes under it: 35 + 40 (%.0f)" % _me.armour)
	_ok(not Pickups.apply(Game, _me, &"shield") and is_equal_approx(_me.armour, 75.0), "a second plate stays on its pad and lowers nothing")
	_ok(_fire() and is_equal_approx(_me.armour, 90.0), "a worn shield is made whole again, 90 at most (%.0f)" % _me.armour)
	_ok(_ring() == 10, "with all its shards")

	_hit(60.0)
	_ok(is_equal_approx(_me.armour, 30.0) and CrystalShield.for_owner(1) == null, "60 damage breaks it, the plate keeps the rest (%.0f)" % _me.armour)
	await get_tree().process_frame
	_ok(_ring() == 0, "and the ring is gone")
	_ok(not Pickups.apply(Game, _me, &"heal") and Pickups.apply(Game, _me, &"shield") and is_equal_approx(_me.armour, 40.0),
		"a plate alone still stops at 40 (%.0f)" % _me.armour)

	_fire()
	Game.clear_radar()
	_ok(CrystalShield.for_owner(1) == null and is_equal_approx(_me.armour, 40.0), "a round end takes the shield and leaves the plate (%.0f)" % _me.armour)
	_fire()
	_hit(500.0)
	_ok(_me.is_dead and CrystalShield.for_owner(1) == null and _me.armour == 0.0, "dying ends it")
	_me.apply_respawn_state()
	await get_tree().process_frame
	_ok(_me.armour == 0.0 and _ring() == 0, "and the next life starts without")

	# A client works the wear out from the armour in the hurt events, and a late joiner hears the state.
	_me._spawn_protect = 0.0
	CrystalShield.on_sync(1, 50.0, 90.0)
	_me.apply_hurt_state(100.0, false, Vector3.INF, 70)
	_ok(is_equal_approx(CrystalShield.left_of(_me), 30.0) and _ring() == 6, "a client reads the wear from the armour (%.0f left)" % CrystalShield.left_of(_me))
	_me.apply_hurt_state(100.0, false, Vector3.INF, 38)
	_ok(CrystalShield.for_owner(1) == null and is_equal_approx(_me.armour, 38.0), "and sees it break")
	await get_tree().process_frame
	CrystalShield.on_sync(1, 12.0, 52.0)
	_ok(is_equal_approx(CrystalShield.left_of(_me), 12.0) and _ring() == 3, "a late joiner gets the worn one (%d shards)" % _ring())
	_me.queue_free()
	await get_tree().process_frame
	_ok(CrystalShield._live.is_empty(), "a pawn that leaves takes it along")

	await _bar()
	print("CRYSTAL SHIELD CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


## The armour bar fits both together, and only a gain is announced.
func _bar() -> void:
	var hud: Hud = (load("res://scenes/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	await get_tree().process_frame
	hud._on_armour(90.0)
	_ok(is_equal_approx(hud.vitals.armour_fill.anchor_right, 1.0), "90 fills the armour bar")
	_ok(hud.vitals.toast.text == "+90 ARMOUR", "a gain is announced (%s)" % hud.vitals.toast.text)
	hud._on_armour(40.0)
	_ok(is_equal_approx(hud.vitals.armour_fill.anchor_right, 40.0 / 90.0) and hud.vitals.toast.text == "+90 ARMOUR", "a loss only shortens the bar")
	hud.queue_free()


## Hands over the charge and presses the key; true when it was spent.
func _fire() -> bool:
	Game.streak_charges[1] = Game.CHARGE_SHIELD
	Game.try_activate_streak(1, 0)
	return int(Game.streak_charges[1]) == 0


func _hit(damage: float) -> void:
	_me.apply_hit(_me.global_position, Vector3.UP, damage, false, 0, &"rifle")


func _ring() -> int:
	var ring := _me.get_node_or_null("CrystalShieldRing")
	return 0 if ring == null else ring.get_children().filter(func(n: Node3D) -> bool: return n.visible).size()
