class_name StreakColumn
extends RefCounted
## The scorestreak column on the left of the HUD (part of the HUD): the pips (what you have), a slot per
## picked streak, the arrow-key selection, the RC-XD drive line and the announcer lines. Text only where
## it helps (#596): the next streak you can earn says what it still needs, a ready one which key fires
## it (#615; on the controller only the selected one, there one button fires them all); a ready slot
## lights up, a slot without a streak is not drawn. The HUD owns the scene nodes and the popups ("UAV by
## X"); it forwards set_streak / set_rc_drive / ... here. #387: the slots show the player's pick
## (UAV/RC-XD/LOS by default), set with set_choice.

## Unlit pip, and unlit on a reward's kill (UAV, RC-XD, LOS).
const PIP_OFF := Color(1, 1, 1, 0.12)
const PIP_MARK := Color(1, 1, 1, 0.26)
## Slot fills: smoke while it is not earned, lit ice glass once it is ready (pale shell when selected too).
const IDLE_FILL := Color(CrystalStyle.SMOKE, 0.55)
const READY_FILL := Color(0.20, 0.42, 0.52, 0.92)
const NAME_IDLE := Color(0.66, 0.70, 0.75)
const NAME_READY := Color(0.96, 0.98, 1.0)
## "Friendly/Enemy radar online" at most once per RADAR_VOICE_COOLDOWN per type. With 12 bots calling
## UAVs the line played all match long. The popup text still shows every time.
const RADAR_VOICE_COOLDOWN := 20.0

var host: Control # the HUD: parent of the RC line and the announcer
var label: Label
var slots: Array[ColorRect] = []
var pips: HBoxContainer
var costs: Array[Label] = []
var announcer: AudioStreamPlayer
var n := 0 # kills toward the next reward
var charges := 0 # Game.CHARGE_* bits held
var earned := 0
var sel := 0 # the slot Enter fires
var radar_left := 0.0
var rc_on := false
var rc_hint: Label
var _rc_hp := 0.0
var _rc_life := 0.0
var _keys := "" # the key texts on screen, to see a rebind or a switch to the controller
var radar_voice_t := {} # "friendly"/"enemy"/... -> last play (s, ticks)
var radar_voice_log: Array = [] # types that actually played (headless check)
## #387: the streak ids this player picked, one per slot. Empty slots read as &"".
var choice: Array = []


func _init(hud: Control, caption: Label, slot_rects: Array[ColorRect]) -> void:
	host = hud
	label = caption
	slots = slot_rects
	choice = StreakDefs.default_ids()
	announcer = AudioStreamPlayer.new()
	announcer.name = "Announcer"
	announcer.bus = "UI"
	announcer.volume_db = -2.0
	host.add_child(announcer)


## #65: the pips on top, a tag in each slot. The scene's caption stays hidden: the names say enough (#596).
func build() -> void:
	if label:
		label.visible = false
		pips = HBoxContainer.new()
		pips.name = "Pips"
		pips.add_theme_constant_override("separation", 4)
		pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var col := label.get_parent()
		col.add_child(pips)
		col.move_child(pips, label.get_index() + 1)
		# Each pip is a tiny slanted shard (one cut top-left, one bottom-right), so the row reads as
		# shards of the crystal, not rounded dots.
		for i in Game.LOS_AT:
			var pip := Panel.new()
			pip.custom_minimum_size = Vector2(14, 6)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sb := CrystalUi.shard(Vector4(3, 0, 3, 0), 40 + i)
			sb.fill = PIP_OFF
			sb.facet_strength = 0.0
			sb.edge_alpha = 0.0
			pip.add_theme_stylebox_override("panel", sb)
			pips.add_child(pip)
	for i in slots.size():
		var slot := slots[i]
		var cost: Label = null
		if slot and i < 3:
			cost = Label.new()
			cost.name = "Cost"
			cost.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # comes in translated
			cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cost.anchor_left = 0.0
			cost.anchor_right = 1.0
			cost.anchor_top = 1.0
			cost.anchor_bottom = 1.0
			cost.offset_top = -25.0
			cost.offset_bottom = -7.0
			cost.offset_right = -10.0
			cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cost.add_theme_font_size_override("font_size", 13)
			slot.add_child(cost)
		costs.append(cost)
	refresh()


## A new radar charge plays "Radar on standby", a new RC-XD charge "RC-XD ready for deployment".
## Only the player who owns the streak gets this. The slot stays armed until its key or Enter, including after death.
## #494: in a style mode the counter and the slot costs are style points, not kills.
var style_mode := false


func set_style_mode(on: bool) -> void:
	style_mode = on
	refresh()


func set_streak(kills: int, held: int, earned_bits: int) -> void:
	var radar_new := (charges & Game.CHARGE_RADAR) == 0 and (held & Game.CHARGE_RADAR) != 0
	var rcxd_new := (charges & Game.CHARGE_RCXD) == 0 and (held & Game.CHARGE_RCXD) != 0
	var before := charges
	n = kills
	charges = held
	earned = earned_bits
	_follow_new(before)
	refresh()
	# Both at once is not expected (3 vs 5 kills); the RC-XD line wins then, it is the newer reward.
	if rcxd_new:
		play_announcer("res://assets/sounds/rcxd_ready.wav")
	elif radar_new:
		play_announcer("res://assets/sounds/radar_standby.wav")


## A streak that just became ready takes the cursor, unless the cursor is on a ready one already: so the
## key shows without an arrow press. Not after firing one, or a double tap would fire the next.
func _follow_new(before: int) -> void:
	if (charges & _charge_bit(sel)) != 0:
		return
	for i in slots.size():
		if (charges & ~before & _charge_bit(i)) != 0:
			sel = i
			return


## Arrow keys: -1 up, +1 down, wrapping over the slots that hold a streak.
func select(step: int) -> void:
	for i in slots.size():
		sel = posmod(sel + step, slots.size())
		if _id_at(sel) != &"":
			break
	refresh()


## Your team's radar came on (from you or a team mate): keep the longer of the two windows.
func radar_started() -> void:
	radar_left = maxf(radar_left, Game.radar_left)
	refresh()


func clear_radar() -> void:
	if radar_left <= 0.0:
		return
	radar_left = 0.0
	refresh()


func tick(delta: float) -> void:
	if radar_left > 0.0:
		radar_left = maxf(radar_left - delta, 0.0)
		if radar_left <= 0.0:
			refresh()


## Leave to menu: no kills, no charges, no radar, no car.
func reset() -> void:
	n = 0
	charges = 0
	earned = 0
	radar_left = 0.0
	set_rc_drive(false, 0.0, 0.0)


## While the local camera is in the car. `on` false hides the line.
func set_rc_drive(on: bool, hp: float, life: float) -> void:
	rc_on = on
	_rc_hp = hp
	_rc_life = life
	if not on:
		if rc_hint:
			rc_hint.visible = false
		refresh()
		return
	if rc_hint == null:
		rc_hint = Label.new()
		rc_hint.name = "RcHint"
		rc_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rc_hint.anchor_left = 0.5
		rc_hint.anchor_right = 0.5
		rc_hint.anchor_top = 0.5
		rc_hint.anchor_bottom = 0.5
		rc_hint.offset_left = -220.0
		rc_hint.offset_right = 220.0
		rc_hint.offset_top = 48.0
		rc_hint.offset_bottom = 80.0
		rc_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rc_hint.add_theme_font_size_override("font_size", 20)
		rc_hint.add_theme_color_override("font_color", Color(1, 0.86, 0.35))
		rc_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		rc_hint.add_theme_constant_override("outline_size", 6)
		host.add_child(rc_hint)
	rc_hint.text = tr("%s DETONATE    %d HP    %ds") % [Game.prompt_key("fire"), ceili(maxf(hp, 0.0)), ceili(maxf(life, 0.0))]
	rc_hint.visible = true
	refresh()


## Slot 0 radar (3), slot 1 RC-XD (5), slot 2 LOS (7). Crystal: smoke while it is not earned; ready is lit
## ice glass with a white name; ready and selected is the pale shell (the one the key fires). Selected but
## not ready is smoke with a white seam (the arrow-key cursor).
func refresh() -> void:
	_refresh_extras()
	for i in slots.size():
		var slot := slots[i]
		if slot == null:
			continue
		slot.visible = _id_at(i) != &""
		var selected := i == sel
		var ready := (charges & _charge_bit(i)) != 0
		var name_l := slot.get_node_or_null("Name") as Label
		var shell := ready and selected
		if name_l:
			name_l.text = _slot_name(i)
			var col := HudLayout.SLOT_TEXT_ON if shell else (NAME_READY if ready else NAME_IDLE)
			name_l.add_theme_color_override("font_color", col)
		HudSkin.skin(slot)
		var bg := IDLE_FILL
		if ready:
			bg = HudLayout.SLOT_ON if shell else READY_FILL
		elif selected:
			bg = Color(0.11, 0.14, 0.18, 0.8)
		var edge := Color(0, 0, 0, 0)
		if ready:
			edge = HudLayout.ACCENT
		elif selected:
			edge = Color(0.92, 0.94, 0.97, 0.9)
		HudSkin.paint(slot, bg, edge, shell)


func _refresh_extras() -> void:
	if pips:
		var marks := range(slots.size()).map(_price).filter(func(c: int) -> bool: return c > 0)
		# Kills are one pip each. Style points run into the hundreds: there the row is the way to your
		# dearest streak.
		var per_pip := 1.0
		if style_mode and not marks.is_empty():
			per_pip = float(marks.max()) / pips.get_child_count()
		for i in pips.get_child_count():
			var sb := (pips.get_child(i) as Panel).get_theme_stylebox("panel") as CrystalStyle
			var lit := n >= (i + 1) * per_pip
			# A brighter pip marks each cost the pick actually banks on (UAV/RCXplodie/LOS by default).
			var mark := marks.any(func(c: int) -> bool: return ceili(c / per_pip) == i + 1)
			sb.fill = HudLayout.ACCENT if lit else (PIP_MARK if mark else PIP_OFF)
	var next := _next_slot()
	for i in costs.size():
		var c := costs[i]
		if c == null:
			continue
		var on_shell := i == sel and (charges & _charge_bit(i)) != 0 # refresh paints that slot pale
		c.text = ""
		if (charges & _charge_bit(i)) != 0:
			c.text = _fire_key(i)
		elif i == next:
			c.text = _still_needed(_price(i) - n)
		c.add_theme_color_override("font_color", HudLayout.SLOT_TEXT_ON if on_shell else Color(0.80, 0.84, 0.89))


## The key that fires ready slot i: its own (#615). Without one, and on the controller, the selected slot
## names the button that fires the selection.
func _fire_key(i: int) -> String:
	var own: String = Keybinds.STREAK_ACTIONS[i]
	if not PadInput.active and Keybinds.first_code(Game, own) != "":
		return Game.prompt_key(own)
	return Game.prompt_key("use_streak") if i == sel else ""


## The slot you earn next: the cheapest one you do not have yet and still have to get to. -1: none.
func _next_slot() -> int:
	var best := -1
	for i in slots.size():
		var price := _price(i)
		if price > n and (charges & _charge_bit(i)) == 0 and (best < 0 or price < _price(best)):
			best = i
	return best


func _still_needed(left: int) -> String:
	if style_mode:
		return tr("%d STYLE") % left
	return tr("1 KILL") if left == 1 else tr("%d KILLS") % left


## A few times a second: a rebound key or picking up the controller changes the texts that name a key.
func refresh_keys() -> void:
	var now := Game.prompt_key("use_streak") + "|" + Game.prompt_key("fire")
	for a in Keybinds.STREAK_ACTIONS:
		now += "|" + Game.prompt_key(a)
	if now == _keys:
		return
	_keys = now
	if rc_on:
		set_rc_drive(true, _rc_hp, _rc_life)
	else:
		refresh()


## #387: the HUD follows the player's pick. A slot without a streak (a pick of one or two) is not drawn.
func set_choice(ids: Array) -> void:
	choice = ids
	if _id_at(sel) == &"":
		sel = 0
	refresh()


## What slot i costs in the mode's currency, kills or style points (#494); 0 when the slot is empty.
func _price(i: int) -> int:
	var id := _id_at(i)
	if id == &"":
		return 0
	return StreakDefs.style(id) if style_mode else StreakDefs.kills(id)


func _id_at(i: int) -> StringName:
	if i < 0 or i >= choice.size():
		return &""
	return StringName(choice[i])


## True for the slot that holds LOS: its key also calls the hands back.
func is_los(i: int) -> bool:
	return _id_at(i) == &"los"


func _slot_name(i: int) -> String:
	var id := _id_at(i)
	return "" if id == &"" else StreakDefs.name_of(id)


func _charge_bit(i: int) -> int:
	return StreakDefs.bit(_id_at(i))


## The radar/RC-XD lines on their cooldown (see RADAR_VOICE_COOLDOWN).
func play_radar_voice(kind: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if radar_voice_t.has(kind) and now - float(radar_voice_t[kind]) < RADAR_VOICE_COOLDOWN:
		return
	radar_voice_t[kind] = now
	radar_voice_log.append(kind)
	play_announcer("res://assets/sounds/%s.wav" % (kind if kind.begins_with("rcxd_") else "radar_" + kind))


func play_announcer(path: String) -> void:
	if announcer == null:
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	announcer.stream = stream
	announcer.play()
