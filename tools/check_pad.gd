extends Node
## #430: controller-ondersteuning, headless.
## - Standaardbindingen: elke actie in PadInput.DEFAULTS heeft zijn pad-event naast de toetsen; A/B doen
##   ook ui_accept / ui_cancel (de menuhint "Enter / A", "Esc / B" klopt nu).
## - Echte joypad-events via Input.parse_input_event: welke acties ze geven, de trigger-drempel, de
##   linkerstick analoog met deadzone, en dat de linkerstick de streak-keuze in de HUD niet verschuift.
## - look_step: deadzone, curve, snelheid, richting. Een gescripte offline match: de rechterstick draait de
##   eigen pawn, niet in pauze; Invert Y keert om. L3 houdt sprint vast tot de stick los is. Back = scorebord.
## - Herbinden: een pad-knop wisselt met de actie die hem had, de toets blijft; een toets herbinden laat de
##   pad-knop staan; opslaan en teruglezen; reset. Prompts: de toets, of de pad-knop zodra een pad speelt.
## Bewaart en herstelt user://settings.cfg.
##   godot --headless --path . res://tools/check_pad.tscn   → "PAD CHECK: OK"
const CFG := "user://settings.cfg"
var fails := 0
var checks := 0
var _cfg_backup: PackedByteArray = []
var _had_cfg := false


func _ok(c: bool, msg: String) -> void:
	checks += 1
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	_had_cfg = FileAccess.file_exists(CFG)
	if _had_cfg:
		_cfg_backup = FileAccess.get_file_as_bytes(CFG)
	Game.reset_bindings()
	add_child(PadInput.new())
	_defaults()
	await _events()
	_look_math()
	_rebind()
	await _match()
	Game.reset_bindings()
	if _had_cfg:
		var f := FileAccess.open(CFG, FileAccess.WRITE)
		f.store_buffer(_cfg_backup)
		f.close()
	else:
		DirAccess.remove_absolute(CFG)
	print("PAD CHECK: %s (%d checks, %d failures)" % ["OK" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _defaults() -> void:
	var missing: PackedStringArray = []
	for a in PadInput.DEFAULTS:
		if PadInput.first_pad_code(a) == "" or not InputMap.has_action(a):
			missing.append(a)
	_ok(missing.is_empty(), "elke actie in DEFAULTS heeft een pad-binding (%s)" % ", ".join(missing))
	_ok(Game.binding_text("jump") == "Space" and PadInput.pad_text("jump") == "A", "jump: Space en A")
	_ok(PadInput.pad_text("fire") == "RT" and PadInput.pad_text("zoom") == "LT", "fire RT, aim LT")
	_ok(PadInput.full_text(Game, "crouch").ends_with("·  B"), "Settings toont toets én pad-knop (%s)" % PadInput.full_text(Game, "crouch"))
	_ok(PadInput.first_pad_code("ui_accept") == "jb:0" and PadInput.first_pad_code("ui_cancel") == "jb:1", "A = ui_accept, B = ui_cancel")
	var unbound: PackedStringArray = []
	for pair in Game.REBIND_ACTIONS:
		if PadInput.pad_text(pair[0]) == "" and not str(pair[0]).begins_with("weapon_") and not str(pair[0]).begins_with("streak_") and pair[0] != "chat":
			unbound.append(pair[0])
	_ok(unbound.is_empty(), "alles behalve chat, wapen 1-2 en streak 1-3 heeft een pad-knop (%s)" % ", ".join(unbound))


func _press(button: JoyButton, on: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = button
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _axis(axis: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = axis
	e.axis_value = v
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _events() -> void:
	PadInput.active = false
	_press(JOY_BUTTON_A, true)
	_ok(Input.is_action_pressed("jump") and Input.is_action_pressed("ui_accept"), "A geeft jump (en ui_accept)")
	_ok(PadInput.active, "een pad-knop zet de prompts op pad")
	_press(JOY_BUTTON_A, false)
	_ok(not Input.is_action_pressed("jump"), "A los: geen jump meer")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.3)
	_ok(not Input.is_action_pressed("fire"), "RT een beetje ingedrukt vuurt nog niet")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	_ok(Input.is_action_pressed("fire"), "RT ver ingedrukt vuurt")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(JOY_AXIS_LEFT_Y, -0.1)
	_ok(Input.get_vector("move_left", "move_right", "move_forward", "move_back") == Vector2.ZERO, "linkerstick binnen de deadzone: stilstaan")
	_axis(JOY_AXIS_LEFT_Y, -0.6)
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_ok(v.y < -0.3 and v.y > -0.8 and absf(v.x) < 0.01, "linkerstick half naar voren: analoog vooruit (%.2f)" % v.y)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_press(JOY_BUTTON_BACK, true)
	_ok(Input.is_action_pressed("scoreboard"), "Back houdt het scorebord open")
	_press(JOY_BUTTON_BACK, false)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_W
	k.pressed = true
	Input.parse_input_event(k)
	Input.flush_buffered_events()
	k = k.duplicate()
	k.pressed = false
	Input.parse_input_event(k)
	Input.flush_buffered_events()
	await get_tree().process_frame
	_ok(not PadInput.active, "een toets zet de prompts terug op toetsen")


func _look_math() -> void:
	var dt := 1.0 / 60.0
	_ok(PadInput.look_step(Vector2.ZERO, dt, 1.0) == Vector2.ZERO, "stick in rust: niet draaien")
	var full := PadInput.look_step(Vector2(1, 0), dt, 1.0)
	_ok(is_equal_approx(full.x, -PadInput.LOOK_SPEED * dt) and full.y == 0.0, "rechts volle uitslag: draait rechts op LOOK_SPEED")
	var half := PadInput.look_step(Vector2(0.5, 0), dt, 1.0)
	_ok(absf(half.x) < absf(full.x) * 0.3, "half: veel minder dan de helft (curve voor fijn mikken)")
	var up := PadInput.look_step(Vector2(0, -1), dt, 1.0)
	_ok(up.y > 0.0 and is_equal_approx(up.y, PadInput.LOOK_SPEED * PadInput.LOOK_PITCH_SCALE * dt), "omhoog kijkt omhoog, verticaal trager")
	_ok(is_equal_approx(PadInput.look_step(Vector2(1, 0), dt, 2.0).x, full.x * 2.0), "gevoeligheid schaalt lineair")


func _rebind() -> void:
	Game.reset_bindings()
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_B
	b.pressed = true
	var swapped := PadInput.rebind(Game, "jump", b)
	_ok(swapped == "Crouch / slide", "B op jump wisselt met crouch (%s)" % swapped)
	_ok(PadInput.pad_text("jump") == "B" and PadInput.pad_text("crouch") == "A", "jump B, crouch A")
	_ok(Game.binding_text("jump") == "Space", "de toets van jump blijft Space")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_J
	Game.rebind("jump", k)
	_ok(Game.binding_text("jump") == "J" and PadInput.pad_text("jump") == "B", "toets herbinden laat de pad-knop staan")
	var rt := InputEventJoypadMotion.new()
	rt.axis = JOY_AXIS_TRIGGER_RIGHT
	rt.axis_value = 0.9
	_ok(PadInput.is_rebind_event(rt) and PadInput.is_rebind_event(b), "een trigger en een knop tellen als nieuwe binding")
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 1.0
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	_ok(not PadInput.is_rebind_event(stick) and not PadInput.is_rebind_event(start) and PadInput.is_cancel(start),
		"een stick telt niet; Start annuleert")
	Game.load_settings()
	Game._bind_inputs()
	_ok(PadInput.pad_text("jump") == "B" and PadInput.pad_text("crouch") == "A" and Game.binding_text("jump") == "J",
		"bewaard en teruggelezen")
	PadInput.active = true
	_ok(Game.prompt_text("jump") == "B", "prompt met pad: de knop")
	PadInput.active = false
	_ok(Game.prompt_text("jump") == "J", "prompt met toetsenbord: de toets")
	Game.reset_bindings()
	_ok(PadInput.pad_text("jump") == "A" and Game.binding_text("jump") == "Space", "reset zet toets en pad terug")


func _match() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(0.6).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.last_bots = 1
	Game.bot_count = 1
	menu.set_match_choice(&"townhouses", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	var me: Player = null
	for i in 200:
		await get_tree().create_timer(0.1).timeout
		me = Game.player_for_peer(multiplayer.get_unique_id())
		if me != null and me.weapon != null and not Game.play_locked() and Game._round_active:
			break
	if me == null:
		_ok(false, "er start een ronde")
		return
	if main.class_select != null and main.class_select.is_open():
		main.class_select.close_silently()
	Game.pause_open = false
	var yaw0 := me._yaw
	_axis(JOY_AXIS_RIGHT_X, 0.1)
	await _frames(10)
	_ok(is_equal_approx(me._yaw, yaw0), "rechterstick binnen de deadzone: geen draai")
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(10)
	_ok(me._yaw < yaw0 - 0.1 and is_equal_approx(me.rotation.y, me._yaw), "rechterstick rechts draait de pawn (%.2f → %.2f)" % [yaw0, me._yaw])
	Game.pause_open = true
	var yaw1 := me._yaw
	await _frames(10)
	_ok(is_equal_approx(me._yaw, yaw1), "in pauze draait de stick niet")
	Game.pause_open = false
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	var p0 := me._pitch
	_axis(JOY_AXIS_RIGHT_Y, -1.0)
	await _frames(5)
	_ok(me._pitch > p0, "stick omhoog kijkt omhoog")
	Game.invert_y = true
	var p1 := me._pitch
	await _frames(5)
	_ok(me._pitch < p1, "Invert Y keert de stick om")
	Game.invert_y = false
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	# The HUD: walking forward on the left stick must not flip the streak pick; the d-pad does.
	var hud = main.get("hud")
	if hud != null and hud.get("streaks") != null:
		var sel0: int = hud.streaks.sel
		_axis(JOY_AXIS_LEFT_Y, -1.0)
		await _frames(2)
		_axis(JOY_AXIS_LEFT_Y, 0.0)
		_axis(JOY_AXIS_LEFT_Y, 1.0)
		await _frames(2)
		_axis(JOY_AXIS_LEFT_Y, 0.0)
		_ok(hud.streaks.sel == sel0, "de linkerstick verschuift de streak-keuze niet")
	else:
		_ok(false, "HUD met streaks gevonden")
	# L3 latches sprint while the stick moves; letting go ends it.
	PadInput.sprint_latch = false
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	_press(JOY_BUTTON_LEFT_STICK, true)
	_press(JOY_BUTTON_LEFT_STICK, false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_ok(me._in_sprint, "L3 los en de stick naar voren: sprint blijft aan")
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_ok(not me._in_sprint and not PadInput.sprint_latch, "stick los: sprint uit")
	main.queue_free()
	await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
