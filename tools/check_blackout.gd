extends "res://tools/_check_base.gd"
## Blackout (#618): 20 s in which the enemy's minimap shows no UAV dots and no shot dots, their UAV
## comes down, one they call in meanwhile shows afterwards, FFA hits everyone but the owner, and every
## place that clears the radar clears this too.
##   godot --headless --path . res://tools/check_blackout.tscn
const PAWN := preload("res://scenes/player.tscn")
const FOE := -1

var _me: Player
var _foe: Player


func _ready() -> void:
	Game.is_offline = true
	Game.round_frozen = false
	Game.mode = Game.MODE_TDM
	_me = _pawn(1, 0)
	_foe = _pawn(FOE, 1)
	await get_tree().physics_frame

	# Our UAV flies when the enemy starts a Blackout.
	Game._grant_radar(1)
	_ok(_sees(), "with a UAV the enemy is on the minimap")
	_blackout(FOE)
	_ok(Game.radar_left == 0.0 and _drones() == 0, "their Blackout takes our UAV down")
	_foe.last_shot_ms = Time.get_ticks_msec()
	_ok(not _sees(), "and an enemy shot shows no dot")
	_ok(not Blackout.hits(Game, _foe), "their own side keeps its minimap")

	# A UAV during the Blackout: it flies, and shows once the Blackout is over.
	_foe.last_shot_ms = -100000
	Game._grant_radar(1)
	_ok(Game.radar_left > 20.0 and _drones() == 1 and not _sees(), "a UAV called in meanwhile flies unseen")
	Blackout.tick(Game, 15.0)
	_blackout(FOE)
	_ok(is_equal_approx(float(Game.blackouts[FOE].left), Blackout.TIME), "a second one starts the 20 s again, they do not add up")
	Game._grant_radar(1)
	Blackout.tick(Game, Blackout.TIME - 0.1)
	_ok(not _sees(), "dark until the end")
	Blackout.tick(Game, 0.2)
	_ok(_sees(), "and after 20 s the UAV shows")

	# Ours leaves us alone.
	_blackout(1)
	_ok(int(Game.streak_charges[1]) == 0, "the key spends the charge")
	_ok(_sees() and _drones() == 1 and Blackout.hits(Game, _foe), "our own Blackout keeps our UAV and hits them")
	Game.clear_radar()
	_ok(Game.blackouts.is_empty(), "clear_radar ends every Blackout")

	# FFA: everyone but the owner, whatever colour they wear.
	Game.mode = Game.MODE_FFA
	_foe.team_id = 0
	_blackout(FOE)
	_ok(Blackout.hits(Game, _me) and not Blackout.hits(Game, _foe), "in FFA it hits everyone but its owner")
	Game.clear_radar()

	# A late joiner: the time that is left, without the popup.
	Blackout.apply(Game, 0, FOE, 7.5, "")
	_ok(is_equal_approx(float(Game.blackouts[FOE].left), 7.5), "a joiner gets the time that is left")
	Blackout.apply(Game, 0, FOE, 1e9, "")
	_ok(is_equal_approx(float(Game.blackouts[FOE].left), Blackout.TIME), "never more than 20 s")
	Game.reset_session()
	_ok(Game.blackouts.is_empty(), "leaving clears it")
	print("BLACKOUT CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


func _pawn(peer: int, team: int) -> Player:
	var p := PAWN.instantiate() as Player
	p.name = str(peer)
	p.peer_id = peer
	p.is_bot = peer < 0
	p.team_id = team
	add_child(p)
	p.set_physics_process(false)
	return p


## Hands over the charge and presses the key.
func _blackout(peer: int) -> void:
	if peer < 0: # a bot never picks it: straight to the effect
		Blackout.grant(Game, peer)
		return
	Game.streak_choices[peer] = [&"blackout"]
	Game.streak_charges[peer] = Game.CHARGE_BLACKOUT
	Game.try_activate_streak(peer, 0)


## Is the enemy on my minimap? The same question Minimap._draw asks.
func _sees() -> bool:
	var dark := Blackout.hits(Game, _me)
	return Minimap.mark_for(_foe, _me, Game.radar_left > 0.0, Time.get_ticks_msec(), dark) == Minimap.MARK_ENEMY


func _drones() -> int:
	return get_tree().get_nodes_in_group("uav_drone").filter(func(d: UavDrone) -> bool: return d._falling < 0.0).size()
