extends "res://tools/_check_base.gd"
## #628: the empty gun. The last round has its own sound, exactly once; every pull on an empty gun is one
## click, during the automatic reload too, and a held trigger is one pull. Silent while you melee, switch,
## ride a streak, are dead or in a menu. Every gun is covered, a kit's own `dry` file wins, bots make none
## of these sounds, and rate and reload stay the gun's own.
##   godot --headless res://tools/check_dry_fire.tscn

var _me: Player
var _w: Weapon


func _ready() -> void:
	_covered()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.last_bots = 1
	Game.bot_count = 1
	menu.set_match_choice(&"townhouses", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	for i in 200:
		await get_tree().create_timer(0.05).timeout
		_me = Game.player_for_peer(multiplayer.get_unique_id())
		if _me != null and _me.weapon != null and not Game.play_locked():
			break
	Game.pause_open = false # headless has no mouse to capture, so the game thinks we are in the menu
	_ok(_me != null and _me.weapon != null and not _me.weapon.trigger_locked(), "a local pawn that may shoot")
	if fails == 0:
		_w = _me.weapon
		_ok(_w.empty_sfx.bus == &"SFX", "the gun's own sounds are on the SFX bus")
		for p in Game.players():
			p.set_physics_process(false)
			p.process_mode = PROCESS_MODE_DISABLED if p.is_bot else PROCESS_MODE_INHERIT # nobody shoots us
		for d in Weapon.LOADOUT:
			if not d.melee:
				await _empty_out(d)
		await _held()
		await _silent()
		_bot()
	print("DRY FIRE CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	finish()


func _covered() -> void:
	for d: WeaponDef in Weapon.LOADOUT:
		if d.melee:
			continue
		var kit := WeaponKit.sound(d.id, &"dry")
		_ok(DryFire.last_sound(d) != null and DryFire.dry_sound(d) != null and (kit == null or DryFire.dry_sound(d) == kit),
			"%s: a last round and a dry click (%s)" % [d.id, DryFire.family(d)])
		_ok(DryFire.FAMILY.has(d.id), "%s is in the list, not a guess by its reload" % d.id)
		_ok(DryFire.low_rounds(d) < d.mag_size / 2, "%s ticks for the last %d of %d" % [d.id, DryFire.low_rounds(d), d.mag_size])
	var odd := WeaponDef.new()
	odd.id = &"new_gun"
	odd.reload_style = &"shells"
	odd.mag_size = 1
	_ok(DryFire.family(odd) == &"shotgun", "an unknown gun goes by how it reloads")
	_ok(DryFire.last_sound(odd) == null and DryFire.low_rounds(odd) == 0, "a one-round gun stays quiet: only the click")
	WeaponKit._sounds[&"new_gun"] = {&"dry": DryFire.LOW}
	_ok(DryFire.dry_sound(odd) == DryFire.LOW, "a kit's own dry sound wins")
	WeaponKit._sounds.erase(&"new_gun")


## Shoots a magazine empty with the trigger, then pulls three more times during the reload.
func _empty_out(d: WeaponDef) -> void:
	_w.set_slots([d.id])
	_w.empty_sfx.played.clear()
	var shots := 0
	for i in d.mag_size:
		_w._cooldown = 0.0
		await _frame()
		var was := _w.ammo
		_press(true)
		shots += was - _w.ammo
		_press(false)
	_ok(shots == d.mag_size and _w.ammo == 0 and _w.is_reloading(), "%s: %d rounds, and it reloads by itself" % [d.id, shots])
	_ok(is_equal_approx(_w._reload_left, d.reload_time), "%s: the reload takes its own time" % d.id)
	_ok(_count(DryFire.last_sound(d)) == 1, "%s: the last round sounds once" % d.id)
	_ok(_count(DryFire.LOW) == maxi(DryFire.low_rounds(d), 0), "%s: %d low ticks" % [d.id, _count(DryFire.LOW)])
	_ok(_count(DryFire.dry_sound(d)) == 0, "%s: no click while there were rounds" % d.id)
	for i in 3:
		await _frame()
		_press(true)
		_press(false)
	_ok(_count(DryFire.dry_sound(d)) == 3, "%s: three pulls while it reloads, three clicks" % d.id)
	_ok(_count(DryFire.last_sound(d)) == 1 and _w.ammo == 0, "%s: and nothing else" % d.id)


## An SMG with the trigger held through the last round and into the reload.
func _held() -> void:
	_w.set_slots([&"smg"])
	_w.ammo = 2
	_w.empty_sfx.played.clear()
	await _frame()
	_press(true)
	for i in 30:
		_w._cooldown = 0.0
		await _frame()
		_w.act_on_input()
	_ok(_w.ammo == 0 and _count(DryFire.last_sound(_w.def)) == 1, "held trigger: the last round, once")
	_ok(_count(DryFire.dry_sound(_w.def)) == 0, "held trigger: no click, however long you hold it")
	# The reload is broken off (a melee does that) with the trigger still down: it starts again, silently.
	_w._cancel_reload()
	await _frame()
	_w.act_on_input()
	_ok(_w.is_reloading() and _count(DryFire.dry_sound(_w.def)) == 0, "it reloads again without a click")
	_press(false)


func _silent() -> void:
	await _quiet("a melee", func() -> void: _w._melee_left = 0.2, func() -> void: _w._melee_left = 0.0)
	await _quiet("a knife throw", func() -> void: _w._throw_left = 0.2, func() -> void: _w._throw_left = 0.0)
	await _quiet("death", func() -> void: _me.is_dead = true, func() -> void: _me.is_dead = false)
	await _quiet("the pause menu", func() -> void: Game.pause_open = true, func() -> void: Game.pause_open = false)
	await _quiet("the chat", func() -> void: Game.chat_open = true, func() -> void: Game.chat_open = false)
	await _quiet("LOS", func() -> void: Game.los_view = true, func() -> void: Game.los_view = false)
	await _quiet("the RC-XD", func() -> void: Game.rc_view = true, func() -> void: Game.rc_view = false)
	for key in [&"melee", &"switch_weapon", &"weapon_2"]:
		_w.set_slots([&"pistol", &"smg"])
		_w._melee_cd = 0.0
		await _quiet("%s in the same frame" % key, func() -> void: Input.action_press(key), func() -> void: Input.action_release(key))
	_w._melee_left = 0.0
	_w.set_slots([&"shank"])
	await _quiet("the shank", func() -> void: pass, func() -> void: pass)
	_w._melee_left = 0.0
	_w.set_slots([&"smg"])
	_w.ammo = 0
	_w.empty_sfx.played.clear()
	await _frame()
	_press(true)
	_press(false)
	_ok(_count(DryFire.dry_sound(_w.def)) == 1, "and after all that an empty gun still clicks")


func _quiet(what: String, on: Callable, off: Callable) -> void:
	_w.ammo = 0
	_w.empty_sfx.played.clear()
	await _frame()
	on.call()
	_press(true)
	_press(false)
	off.call()
	_ok(_w.empty_sfx.played.is_empty(), "no click during %s" % what)


func _bot() -> void:
	var bot: Player = Game.players().filter(func(p: Player) -> bool: return p.is_bot)[0]
	bot.weapon.empty_sfx.played.clear()
	bot.weapon._reload_left = 0.0
	bot.weapon.ammo = 2
	for i in 2:
		bot.weapon._cooldown = 0.0
		bot.weapon.bot_try_fire()
	_ok(bot.weapon.ammo == 0 and bot.weapon.is_reloading(), "a bot still reloads by itself")
	_ok(bot.weapon.empty_sfx.played.is_empty(), "and you do not hear its empty gun")


func _press(down: bool) -> void:
	if down:
		Input.action_press("fire")
		_w.act_on_input()
	else:
		Input.action_release("fire")


func _frame() -> void:
	await get_tree().process_frame


func _count(s: AudioStream) -> int:
	return _w.empty_sfx.played.filter(func(v: Array) -> bool: return v[0] == s).size()
