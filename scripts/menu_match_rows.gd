class_name MenuMatchRows
extends RefCounted
## #317: the match rows of the menu — the map/mode chips, the kills/time/bots/skill pickers, the
## handlers that keep the Solo and Host twins in step, and what set_match_choice reads back. Split
## out of `scripts/menu.gd` as a pure move: the state (the option arrays and `_filling_match`) stays
## on the menu, the bodies are the old MainMenu methods with the menu passed in, and `menu.gd` keeps
## every one of them as a thin wrapper, so no call site and no check changes.

var menu: MainMenu


func _init(m: MainMenu) -> void:
	menu = m


func build_match_rows(screen: VBoxContainer, at: int) -> void:
	# Every map and mode is a chip on screen: one click, and the current pick is the pale chip.
	# A dropdown hid the other options and its popup was still the stock one from the early builds.
	var map_opt := ChoiceRow.new()
	map_opt.name = "MapOption"
	map_opt.setup("Map", 3)
	for id in Maps.ORDER:
		map_opt.add_item(Maps.display_name(id), Maps.info(id).blurb)
	var mode_opt := ChoiceRow.new()
	mode_opt.name = "ModeOption"
	mode_opt.setup("Mode", 3)
	for m in Game.MODE_NAMES.size():
		mode_opt.add_item(Game.mode_short_name(m), "%s  ·  %s" % [Game.mode_name(m), Game.mode_hint(m)])
	# #480: per soort gegroepeerd, met een eigen label per rij. TDM=0, FFA=1, Style TDM=2,
	# Style FFA=3, Gun Game=4, CTF=5, Defuse=6.
	mode_opt.set_groups([
		{"label": "KILLS", "items": [0, 1, 4]},
		{"label": "STYLE", "items": [2, 3]},
		{"label": "GOAL", "items": [5, 6]},
	])
	# De Style-chips heten in de rij TEAM en FFA; het volledige label staat in de hint eronder.
	mode_opt.set_item_text(2, "TEAM")
	mode_opt.set_item_text(3, "FFA")
	var mode_hint := Label.new()
	mode_hint.name = "ModeHint"
	mode_hint.add_theme_font_size_override("font_size", 14)
	mode_hint.add_theme_color_override("font_color", Color(0.78, 0.82, 0.86))
	mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_hint.custom_minimum_size = Vector2(0, 34)
	var kill_box := make_spin(Game.KILLS_MIN, Game.KILLS_MAX, 1, "")
	var time_box := make_spin(Game.TIME_MIN_MINUTES, Game.TIME_MAX_MINUTES, 1, "min")
	var bot_box := make_spin(0, Game.BOT_COUNT_MAX, 1, "")
	var ally_box := make_spin(0, Game.BOT_COUNT_MAX, 1, "")
	var enemy_box := make_spin(0, Game.BOT_COUNT_MAX, 1, "")
	# Team modes pick a side each instead of one total: you (and whoever joins you) against a
	# number of enemy bots. FFA keeps the single row, because it has no sides.
	var skill_opt := OptionButton.new()
	skill_opt.name = "BotSkillOption"
	skill_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for n in Game.BOT_DIFFICULTY_NAMES:
		skill_opt.add_item(n)
	skill_opt.tooltip_text = "Bot aim, reaction and accuracy. Hard is how bots played up to v0.4.1."
	var blurb := Label.new()
	blurb.name = "MapBlurb"
	blurb.add_theme_font_size_override("font_size", 14)
	blurb.add_theme_color_override("font_color", Color(0.72, 0.76, 0.82))
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var rows: Array = [
		map_opt,
		mode_opt,
		mode_hint,
		labeled_row("KillsRow", "Kills", kill_box),
		labeled_row("TimeRow", "Time", time_box),
		labeled_row("BotsRow", "Bots", bot_box),
		labeled_row("BotsAllyRow", "Bots with you", ally_box),
		labeled_row("BotsEnemyRow", "Bots against you", enemy_box),
		labeled_row("BotSkillRow", "Bot skill", skill_opt),
		blurb,
	]
	for i in rows.size():
		screen.add_child(rows[i])
		screen.move_child(rows[i], at + i)
	menu._map_opts.append(map_opt)
	menu._mode_opts.append(mode_opt)
	menu._mode_hints.append(mode_hint)
	menu._kill_boxes.append(kill_box)
	menu._time_boxes.append(time_box)
	menu._bot_boxes.append(bot_box)
	menu._ally_boxes.append(ally_box)
	menu._enemy_boxes.append(enemy_box)
	menu._skill_opts.append(skill_opt)
	skill_opt.item_selected.connect(func(i: int) -> void:
		sync_opts(menu._skill_opts, i)
		on_choice_changed())
	menu._map_blurbs.append(blurb)
	map_opt.item_selected.connect(func(i: int) -> void:
		sync_opts(menu._map_opts, i)
		on_choice_changed())
	mode_opt.item_selected.connect(func(i: int) -> void:
		sync_opts(menu._mode_opts, i)
		on_mode_changed())
	kill_box.value_changed.connect(func(v: float) -> void: on_spin_changed(menu._kill_boxes, v))
	time_box.value_changed.connect(func(v: float) -> void: on_spin_changed(menu._time_boxes, v))
	bot_box.value_changed.connect(func(v: float) -> void: on_bots_total_changed(v))
	ally_box.value_changed.connect(func(_v: float) -> void: on_bot_split_changed())
	enemy_box.value_changed.connect(func(_v: float) -> void: on_bot_split_changed())


func labeled_row(row_name: String, label_text: String, field: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(70, 0)
	row.add_child(l)
	row.add_child(field)
	return row


func make_spin(lo: float, hi: float, step: float, suffix: String) -> SpinBox:
	var box := SpinBox.new()
	box.min_value = lo
	box.max_value = hi
	box.step = step
	box.rounded = true
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.select_all_on_focus = true
	if suffix != "":
		box.suffix = suffix
	return box


func on_mode_changed() -> void:
	if menu._filling_match:
		return
	var mo := selected_mode()
	var old := Game.last_mode
	if mo != old and selected_kills() == Game.default_kills_for(old):
		on_spin_changed(menu._kill_boxes, Game.default_kills_for(mo))
		return
	on_choice_changed()


## The picker the player touched wins: copy it to the twin on the other screen before anything
## reads selected_map()/selected_mode() (those read the first picker, the Solo one).
func sync_opts(opts: Array, i: int) -> void:
	if menu._filling_match:
		return
	menu._filling_match = true
	for o in opts:
		o.select(i)
	menu._filling_match = false


func on_spin_changed(boxes: Array[SpinBox], v: float) -> void:
	if menu._filling_match:
		return
	menu._filling_match = true
	for b in boxes:
		b.set_value_no_signal(v)
	menu._filling_match = false
	on_choice_changed()


## The total row (FFA, or a check that just wants a small match): split it evenly over the two
## sides, so switching to a team mode still starts from that number.
func on_bots_total_changed(v: float) -> void:
	if menu._filling_match:
		return
	var n := clampi(int(v), 0, Game.BOT_COUNT_MAX)
	var ally := int(ceil(n / 2.0))
	menu._filling_match = true
	for b in menu._bot_boxes:
		b.set_value_no_signal(n)
	for b in menu._ally_boxes:
		b.set_value_no_signal(ally)
	for b in menu._enemy_boxes:
		b.set_value_no_signal(n - ally)
	menu._filling_match = false
	on_choice_changed()


## One of the two side boxes: the pair together is the bot total, so clamp the other one and keep
## the (hidden) total row in step.
func on_bot_split_changed() -> void:
	if menu._filling_match or menu._ally_boxes.is_empty():
		return
	var ally := clampi(int(menu._ally_boxes[0].value), 0, Game.BOT_COUNT_MAX)
	var enemy := clampi(int(menu._enemy_boxes[0].value), 0, Game.BOT_COUNT_MAX)
	if ally + enemy > Game.BOT_COUNT_MAX:
		enemy = Game.BOT_COUNT_MAX - ally
	menu._filling_match = true
	for b in menu._ally_boxes:
		b.set_value_no_signal(ally)
	for b in menu._enemy_boxes:
		b.set_value_no_signal(enemy)
	for b in menu._bot_boxes:
		b.set_value_no_signal(ally + enemy)
	menu._filling_match = false
	on_choice_changed()


## Sets the bot total from one number (a balanced split), the way the Bots row does it.
## Used by the checks that only want a small match, in any mode.
func set_bots_total(n: int) -> void:
	on_bots_total_changed(float(clampi(n, 0, Game.BOT_COUNT_MAX)))


func selected_bot_allies() -> int:
	if menu._ally_boxes.is_empty():
		return Game.last_bot_allies
	return clampi(int(menu._ally_boxes[0].value), 0, Game.BOT_COUNT_MAX)


func selected_bot_enemies() -> int:
	if menu._enemy_boxes.is_empty():
		return Game.last_bot_enemies
	return clampi(int(menu._enemy_boxes[0].value), 0, Game.BOT_COUNT_MAX)


func on_choice_changed() -> void:
	if menu._filling_match:
		return
	Game.remember_match_choice(selected_map(), selected_mode(), selected_kills(), selected_time_min(), selected_bots(),
		selected_bot_difficulty(), selected_bot_allies(), selected_bot_enemies())
	set_match_choice(selected_map(), selected_mode())
	menu.match_choice_changed.emit(selected_map(), selected_mode())


func set_match_choice(map_id: StringName, mode: int) -> void:
	var mi := maxi(Maps.ORDER.find(map_id), 0)
	var mo := clampi(mode, Game.MODE_TDM, Game.MODE_LAST)
	menu._filling_match = true
	for o in menu._map_opts:
		o.select(mi)
	# #160: CTF only where the map has flag bases; picking such a map falls back to TDM.
	var ctf_ok := CTF.available(Maps.ORDER[mi])
	if mo == Game.MODE_CTF and not ctf_ok:
		mo = Game.MODE_TDM
	# #161: Defuse only where the map has bomb sites; picking another map falls back to TDM too.
	var defuse_ok := Defuse.available(Maps.ORDER[mi])
	if mo == Game.MODE_DEFUSE and not defuse_ok:
		mo = Game.MODE_TDM
	for o in menu._mode_opts:
		o.set_item_disabled(Game.MODE_CTF, not ctf_ok)
		o.set_item_tooltip(Game.MODE_CTF, "" if ctf_ok else tr("This map has no flag bases yet (Quay has)."))
		o.set_item_disabled(Game.MODE_DEFUSE, not defuse_ok)
		o.set_item_tooltip(Game.MODE_DEFUSE, "" if defuse_ok else tr("This map has no bomb sites (Defuse maps: %s).") % defuse_maps())
		o.select(mo)
	for b in menu._kill_boxes:
		b.set_value_no_signal(Game.last_kills)
	for b in menu._time_boxes:
		b.set_value_no_signal(Game.last_time_min)
	var total := Game.last_bots
	var ally := Game.last_bot_allies
	var enemy := Game.last_bot_enemies
	if ally < 0 or enemy < 0 or ally + enemy != total:
		# A total was set from outside (CLI, a check, an older settings file): split it evenly.
		ally = int(ceil(total / 2.0))
		enemy = total - ally
	for b in menu._bot_boxes:
		b.set_value_no_signal(total)
	for b in menu._ally_boxes:
		b.set_value_no_signal(ally)
	for b in menu._enemy_boxes:
		b.set_value_no_signal(enemy)
	for o in menu._skill_opts:
		o.select(Game.last_bot_difficulty)
	menu._filling_match = false
	refresh_match_blurb(mi, mo)
	menu.get_node("Center/Solo/TeamRow").visible = not Game.is_ffa(mo)
	refresh_bot_rows(mo)
	refresh_limit_labels(mo)


## #161: the maps with bomb sites, for the greyed-out Defuse chip ("Quay, Foundry").
func defuse_maps() -> String:
	var names: PackedStringArray = []
	for id in Maps.ORDER:
		if Defuse.available(id):
			names.append(Maps.display_name(id))
	return ", ".join(names)


## #82: style modes reuse the Kills box as the style limit in hundreds (30 → 3000 style).
## Gun Game, CTF and Defuse hide the row: their rules fix the limit. Defuse also hides Time: its
## rounds have their own clock and the match ends on rounds won.
## #480: de hintregel onder de chips noemt de volledige modusnaam; bij Style zegt hij ook dat
## stijlpunten je streaks opleveren (#494).
func refresh_mode_hint(mo: int) -> void:
	# mode_hint begint zelf al met de volledige naam; alleen aanvullen als dat niet zo is.
	var full := Game.mode_name(mo)
	var line := Game.mode_hint(mo)
	if not line.begins_with(full):
		line = "%s — %s" % [full, line]
	if Game.is_style_mode(mo):
		line += " " + tr("Style points win the round and they earn your streaks too.")
	for l in menu._mode_hints:
		if l != null:
			(l as Label).text = line


func refresh_limit_labels(mo: int) -> void:
	refresh_mode_hint(mo)
	var style := Game.is_style_mode(mo)
	for b in menu._time_boxes:
		show_match_row(b, not Game.is_defuse(mo))
	for b in menu._kill_boxes:
		b.suffix = tr("×100 style/min") if style else ""
		show_match_row(b, not Game.has_fixed_limit(mo)) # Gun Game: the ladder; CTF: CTF.CAPTURES_TO_WIN
		var row := b.get_parent()
		if row and row.get_child_count() > 0 and row.get_child(0) is Label:
			(row.get_child(0) as Label).text = "Style" if style else "Kills"


## FFA: one Bots row (no sides). Team modes: bots with you and bots against you.
func refresh_bot_rows(mo: int) -> void:
	var teams := not Game.is_ffa(mo)
	for b in menu._bot_boxes:
		show_match_row(b, not teams)
	for b in menu._ally_boxes:
		show_match_row(b, teams)
	for b in menu._enemy_boxes:
		show_match_row(b, teams)


## A match row exists on both screens; the Multiplayer copies belong to the Host tab, so a row the
## mode wants visible must still not appear on the Join tab (it did: Kills and the two bot rows
## leaked through and pushed the server list down).
func show_match_row(field: Control, on: bool) -> void:
	var row := field.get_parent() as Control
	if row == null:
		return
	if row.get_parent() == menu.get_node_or_null("Center/Mp"):
		on = on and menu._mp_tab == 0
	row.visible = on


func refresh_match_blurb(mi: int = -1, mo: int = -1) -> void:
	if mi < 0:
		mi = maxi(Maps.ORDER.find(selected_map()), 0)
	if mo < 0:
		mo = selected_mode()
	var info := Maps.info(Maps.ORDER[mi])
	var rule := tr("first to %d kills") % selected_kills()
	if Game.is_ctf(mo):
		rule = tr("first to %d flag captures") % CTF.CAPTURES_TO_WIN
	elif Game.is_defuse(mo):
		rule = tr("first to %d rounds, no respawns, sides swap after %d") % [Defuse.ROUNDS_TO_WIN, Defuse.ROUNDS_TO_WIN - 1]
	elif Game.is_gun_game(mo):
		rule = tr("first through the %d-gun ladder (knife kill = victim down a gun)") % GunGame.LADDER.size()
	elif Game.is_style_mode(mo):
		rule = tr("first to %d style") % Game.style_limit_for(selected_kills(), float(selected_time_min() * 60))
	var bots_line := tr("%d %s bots") % [selected_bots(), tr(Game.BOT_DIFFICULTY_IDS[selected_bot_difficulty()])]
	if not Game.is_ffa(mo):
		bots_line = tr("%d %s bots with you, %d against") % [
			selected_bot_allies(), tr(Game.BOT_DIFFICULTY_IDS[selected_bot_difficulty()]), selected_bot_enemies()
		]
	var clock := tr(" or %d min") % selected_time_min() if not Game.is_defuse(mo) else ""
	for b in menu._map_blurbs:
		b.text = "%s\n%s · %s%s · %s" % [tr(info.blurb), Game.mode_name(mo), rule, clock, bots_line]


func selected_map() -> StringName:
	if menu._map_opts.is_empty():
		return Maps.DEFAULT
	return Maps.ORDER[clampi(menu._map_opts[0].selected, 0, Maps.ORDER.size() - 1)]


func selected_mode() -> int:
	if menu._mode_opts.is_empty():
		return Game.MODE_TDM
	return clampi(menu._mode_opts[0].selected, Game.MODE_TDM, Game.MODE_LAST)


func selected_kills() -> int:
	if menu._kill_boxes.is_empty():
		return Game.last_kills
	return clampi(int(menu._kill_boxes[0].value), Game.KILLS_MIN, Game.KILLS_MAX)


func selected_time_min() -> int:
	if menu._time_boxes.is_empty():
		return Game.last_time_min
	return clampi(int(menu._time_boxes[0].value), Game.TIME_MIN_MINUTES, Game.TIME_MAX_MINUTES)


func selected_bots() -> int:
	if menu._bot_boxes.is_empty():
		return Game.last_bots
	return clampi(int(menu._bot_boxes[0].value), 0, Game.BOT_COUNT_MAX)


func selected_bot_difficulty() -> int:
	if menu._skill_opts.is_empty():
		return Game.last_bot_difficulty
	return clampi(menu._skill_opts[0].selected, Game.BOT_EASY, Game.BOT_HARD)
