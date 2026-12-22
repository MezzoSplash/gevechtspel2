extends "res://tools/_check_base.gd"
## #431: de kijkstand, zonder netwerk. De handshake-tekst, de plaatsen per soort en de launch-flags als
## losse functies; daarna de kijkstand zelf op de botmatch achter het menu (die heeft geen eigen pawn,
## net als een kijker): volgende/vorige speler, de drie camera's, de vrije camera vliegt, de combo van
## wie je volgt (en niet die van een ander), de kijkers-HUD, en terug naar het menu zet alles terug.
## De twee-processenkant (geen pawn op de server, geen bot minder, de plaatsen) is tools/net_spectate.sh.
## Op de oude code faalt dit: daar is geen Spectator.

var _main: Node


func _ready() -> void:
	_units()
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(_main)
	for i in 100:
		await get_tree().create_timer(0.1).timeout
		if Game.players().size() >= 2:
			break
	await _watch()
	_done()


func _units() -> void:
	var v := Game.NET_VERSION
	_ok(Spectator.auth_token(false) == v and Spectator.auth_token(true) == v + "|spectate", "handshake: version, plus |spectate to watch")
	var a := Spectator.parse_auth(v + "|spectate")
	_ok(a.v == v and bool(a.watch), "parse_auth reads a spectator")
	a = Spectator.parse_auth(v)
	_ok(a.v == v and not bool(a.watch), "parse_auth reads a player")
	_ok(Spectator.parse_auth("0.5.1").v == "0.5.1", "an old version stays an old version (refused as before)")
	_ok(Spectator.refuse_reason(true, 10, 1, 2) == "", "a spectator gets in while slots are free, even on a full server")
	_ok(Spectator.refuse_reason(true, 0, 2, 2).begins_with("spectator slots full"), "a third spectator with two slots is refused")
	_ok(Spectator.refuse_reason(true, 0, 0, 0) != "", "--spectators 0: nobody may watch")
	_ok(Spectator.refuse_reason(false, 9, 2, 2) == "", "spectators do not take player places")
	_ok(Spectator.refuse_reason(false, Spectator.PLAYERS_MAX, 0, 2).begins_with("server full"), "the eleventh player is refused, like the old ENet limit")
	var s := Spectator.new()
	s.watchers = {5: 0, 9: 3}
	var c := s.counts([2, 5, 7, 9, 11], 11)
	_ok(c == Vector2i(2, 2), "counts: two players, two spectators, the new peer not counted (%s)" % c)
	s.free()
	var args := LaunchArgs.parse(PackedStringArray(["--connect", "1.2.3.4:7000", "--spectate"]))
	_ok(bool(args.spectate) and str(args.connect) == "1.2.3.4" and int(args.port) == 7000, "--spectate with --connect")
	args = LaunchArgs.parse(PackedStringArray(["--server", "--spectators", "4"]))
	_ok(int(args.spectators) == 4 and not bool(args.spectate), "--spectators 4")
	_ok(int(LaunchArgs.parse(PackedStringArray([])).spectators) == -1, "no flag keeps the default (%d slots)" % Spectator.SLOTS_DEFAULT)


func _watch() -> void:
	var spec := Spectator.of(_main)
	_ok(spec != null, "Main has its Spectate node")
	if spec == null:
		return
	_ok(Game.players().size() >= 2, "the menu's bot match runs (%d pawns)" % Game.players().size())
	var hud := _main.get_node("CanvasLayer/Hud") as Hud
	var hp := hud.get_node("HpCorner") as CanvasItem
	var class_btn := _main.get_node("CanvasLayer/Pause/Center/Buttons/ClassButton") as CanvasItem
	spec.begin()
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(spec.active and spec.cam.current, "watching: our camera is the view")
	_ok(not _main.menu.visible and hud.visible, "the menu is gone, the HUD is up")
	_ok(not hp.visible and not hud.overlay.visible, "no HP corner and no crosshair for a spectator")
	_ok(not class_btn.visible, "the pause menu has no Change class")
	var first := spec.target
	_ok(first != null and not first.is_dead, "following a living player")
	var text := hud.get_node_or_null("SpectateText") as SpectateText
	_ok(text != null and first != null and text.who.text == first.display_name, "the name of who you watch, and nothing else (%s)" % (text.who.text if text else "none"))
	if text:
		await _hint_keys(text)
	# Derde persoon: de camera hangt achter de speler en kijkt langs hem.
	await get_tree().create_timer(0.6).timeout
	var t := spec.target
	if t:
		var d := spec.cam.global_position.distance_to(t.global_position + Vector3(0, 1.55, 0))
		_ok(d < 6.0, "3rd person: the camera is behind the player (%.1f m)" % d)
	# Volgende en vorige.
	var before := spec.target
	spec._unhandled_input(_action("fire"))
	var after := spec.target
	_ok(after != null and after != before, "Fire: the next player")
	spec._unhandled_input(_action("zoom"))
	_ok(spec.target == before or (before != null and before.is_dead), "Aim: back to the previous one")
	# Eerste persoon: in het oog, met zijn kijkrichting.
	spec._unhandled_input(_action("reload"))
	_ok(spec.view == Spectator.View.FIRST, "Reload: 1st person")
	await get_tree().process_frame
	await get_tree().process_frame
	t = spec.target
	if t:
		var want := Spectator.first_person_xform(t)
		_ok(spec.cam.global_position.distance_to(want.origin) < 0.6, "1st person: the camera sits at the eye (%.2f m off)" % spec.cam.global_position.distance_to(want.origin))
		var fwd := -spec.cam.global_transform.basis.z
		var yaw_fwd := Basis(Vector3.UP, t.rotation.y) * Vector3.FORWARD
		_ok(Vector2(fwd.x, fwd.z).normalized().dot(Vector2(yaw_fwd.x, yaw_fwd.z)) > 0.8, "1st person: looking where the player looks")
	# Vrije camera: vliegt met de looptoetsen, Jump gaat omhoog.
	spec._unhandled_input(_action("reload"))
	_ok(spec.view == Spectator.View.FREE, "Reload again: free camera")
	await get_tree().process_frame
	var p0 := spec.cam.global_position
	Input.action_press("move_forward")
	Input.action_press("jump")
	await get_tree().create_timer(0.6).timeout
	Input.action_release("move_forward")
	Input.action_release("jump")
	var moved := spec.cam.global_position - p0
	_ok(moved.length() > 3.0, "free camera flies (%.1f m in 0.6 s)" % moved.length())
	_ok(moved.y > 1.5, "Jump goes up (%.1f m)" % moved.y)
	_ok(text.who.text == "" and text.hint.visible and text.hint.text.begins_with(Game.prompt_key("jump")), "free camera: no name, its own keys (%s)" % text.hint.text)
	spec._unhandled_input(_action("reload"))
	_ok(spec.view == Spectator.View.THIRD, "and round to 3rd person")
	# Combo van wie je volgt, niet van een ander.
	t = spec.target
	if hud.combo_meter:
		hud.combo_meter.reset()
	var other := -999
	for p in Game.players():
		if p != t:
			other = p.peer_id
			break
	var meter_before := hud.combo_meter
	spec.watched_combo(other, [300, 2.0, 2.0, "SLIDE + WALLRUN", "build", 0])
	_ok(hud.combo_meter == meter_before and (meter_before == null or not meter_before.visible), "another player's combo is not shown")
	if t:
		spec.watched_combo(t.peer_id, [300, 2.0, 2.0, "SLIDE + WALLRUN", "build", 0])
		await get_tree().process_frame
		_ok(hud.combo_meter != null and hud.combo_meter.visible, "the followed player's combo shows")
	# Terug naar het menu: alles terug.
	MainSessions.leave_to_menu(_main)
	await get_tree().process_frame
	_ok(not spec.active and not spec.cam.current, "leave: no longer watching")
	_ok(hp.visible and (hud.get_node_or_null("SpectateText") == null or hud.get_node("SpectateText").is_queued_for_deletion()),
		"leave: the HP corner is back and the name is gone")
	_ok(class_btn.visible, "leave: Change class is back")


## #596: the hint names the keys you really have, for a few seconds, and again after a change of camera.
func _hint_keys(text: SpectateText) -> void:
	_ok(text.hint.visible and text.hint.text.begins_with(Game.prompt_key("fire")), "the hint names your keys (%s)" % text.hint.text)
	var old := InputMap.action_get_events("fire")
	InputMap.action_erase_events("fire")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_U
	InputMap.action_add_event("fire", key)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(text.hint.text.begins_with("U "), "rebound: the new key (%s)" % text.hint.text)
	InputMap.action_erase_events("fire")
	for e in old:
		InputMap.action_add_event("fire", e)
	var mouse := text.hint.text
	PadInput.active = true
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(text.hint.text.begins_with(Game.prompt_key("fire")) and text.hint.text != mouse, "on a controller: its buttons (%s)" % text.hint.text)
	PadInput.active = false
	# Wait for the hint itself: two fast frames are shorter than the time that is left.
	text._t = 0.01
	var until := Time.get_ticks_msec() + 3000
	while text.hint.visible and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	_ok(not text.hint.visible and text.who.visible, "after a few seconds only the name is left")


func _action(a: String) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = true
	return e


func _done() -> void:
	print("SPECTATE CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)
