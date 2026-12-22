class_name Keybinds
extends RefCounted
## Key and mouse bindings (#106): defaults, saved codes, rebinding, labels. Static helpers on the Game
## autoload `g`; Game keeps the wrappers under the old names.


## #553: which actions are live in which mode. Two live actions in one mode may not share a default key or
## pad button, unless the pair is in SHARED_OK with a reason (tools/check_keybind_modes). Keys: "a+b", sorted.
const COMMON := ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint", "crouch", "grapple",
	"fire", "zoom", "reload", "switch_weapon", "weapon_1", "weapon_2", "melee", "grenade",
	"throw_knife", "chat", "scoreboard", "toggle_mouse"]
## #615: one press fires streak slot 0, 1 or 2 (index = slot), next to the arrows + use_streak.
const STREAK_ACTIONS := ["streak_1", "streak_2", "streak_3"]
const MODE_ACTIONS := {
	"match": COMMON + STREAK_ACTIONS + ["interact", "use_streak", "save_clip"],
	"trials": COMMON + ["trials_restart", "trials_next_line"], # no kills, so no streaks or killcam
	"style": COMMON + STREAK_ACTIONS + ["use_streak", "save_clip", "style_restart"], # no plant / defuse
}
const SHARED_OK := {
	"interact+reload": "pad X: tap reloads, hold plants / defuses",
	"save_clip+switch_weapon": "pad Y: save_clip only while dead (killcam), when there is no weapon to switch",
	"reload+trials_restart": "Trials: no targets, reload does nothing useful on a run",
	"scoreboard+trials_restart": "Trials: solo, the board shows nothing useful on a run",
}


## Pairs of live actions in `mode` that share a binding and are not in SHARED_OK, as "a+b (code)".
## `pad` picks the pad buttons, else the keys and mouse buttons.
static func clashes(g: GameState, mode: String, pad: bool) -> PackedStringArray:
	var by_code := {}
	for a in MODE_ACTIONS.get(mode, []):
		if not InputMap.has_action(a):
			continue
		for ev in InputMap.action_get_events(a):
			if PadInput.is_pad(ev) != pad:
				continue
			var code := PadInput.event_code(ev) if pad else event_code(g, ev)
			if code == "":
				continue
			if not by_code.has(code):
				by_code[code] = []
			if not (a in by_code[code]):
				by_code[code].append(a)
	var out: PackedStringArray = []
	for code in by_code:
		var acts: Array = by_code[code]
		acts.sort()
		for i in acts.size():
			for j in range(i + 1, acts.size()):
				var pair := "%s+%s" % [acts[i], acts[j]]
				if not SHARED_OK.has(pair):
					out.append("%s (%s)" % [pair, code])
	return out


## Default bindings for every action, then the saved overrides on top.
static func bind_inputs(g: GameState) -> void:
	key(g, "move_forward", KEY_W)
	key(g, "move_back", KEY_S)
	key(g, "move_left", KEY_A)
	key(g, "move_right", KEY_D)
	key(g, "jump", KEY_SPACE)
	key(g, "reload", KEY_R)
	key(g, "switch_weapon", KEY_Q)
	key(g, "weapon_1", KEY_1)
	key(g, "weapon_2", KEY_2)
	key(g, "streak_1", KEY_3) # #615: next to the two guns, so WASD and the mouse keep your hands
	key(g, "streak_2", KEY_4)
	key(g, "streak_3", KEY_5)
	key(g, "use_streak", KEY_ENTER) # not ui_accept: that one includes Space (jump)
	key(g, "use_streak", KEY_KP_ENTER)
	mouse(g, "fire", MOUSE_BUTTON_LEFT)
	mouse(g, "zoom", MOUSE_BUTTON_RIGHT)
	key(g, "toggle_mouse", KEY_ESCAPE)
	key(g, "chat", KEY_T)
	key(g, "trials_restart", KEY_R) # Trials only; reload does nothing useful on a run
	key(g, "style_restart", KEY_BACKSPACE) # #553: the Style Trial shoots, so R stays reload there (hold)
	key(g, "trials_next_line", KEY_N) # was a hard-coded T, which is chat (playtest)
	key(g, "save_clip", KEY_K) # #427: keep the final killcam (during it and for a while after)
	key(g, "grenade", KEY_G)
	key(g, "throw_knife", KEY_F)
	key(g, "melee", KEY_E)
	key(g, "sprint", KEY_SHIFT)
	key(g, "crouch", KEY_CTRL)
	key(g, "crouch", KEY_C)
	key(g, "grapple", KEY_V)
	key(g, "interact", KEY_X) # #161 Defuse: hold to plant or defuse (E is melee, F the knife)
	mouse(g, "grapple", MOUSE_BUTTON_XBUTTON1) # the thumb button: grapple without leaving WASD
	for a in g._saved_keys:
		if not InputMap.has_action(a):
			continue # an action that is gone (weapon_3) or a pad code: PadInput.bind reads those
		var code := str(g._saved_keys[a])
		var ev := event_from_code(g, code)
		if ev != null or code == "": # "": a swap left it without a key, and that has to survive a restart
			PadInput.erase_keys(a) # #430: the pad button of the action stays
		if ev != null:
			InputMap.action_add_event(a, ev)
	_yield_streak_keys(g)
	PadInput.bind(g)


## #615: 3, 4 and 5 were free before the streak keys, so a player may have put something else there. That
## choice wins: the streak key then starts without a key instead of sharing one.
static func _yield_streak_keys(g: GameState) -> void:
	for a in STREAK_ACTIONS:
		if g._saved_keys.has(a):
			continue
		var code := first_code(g, a)
		for pair in g.REBIND_ACTIONS:
			if pair[0] != a and str(g._saved_keys.get(pair[0], "")) == code:
				PadInput.erase_keys(a)


## #615: the streak slot this press fires, or -1. A held key repeats as echo and does not count.
static func streak_slot(event: InputEvent) -> int:
	for i in STREAK_ACTIONS.size():
		if event.is_action_pressed(STREAK_ACTIONS[i]):
			return i
	return -1


## Short save code for a key or mouse event ("k:87", "m:1").
static func event_code(g: GameState, ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		return "k:%d" % (k.physical_keycode if k.physical_keycode != 0 else k.keycode)
	if ev is InputEventMouseButton:
		return "m:%d" % (ev as InputEventMouseButton).button_index
	return ""


## Input event back from a save code; null when the code is unknown.
static func event_from_code(g: GameState, code: String) -> InputEvent:
	var parts := code.split(":")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return null
	if parts[0] == "k":
		var k := InputEventKey.new()
		k.physical_keycode = int(parts[1]) as Key
		return k
	if parts[0] == "m":
		var m := InputEventMouseButton.new()
		m.button_index = int(parts[1]) as MouseButton
		return m
	return null


## Shown on the rebind buttons, e.g. "W" or "Mouse 1 / C".
static func binding_text(g: GameState, action: String) -> String:
	var out: PackedStringArray = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k := ev as InputEventKey
			var code := k.physical_keycode if k.physical_keycode != 0 else k.keycode
			var shown := code if g.display_headless() else DisplayServer.keyboard_get_keycode_from_physical(code)
			out.append(OS.get_keycode_string(shown))
		elif ev is InputEventMouseButton:
			var b := (ev as InputEventMouseButton).button_index
			out.append({MOUSE_BUTTON_LEFT: "Mouse L", MOUSE_BUTTON_RIGHT: "Mouse R", MOUSE_BUTTON_MIDDLE: "Mouse M", MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5"}.get(b, "Mouse %d" % b))
	return " / ".join(out) if not out.is_empty() else "—"


## One key or mouse button per action. If another rebindable action already uses it, that action
## gets this one's old binding (swap). Returns the swapped action's label, or "".
static func rebind(g: GameState, action: String, ev: InputEvent) -> String:
	var code := event_code(g, ev)
	if code == "" or not InputMap.has_action(action):
		return ""
	var old: Array[InputEvent] = []
	for e in InputMap.action_get_events(action):
		if not PadInput.is_pad(e):
			old.append(e)
	var swapped := ""
	for pair in g.REBIND_ACTIONS:
		var other: String = pair[0]
		if other == action:
			continue
		for oe in InputMap.action_get_events(other):
			if event_code(g, oe) == code:
				InputMap.action_erase_event(other, oe)
				if not old.is_empty():
					InputMap.action_add_event(other, old[0])
				g._saved_keys[other] = first_code(g, other)
				swapped = pair[1]
	PadInput.erase_keys(action)
	InputMap.action_add_event(action, event_from_code(g, code))
	g._saved_keys[action] = code
	g.save_settings()
	return swapped


## Save code of the first event bound to `action`.
static func first_code(g: GameState, action: String) -> String:
	for ev in InputMap.action_get_events(action):
		if not PadInput.is_pad(ev): # #430: the pad button has its own save code (PadInput)
			return event_code(g, ev)
	return ""


## Drops every override and restores the defaults.
static func reset_bindings(g: GameState) -> void:
	g._saved_keys.clear()
	for pair in g.REBIND_ACTIONS:
		InputMap.action_erase_events(pair[0])
	bind_inputs(g)
	g.save_settings()


## Adds a key event to `action` unless it is already bound.
static func key(g: GameState, action: String, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if has_key(g, action, keycode):
		return
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action, event)


## Adds a mouse button to `action` unless it is already bound.
static func mouse(g: GameState, action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if has_mouse(g, action, button):
		return
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


## True when `action` already has `keycode`.
static func has_key(g: GameState, action: String, keycode: Key) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and event.physical_keycode == keycode:
			return true
	return false


## True when `action` already has `button`.
static func has_mouse(g: GameState, action: String, button: MouseButton) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton and event.button_index == button:
			return true
	return false
