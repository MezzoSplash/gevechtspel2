extends "res://tools/_check_base.gd"
## #553 headless: acties die in dezelfde modus live zijn delen nooit een standaardtoets of padknop, behalve
## de paren in Keybinds.SHARED_OK (met reden). Op de oude bindingen faalt dit: in de style-trial zaten
## reload en de herstart allebei op R. Plus: elk SHARED_OK-paar deelt echt iets (geen dode uitzonderingen),
## en style_restart staat in Settings > Controls.
##   godot --headless --path . res://tools/check_keybind_modes.tscn   → exit 0
## Bewaart en herstelt user://settings.cfg.

const CFG := "user://settings.cfg"
var _backup := PackedByteArray()
var _had := false


func _ready() -> void:
	_had = FileAccess.file_exists(CFG)
	if _had:
		_backup = FileAccess.get_file_as_bytes(CFG)
	Game.reset_bindings()
	for mode in Keybinds.MODE_ACTIONS:
		for a in Keybinds.MODE_ACTIONS[mode]:
			_ok(InputMap.has_action(a), "%s: actie %s bestaat" % [mode, a])
		for pad in [false, true]:
			var c := Keybinds.clashes(Game, mode, pad)
			_ok(c.is_empty(), "%s, %s: geen dubbele bindingen %s" % [mode, "pad" if pad else "toetsen", c])
	_shared_ok_used()
	_old_bindings_fail()
	var listed := false
	for pair in Game.REBIND_ACTIONS:
		listed = listed or pair[0] == "style_restart"
	_ok(listed, "style_restart is herbindbaar in Settings > Controls")
	_ok(Keybinds.binding_text(Game, "style_restart") != "R" and PadInput.first_pad_code("style_restart") != PadInput.first_pad_code("scoreboard"),
		"style_restart zit niet op R of op de scorebordknop (%s / %s)" % [Keybinds.binding_text(Game, "style_restart"), PadInput.first_pad_code("style_restart")])
	Game.reset_bindings()
	if _had:
		var f := FileAccess.open(CFG, FileAccess.WRITE)
		f.store_buffer(_backup)
		f.close()
	print("KEYBIND MODES CHECK: %s" % ["OK" if fails == 0 else "FAIL"])
	finish()


## Elke uitzondering moet nog over een echt gedeelde binding gaan.
func _shared_ok_used() -> void:
	for pair in Keybinds.SHARED_OK:
		var ab := String(pair).split("+")
		var shared := false
		for ea in InputMap.action_get_events(ab[0]):
			for eb in InputMap.action_get_events(ab[1]):
				shared = shared or _code(ea) == _code(eb)
		_ok(shared, "SHARED_OK %s deelt echt een binding" % pair)


func _code(ev: InputEvent) -> String:
	return PadInput.event_code(ev) if PadInput.is_pad(ev) else Keybinds.event_code(Game, ev)


## Terug naar de 0.8.0-situatie: de check moet ze vinden.
func _old_bindings_fail() -> void:
	var r := InputEventKey.new()
	r.physical_keycode = KEY_R
	InputMap.action_add_event("style_restart", r)
	var c := Keybinds.clashes(Game, "style", false)
	_ok(not c.is_empty() and c[0].begins_with("reload+style_restart"), "R op reload en herstart in de style-trial wordt gevonden (%s)" % [c])
	InputMap.action_erase_event("style_restart", r)
	var back := PadInput.event_from_code("jb:4")
	InputMap.action_add_event("style_restart", back)
	c = Keybinds.clashes(Game, "style", true)
	_ok(not c.is_empty() and c[0].begins_with("scoreboard+style_restart"), "Back op scorebord en herstart wordt gevonden (%s)" % [c])
	InputMap.action_erase_event("style_restart", back)
