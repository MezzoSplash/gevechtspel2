extends "res://tools/_check_base.gd"
## #615: 3, 4 and 5 fire streak slot 1, 2 and 3 in one press, through the real HUD and real key events.
## Not without the charge, on an empty slot, while chatting, paused or dead, and a held key fires once.
## In LOS only the LOS key (and Enter) calls the hands back; in the car no streak key does anything.
## Arrows + Enter and the d-pad work as before. Your own choice on 3, 4 or 5 in settings.cfg beats the
## new default, and an old weapon_3 / weapon_4 there is harmless.
##   godot --headless --path . res://tools/check_streak_keys.tscn   → exit 0
## Restores user://settings.cfg.

const CFG := "user://settings.cfg"
const ALL := 7 # UAV, RCXplodie and LOS
var hud: Hud
var p: Player
var used: Array = []


func _ready() -> void:
	var had := FileAccess.file_exists(CFG)
	var backup := FileAccess.get_file_as_bytes(CFG) if had else PackedByteArray()
	Game.mode = Game.MODE_FFA
	Game.reset_bindings()
	PadInput.active = false
	_floor()
	p = (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = 1
	p.name = "1"
	add_child(p)
	p.position = Vector3(0, 0.05, 0)
	hud = (load("res://scenes/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	add_child(PadInput.new()) # keeps `active`, as in main.gd
	Game.streak_used.connect(func(_id: int, slot: int) -> void: used.append(slot))
	await _frames(4)
	StreakSelect.set_local(Game, StreakDefs.default_ids())
	await _fire()
	await _refused()
	await _los_and_car()
	await _old_ways()
	await _saved_keys()
	Game.reset_bindings()
	if had:
		var f := FileAccess.open(CFG, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	print("STREAK KEYS CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	finish()


func _floor() -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	col.shape = box
	body.add_child(col)
	body.position = Vector3(0, -0.5, 0)
	add_child(body)


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _event(code: Key, down: bool, echo := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.unicode = code if down and code < 128 else 0
	e.pressed = down
	e.echo = echo
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_event(code, true)
	_event(code, false)
	await _frames(2)


func _button(b: JoyButton) -> void:
	for on in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = on
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await _frames(2)


## Hands `bits` to the player, with nothing out and nothing fired yet.
func _give(bits: int) -> void:
	RcXd.abort_all()
	LosHands.abort_all()
	await _frames(3)
	Game.streak_charges[1] = bits
	Streaks.push_streak(Game, 1)
	hud.streaks.sel = 0
	used.clear()


func _held() -> int:
	return int(Game.streak_charges.get(1, 0))


func _texts() -> Array:
	hud.streaks.refresh()
	return range(3).map(func(i: int) -> String: return (hud._streak_slots[i].get_node("Cost") as Label).text)


func _fire() -> void:
	print("-- one press per slot")
	await _give(ALL)
	_ok(_texts() == ["3", "4", "5"], "three ready slots show 3, 4 and 5 %s" % [_texts()])
	for i in 3:
		await _give(ALL)
		await _tap([KEY_3, KEY_4, KEY_5][i])
		_ok(used == [i] and _held() == ALL & ~StreakDefs.bit(StreakDefs.default_ids()[i]),
			"key %d fires slot %d without picking it first, the other two stay (%s)" % [i + 3, i + 1, used])
	await _give(Game.CHARGE_RADAR)
	_event(KEY_3, true)
	Game.streak_charges[1] = Game.CHARGE_RADAR # a new UAV while the key is still down
	for _i in 5:
		_event(KEY_3, true, true)
	_event(KEY_3, false)
	await _frames(2)
	_ok(used == [0] and _held() == Game.CHARGE_RADAR, "a held key fires once (%s)" % [used])


func _refused() -> void:
	print("-- presses that do nothing")
	await _give(Game.CHARGE_RADAR)
	await _tap(KEY_4)
	await _tap(KEY_5)
	_ok(used.is_empty() and _held() == Game.CHARGE_RADAR, "a slot you did not earn does nothing")
	StreakSelect.set_local(Game, [&"uav", &"rcxd"])
	await _give(ALL)
	await _tap(KEY_5)
	_ok(used.is_empty() and _held() == ALL, "an empty slot does nothing")
	StreakSelect.set_local(Game, StreakDefs.default_ids())
	await _give(ALL)
	hud._open_chat()
	await _frames(2)
	_event(KEY_3, true)
	_event(KEY_3, false)
	await _frames(2)
	_ok(used.is_empty() and Game.chat_open and hud.chat_input.text.ends_with("3"), "in chat a 3 is just a 3 (\"%s\")" % hud.chat_input.text)
	hud._close_chat(false)
	Game.pause_open = true
	await _tap(KEY_3)
	Game.pause_open = false
	_ok(used.is_empty() and _held() == ALL, "not while paused")
	p.is_dead = true
	await _tap(KEY_3)
	p.is_dead = false
	_ok(used.is_empty() and _held() == ALL, "not while dead, and the streak stays")


func _los_and_car() -> void:
	print("-- LOS and the car")
	for recall in [KEY_5, KEY_ENTER]:
		await _give(ALL)
		await _tap(KEY_5)
		_ok(LosHands.for_owner(1) != null and Game.los_view, "5 sends the hands out")
		await _tap(KEY_3)
		await _tap(KEY_4)
		_ok(LosHands.for_owner(1) != null and used == [2], "3 and 4 do nothing in LOS (%s)" % [used])
		await _tap(recall)
		_ok(LosHands.for_owner(1) == null and not Game.los_view, "%s calls the hands back" % OS.get_keycode_string(recall))
	await _give(ALL)
	await _tap(KEY_4)
	_ok(RcXd.for_owner(1) != null and Game.rc_view, "4 sends the car out")
	for k in [KEY_3, KEY_4, KEY_5]:
		await _tap(k)
	_ok(RcXd.for_owner(1) != null and used == [1], "no streak key does anything in the car (%s)" % [used])


func _old_ways() -> void:
	print("-- arrows + Enter and the controller")
	await _give(ALL)
	await _tap(KEY_DOWN)
	_ok(hud.streaks.sel == 1 and used.is_empty(), "down picks the second slot")
	await _tap(KEY_ENTER)
	_ok(used == [1], "Enter fires it (%s)" % [used])
	await _give(ALL)
	await _button(JOY_BUTTON_DPAD_UP)
	_ok(hud.streaks.sel == 2, "d-pad up picks the last slot")
	_ok(_texts() == ["", "", "D-PAD →"], "on the controller only the picked slot names its button %s" % [_texts()])
	await _button(JOY_BUTTON_DPAD_RIGHT)
	_ok(used == [2], "d-pad right fires it (%s)" % [used])
	PadInput.active = false


## A settings.cfg with these keys, read the way a start of the game does.
func _start_with(keys: Dictionary) -> void:
	Game.reset_bindings()
	Game._saved_keys = keys.duplicate()
	Game.save_settings()
	Game._saved_keys = {}
	Game.load_settings()
	Game._bind_inputs()


## The actions a key does, of those you can rebind.
func _on_key(code: Key) -> Array:
	return Game.REBIND_ACTIONS.map(func(pair: Array) -> String: return pair[0]).filter(
		func(a: String) -> bool: return Keybinds.has_key(Game, a, code))


func _saved_keys() -> void:
	print("-- your own keys")
	_start_with({"melee": "k:%d" % KEY_3, "grenade": "k:%d" % KEY_5})
	_ok([_on_key(KEY_3), _on_key(KEY_4), _on_key(KEY_5)] == [["melee"], ["streak_2"], ["grenade"]],
		"melee on 3 and grenade on 5 stay alone there, 4 is new (%s %s %s)" % [_on_key(KEY_3), _on_key(KEY_4), _on_key(KEY_5)])
	await _give(ALL)
	_ok(_texts() == ["ENTER", "4", ""], "a slot without its own key shows Enter once picked %s" % [_texts()])
	await _tap(KEY_3)
	_ok(used.is_empty() and _held() == ALL, "your 3 fires no streak")
	Game.rebind("streak_1", _key(KEY_4)) # from no key to one that streak_2 had
	_start_with(Game._saved_keys.duplicate())
	_ok(_on_key(KEY_4) == ["streak_1"], "a key taken over stays with one action after a restart %s" % [_on_key(KEY_4)])
	_start_with({"weapon_3": "k:%d" % KEY_H, "weapon_4": "k:%d" % KEY_3, "pad_weapon_3": "jb:11"})
	_ok([_on_key(KEY_3), _on_key(KEY_4), _on_key(KEY_5)] == [["streak_1"], ["streak_2"], ["streak_3"]] and not InputMap.has_action("weapon_3"),
		"an old weapon_3 / weapon_4 in settings.cfg changes nothing")
	Game.rebind("streak_2", _key(KEY_H))
	await _give(ALL)
	_ok(_texts() == ["3", "H", "5"], "a rebound streak key shows on its slot %s" % [_texts()])
	await _tap(KEY_H)
	_ok(used == [1], "and fires it (%s)" % [used])


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e
