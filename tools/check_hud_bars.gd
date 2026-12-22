extends "res://tools/_check_base.gd"
## WeaponBar and StreakColumn (scripts/hud/, split out of hud.gd in #315): the held slot shows its
## ammo and is pale, names are upper-cased and the index clamped, the grenade pill shows knives only
## when carried; streak selection wraps, a new charge plays its announcer line once, a held charge
## names its own key (#615), the pips count the kills, and reset clears it all. Driven through the real HUD.
##   godot --headless res://tools/check_hud_bars.tscn


func _ready() -> void:
	var hud: Hud = (load("res://scenes/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	hud.set_process(false)
	await get_tree().process_frame
	var w := hud.weapons
	hud.set_weapon_slots(PackedStringArray(["smg ", "Revolver"]))
	_ok(w.names == PackedStringArray(["SMG", "REVOLVER"]), "names are trimmed and upper-cased")
	_ok(hud._slots[1].visible and not hud._slots[2].visible, "one slot per carried gun")
	hud.set_weapon_index(9)
	_ok(w.index == 1, "the index is clamped to the guns carried")
	hud.set_ammo(12, 30)
	var held := hud._slots[1].get_node("Ammo") as Label
	var other := hud._slots[0].get_node("Ammo") as Label
	_ok(held.text == "12 / 30" and other.text == "", "only the held slot shows its ammo")
	var skin := hud._slots[1].get_node("Skin").get_theme_stylebox("panel") as CrystalStyle
	_ok(skin.pale and skin.seam_side == CrystalStyle.Side.BOTTOM, "the held slot is pale shell with a lit seam")
	hud.set_grenades(2)
	_ok(hud.grenade_label.text == "G  2", "frags only (#483: geen FRAG-woord)")
	hud.set_grenades(1, 3)
	_ok(hud.grenade_label.text.ends_with("F  3"), "knives when carried (#483)")

	var s := hud.streaks
	s.sel = 0
	s.select(-1)
	_ok(s.sel == 2, "up from the first slot wraps to LOS")
	s.select(1)
	_ok(s.sel == 0, "down from LOS wraps to the UAV")
	hud.set_streak(3, Game.CHARGE_RADAR, Game.CHARGE_RADAR)
	_ok(s.announcer.stream != null and s.announcer.stream.resource_path.ends_with("radar_standby.wav"), "a new radar charge: 'radar on standby'")
	var played: AudioStream = s.announcer.stream
	s.announcer.stream = null
	hud.set_streak(4, Game.CHARGE_RADAR, Game.CHARGE_RADAR)
	_ok(s.announcer.stream == null and played != null, "a charge already held plays nothing")
	_ok((hud._streak_slots[0].get_node("Cost") as Label).text == "3", "a ready streak names its own key (#615)")
	_ok((hud._streak_slots[1].get_node("Cost") as Label).text == "1 KILL", "the next streak says what it still needs (4 of %d)" % Game.RCXD_AT)
	_ok((hud._streak_slots[2].get_node("Cost") as Label).text == "", "the one after that says nothing yet")
	hud.set_streak(7, 7, 7)
	var texts := func() -> Array: return range(3).map(func(i: int) -> String: return (hud._streak_slots[i].get_node("Cost") as Label).text)
	_ok(texts.call() == ["3", "4", "5"], "three ready: each names its own key %s" % [texts.call()])
	var fill := func(i: int) -> Color: return ((hud._streak_slots[i].get_node("Skin") as Panel).get_theme_stylebox("panel") as CrystalStyle).fill
	hud.set_streak(5, Game.CHARGE_RADAR | Game.CHARGE_RCXD, 3)
	_ok(fill.call(1).get_luminance() > fill.call(2).get_luminance() + 0.1 and fill.call(1) != fill.call(0), "ready, selected and not ready are three different fills")
	# A rebind and the controller change the key on screen, no restart needed.
	var keys := InputMap.action_get_events("streak_1")
	InputMap.action_erase_events("streak_1")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_H
	InputMap.action_add_event("streak_1", k)
	s.refresh_keys()
	_ok((hud._streak_slots[0].get_node("Cost") as Label).text == "H", "a rebound key shows up")
	InputMap.action_erase_events("streak_1")
	for e in keys:
		InputMap.action_add_event("streak_1", e)
	s.refresh_keys()
	var was_pad := PadInput.active
	PadInput.active = true
	hud._process(0.3) # the HUD looks a few times a second
	var pad_key := (hud._streak_slots[0].get_node("Cost") as Label).text
	var pad_other := (hud._streak_slots[1].get_node("Cost") as Label).text
	PadInput.active = false
	hud._process(0.3)
	var board_key := (hud._streak_slots[0].get_node("Cost") as Label).text
	PadInput.active = was_pad
	_ok(pad_key != "" and pad_key != board_key and board_key == "3", "on the controller it shows the pad's button (%s, keyboard %s)" % [pad_key, board_key])
	_ok(pad_other == "", "and there only the selected one shows it (%s)" % pad_other)
	# A streak that becomes ready takes the cursor from one that is not; firing one does not move it on.
	hud.set_streak(0, 0, 0)
	hud.set_streak(5, Game.CHARGE_RCXD, Game.CHARGE_RCXD)
	_ok(s.sel == 1, "the cursor goes to the streak that just became ready")
	hud.set_streak(5, Game.CHARGE_RCXD | Game.CHARGE_LOS, 6)
	_ok(s.sel == 1, "it stays put on a ready one")
	hud.set_streak(5, Game.CHARGE_LOS, 6)
	_ok(s.sel == 1, "after firing it does not jump to the next: a double tap fires one")
	s.sel = 0
	hud.set_streak(4, Game.CHARGE_RADAR, Game.CHARGE_RADAR)
	var lit := 0
	for pip in s.pips.get_children():
		if ((pip as Panel).get_theme_stylebox("panel") as CrystalStyle).fill == HudLayout.ACCENT:
			lit += 1
	_ok(lit == 4, "the pips count the kills (%d lit)" % lit)
	hud.set_rc_drive(true, 40.0, 6.0)
	_ok(s.rc_hint != null and s.rc_hint.visible and s.rc_hint.text.begins_with(Game.prompt_key("fire") + " DETONATE"), "the RC-XD line shows while driving")
	hud.reset_session()
	_ok(s.n == 0 and s.charges == 0 and not s.rc_hint.visible, "leaving the match clears the column")

	hud.queue_free()
	print("HUD BARS CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)
