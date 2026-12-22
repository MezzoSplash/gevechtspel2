extends "res://tools/_check_base.gd"
## #573: what the clients hear in Gun Game. After a respawn (bot and human) and after a class pick that
## counts at once, the last gun announced for a pawn is the gun of its step. And when the clock runs out
## before anyone scored, nobody wins.

const HUMAN := 2 # someone else's pawn, as on a dedicated server
const BOT := -1

var _spy: MultiplayerAPIExtension


func _pawn(id: int) -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = id
	p.is_bot = id < 0
	p.name = "P%d" % absi(id) if id > 0 else "bot%d" % absi(id)
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	return p


func _heard(id: int) -> StringName:
	var args: Array = _spy.last(&"sync_weapon", id)
	return StringName(str(args[1])) if args.size() > 1 else &"nothing"


func _ready() -> void:
	Game.mode = Game.MODE_GUN_GAME
	var human := _pawn(HUMAN)
	var bot := _pawn(BOT)
	human.loadout = PlayerClasses.default_loadout()
	await get_tree().physics_frame
	Game.is_offline = false
	_spy = (load("res://tools/_spy_api.gd") as GDScript).new() as MultiplayerAPIExtension
	_spy.install(get_tree())
	_ok(StringName(human.loadout.primary) != GunGame.LADDER[2], "the class's own gun is not the step's gun, so a mix-up shows")
	Game._apply_gun_level(HUMAN, 2)
	Game._apply_gun_level(BOT, 2)
	for round_no in 6: # the bot's reroll is random: one lucky hit must not pass the check
		_spy.sent.clear()
		Game.respawn_pawn(bot)
		_ok(_heard(BOT) == GunGame.LADDER[2] and bot.weapon.def.id == GunGame.LADDER[2],
			"bot respawn %d: clients hear %s, step 3 is %s" % [round_no + 1, _heard(BOT), GunGame.LADDER[2]])
	_spy.sent.clear()
	Game.respawn_pawn(human)
	_ok(_heard(HUMAN) == GunGame.LADDER[2] and human.weapon.def.id == GunGame.LADDER[2],
		"human respawn: clients hear %s, step 3 is %s" % [_heard(HUMAN), GunGame.LADDER[2]])
	_spy.sent.clear()
	Game.loadouts.server_submit(HUMAN, PlayerClasses.default_loadout())
	_ok(_heard(HUMAN) == GunGame.LADDER[2], "class pick: clients hear %s, step 3 is %s" % [_heard(HUMAN), GunGame.LADDER[2]])

	Game.mode = Game.MODE_TDM
	_spy.sent.clear()
	Game.respawn_pawn(human)
	_ok(_heard(HUMAN) == StringName(human.loadout.primary), "TDM still announces the class's primary (%s)" % _heard(HUMAN))
	Game.respawn_pawn(bot)
	_ok(_heard(BOT) == Weapon.LOADOUT[bot.loadout_index].id, "TDM still announces the bot's new gun (%s)" % _heard(BOT))
	_spy.uninstall(get_tree())
	Game.is_offline = true
	_winner()
	print("GUN GAME SYNC CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


func _winner() -> void:
	Game.mode = Game.MODE_GUN_GAME
	Game.scores.clear()
	Game.gun_level.clear()
	Game._apply_score(HUMAN, 0, "Anna")
	Game._apply_score(BOT, 0, "Bot")
	_ok(Game.top_player() == 0, "time up and nobody scored: nobody wins (%d)" % Game.top_player())
	Game.gun_level[BOT] = 1
	_ok(Game.top_player() == BOT, "one step up is enough to win on time (%d)" % Game.top_player())
	Game.mode = Game.MODE_FFA
	_ok(Game.top_player() == 0, "FFA without kills: nobody wins")
	Game.scores[BOT].kills = 1
	_ok(Game.top_player() == BOT, "FFA: the first kill leads")
