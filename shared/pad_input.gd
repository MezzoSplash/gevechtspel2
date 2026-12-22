class_name PadInput
extends Node
## Controller support (#430): pad bindings next to the keys (rebindable, saved as "pad_<action>" in the
## keys section), stick look with a deadzone and a response curve, a sprint latch for the stick, and which
## device was used last so prompts can name the pad button. Static helpers; one instance in main.gd
## watches the input for `active` and the latch. Mouse look stays raw (player.gd); only the stick gets a curve.

const LOOK_DEADZONE := 0.15 # radial, on the right stick; Input.get_vector rescales what is left to 0..1
const LOOK_CURVE := 2.0 # tilt^curve: fine aim near the centre, fast turns at the edge
const LOOK_SPEED := 3.6 # rad/s at full tilt and sensitivity 1.0 (~206°/s)
const LOOK_PITCH_SCALE := 0.75 # vertical turns a bit slower than horizontal
const MOVE_DEADZONE := 0.2
const TRIGGER_DEADZONE := 0.4 # LT / RT: a light touch does not fire or aim yet (Godot's default is 0.2)
const SENS_MIN := 0.2
const SENS_MAX := 3.0
const RUMBLE_FALL_MIN := 6.0 # m/s: softer landings do not shake the pad
const RUMBLE_FALL_MAX := 20.0
const SAVE_PREFIX := "pad_"
const LOOK_ACTIONS := ["look_left", "look_right", "look_up", "look_down"]
const MOVE_ACTIONS := ["move_left", "move_right", "move_forward", "move_back"]

## Action -> default pad code: "jb:<JoyButton>" or "ja:<JoyAxis>:<+|->" (Xbox layout names in BUTTON_NAMES).
## X is reload on a tap and plant / defuse on a hold, as in most shooters.
const DEFAULTS := {
	"move_forward": "ja:1:-", "move_back": "ja:1:+", "move_left": "ja:0:-", "move_right": "ja:0:+",
	"look_left": "ja:2:-", "look_right": "ja:2:+", "look_up": "ja:3:-", "look_down": "ja:3:+",
	"jump": "jb:0", "crouch": "jb:1", "reload": "jb:2", "interact": "jb:2", "switch_weapon": "jb:3",
	"save_clip": "jb:3", "sprint": "jb:7", "melee": "jb:8", "grapple": "jb:9", "grenade": "jb:10",
	"zoom": "ja:4:+", "fire": "ja:5:+", "throw_knife": "jb:13", "use_streak": "jb:14",
	"trials_restart": "jb:4", "trials_next_line": "jb:14", "scoreboard": "jb:4", "toggle_mouse": "jb:6",
	"style_restart": "jb:12", # #553: D-pad ↓, held 0.6 s; Back is the board (held after a run, too)
	"ui_accept": "jb:0", "ui_cancel": "jb:1",
}
const BUTTON_NAMES := {
	0: "A", 1: "B", 2: "X", 3: "Y", 4: "Back", 5: "Guide", 6: "Start", 7: "L3", 8: "R3", 9: "LB", 10: "RB",
	11: "D-pad ↑", 12: "D-pad ↓", 13: "D-pad ←", 14: "D-pad →",
}
const AXIS_NAMES := {
	"ja:0:-": "LS ←", "ja:0:+": "LS →", "ja:1:-": "LS ↑", "ja:1:+": "LS ↓",
	"ja:2:-": "RS ←", "ja:2:+": "RS →", "ja:3:-": "RS ↑", "ja:3:+": "RS ↓", "ja:4:+": "LT", "ja:5:+": "RT",
}

static var active := false # the last input came from a pad (prompts follow it)
static var device := 0 # the pad that was used last, the one that shakes
static var sprint_latch := false # L3 toggles sprint; letting go of the stick ends it


## Default pad events, then the saved pad overrides. Keys are never touched here.
static func bind(g: GameState) -> void:
	for a in DEFAULTS:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		var ev := event_from_code(str(DEFAULTS[a]))
		if not InputMap.action_has_event(a, ev):
			InputMap.action_add_event(a, ev)
	for a in MOVE_ACTIONS:
		InputMap.action_set_deadzone(a, MOVE_DEADZONE)
	for a in LOOK_ACTIONS:
		InputMap.action_set_deadzone(a, 0.05)
	for a in ["fire", "zoom"]:
		InputMap.action_set_deadzone(a, TRIGGER_DEADZONE)
	for k in g._saved_keys:
		var a := str(k).trim_prefix(SAVE_PREFIX)
		if not str(k).begins_with(SAVE_PREFIX) or not InputMap.has_action(a):
			continue
		var ev := event_from_code(str(g._saved_keys[k]))
		if ev != null:
			erase_pad(a)
			InputMap.action_add_event(a, ev)


static func is_pad(ev: InputEvent) -> bool:
	return ev is InputEventJoypadButton or ev is InputEventJoypadMotion


## Save code of a pad event, "" for anything else.
static func event_code(ev: InputEvent) -> String:
	if ev is InputEventJoypadButton:
		return "jb:%d" % (ev as InputEventJoypadButton).button_index
	if ev is InputEventJoypadMotion:
		var m := ev as InputEventJoypadMotion
		return "ja:%d:%s" % [m.axis, "-" if m.axis_value < 0.0 else "+"]
	return ""


## A pad event (any device) back from a code; null when the code is no pad code.
static func event_from_code(code: String) -> InputEvent:
	var p := code.split(":")
	if p.size() == 2 and p[0] == "jb" and p[1].is_valid_int():
		var b := InputEventJoypadButton.new()
		b.device = -1
		b.button_index = int(p[1]) as JoyButton
		return b
	if p.size() == 3 and p[0] == "ja" and p[1].is_valid_int() and p[2] in ["+", "-"]:
		var m := InputEventJoypadMotion.new()
		m.device = -1
		m.axis = int(p[1]) as JoyAxis
		m.axis_value = -1.0 if p[2] == "-" else 1.0
		return m
	return null


static func erase_pad(action: String) -> void:
	for ev in InputMap.action_get_events(action):
		if is_pad(ev):
			InputMap.action_erase_event(action, ev)


## Every key and mouse event of `action`; the pad ones stay.
static func erase_keys(action: String) -> void:
	for ev in InputMap.action_get_events(action):
		if not is_pad(ev):
			InputMap.action_erase_event(action, ev)


static func first_pad_code(action: String) -> String:
	for ev in InputMap.action_get_events(action):
		if is_pad(ev):
			return event_code(ev)
	return ""


## "A", "RT", "D-pad →"; "" when the action has no pad binding.
static func pad_text(action: String) -> String:
	var code := first_pad_code(action)
	if code.begins_with("jb:"):
		var i := int(code.get_slice(":", 1))
		return str(BUTTON_NAMES.get(i, "Button %d" % i))
	return str(AXIS_NAMES.get(code, code))


## The rebind button text in Settings: the keys, then the pad button.
static func full_text(g: GameState, action: String) -> String:
	var pad := pad_text(action)
	var keys := Keybinds.binding_text(g, action)
	return keys if pad == "" else "%s  ·  %s" % [keys, pad]


## A prompt in the HUD or tutorial: the pad button while a pad is in use, else the keys.
static func prompt(g: GameState, action: String) -> String:
	var pad := pad_text(action) if active else ""
	return pad if pad != "" else Keybinds.binding_text(g, action)


## Settings rebind: a pad button press or a trigger pulled past half. Sticks stay on move and look.
static func is_rebind_event(ev: InputEvent) -> bool:
	if ev is InputEventJoypadButton:
		return ev.pressed and not is_cancel(ev)
	if ev is InputEventJoypadMotion:
		var m := ev as InputEventJoypadMotion
		return m.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and m.axis_value > 0.6
	return false


## Start cancels a rebind on the pad, like Esc on the keyboard (Start is pause and not rebindable).
static func is_cancel(ev: InputEvent) -> bool:
	return ev is InputEventJoypadButton and ev.pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_START


## One pad button per rebindable action; another action on it gets this one's old button (swap).
## Returns the swapped action's label, or "".
static func rebind(g: GameState, action: String, ev: InputEvent) -> String:
	var code := event_code(ev)
	if code == "" or not InputMap.has_action(action):
		return ""
	var old := first_pad_code(action)
	var swapped := ""
	for pair in g.REBIND_ACTIONS:
		var other: String = pair[0]
		if other == action or first_pad_code(other) != code:
			continue
		erase_pad(other)
		if old != "":
			InputMap.action_add_event(other, event_from_code(old))
		g._saved_keys[SAVE_PREFIX + other] = old
		swapped = pair[1]
	erase_pad(action)
	InputMap.action_add_event(action, event_from_code(code))
	g._saved_keys[SAVE_PREFIX + action] = code
	g.save_settings()
	return swapped


## Yaw and pitch change for one frame from a stick vector that Input.get_vector already cut and rescaled
## (0..1). Pure: the check feeds it numbers. Stick right turns right (yaw down), stick up looks up.
static func look_step(stick: Vector2, delta: float, sens: float) -> Vector2:
	var m := stick.length()
	if m <= 0.0:
		return Vector2.ZERO
	var v := stick / m * pow(minf(m, 1.0), LOOK_CURVE)
	return Vector2(-v.x, -v.y * LOOK_PITCH_SCALE) * LOOK_SPEED * sens * delta


## Right-stick look on the local pawn, every frame. Same gates as the mouse; invert Y and the scope
## multiplier apply as for the mouse.
static func look(p: Player, delta: float) -> void:
	if not p.is_local() or Game.chat_open or Game.pause_open or Game.killcam_active or Game.rc_view or Game.los_view:
		return
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", LOOK_DEADZONE)
	var sens := Game.pad_sens
	if p.weapon and p.weapon.is_ads():
		sens *= p.weapon.ads_sens_mult()
	var d := look_step(stick, delta, sens)
	if d == Vector2.ZERO:
		return
	if Game.invert_y:
		d.y = -d.y
	p._yaw += d.x
	p._pitch = clampf(p._pitch + d.y, -Player.MAX_PITCH, Player.MAX_PITCH)
	p.rotation.y = p._yaw
	p.head.rotation.x = p._pitch


## Sprint from the latch while the stick moves; a released stick ends the latch.
static func sprinting() -> bool:
	if not sprint_latch:
		return false
	if Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() < 0.3:
		sprint_latch = false
	return sprint_latch


## #594: a short shake in the pad in your hands: `weak` is the light motor, `strong` the heavy one (0..1).
## Nothing while you play on the keys, or with Settings > Controls > Vibration off.
static func rumble(weak: float, strong: float, secs: float) -> void:
	if active and Game.pad_rumble:
		Input.start_joy_vibration(device, weak, strong, secs)


## A landing at `fall` m/s down. A plain jump comes down at about 7 and barely shows.
static func rumble_land(fall: float) -> void:
	var k := clampf((fall - RUMBLE_FALL_MIN) / (RUMBLE_FALL_MAX - RUMBLE_FALL_MIN), 0.0, 1.0)
	if k > 0.0:
		rumble(0.15 + 0.45 * k, 0.1 + 0.7 * k, 0.08 + 0.14 * k)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# One watcher: a second one would flip the L3 latch back in the same press.
	if get_tree().get_first_node_in_group("pad_input") != null:
		queue_free()
		return
	add_to_group("pad_input")


func _input(ev: InputEvent) -> void:
	if is_pad(ev):
		device = ev.device
	if ev is InputEventJoypadButton:
		active = true
		if ev.pressed and ev.is_action("sprint"):
			sprint_latch = not sprint_latch
	elif ev is InputEventJoypadMotion:
		if absf((ev as InputEventJoypadMotion).axis_value) > 0.5:
			active = true
	elif ev is InputEventKey or ev is InputEventMouseButton:
		active = false
	elif ev is InputEventMouseMotion and (ev as InputEventMouseMotion).relative.length() > 4.0:
		active = false
