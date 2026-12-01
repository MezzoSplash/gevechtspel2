class_name MainMenu
extends Control
## Home / Singleplayer / Multiplayer / Settings. Main starts the session.

signal play_local_pressed
signal trials_pressed
signal tutorial_pressed # #429: de movement-tutorial
signal host_pressed
signal connect_pressed
signal start_match_pressed
signal lobby_leave_pressed
signal lobby_team_picked(team: int)
signal match_choice_changed(map_id: StringName, mode: int)

@onready var status_label: Label = $Center/Home/Status
@onready var solo_name: LineEdit = $Center/Solo/NameRow/NameEdit
@onready var mp_name: LineEdit = $Center/Mp/NameRow/NameEdit
@onready var ip_edit: LineEdit = $Center/Mp/JoinRow/IpEdit
@onready var port_edit: LineEdit = $Center/Mp/JoinRow/PortEdit
@onready var settings_panel = $Center/Settings/SettingsPanel
@onready var version_label: Label = $VersionLabel

var _team := 0
var _applying_name := false
var class_editor: ClassEditor
var streak_editor: StreakEditor
var _map_opts: Array[ChoiceRow] = [] # Solo + Mp (host) pickers, kept in sync
var _mode_opts: Array[ChoiceRow] = []
var _kill_boxes: Array[SpinBox] = []
var _time_boxes: Array[SpinBox] = []
var _bot_boxes: Array[SpinBox] = [] # the total (FFA, and the sum in team modes)
var _ally_boxes: Array[SpinBox] = [] # team modes: bots on your side
var _enemy_boxes: Array[SpinBox] = [] # team modes: bots on the other side
var _skill_opts: Array[OptionButton] = [] # #90 bot difficulty, Solo + Host twins
var _map_blurbs: Array[Label] = []
var _lobby_info: Label
var _filling_match := false
var _screen := "home"
var _fade: Tween
const _BACK_TO := {"solo": "home", "mp": "home", "settings": "home", "classes": "home", "streaks": "home"}
## Bottom hint line. The tile grid is the only screen you can move through in two dimensions.
const HINT_DEFAULT := "↑↓  Navigate      Enter / A  Select      Esc / B  Back"
const HINT_GRID := "←↑↓→  Navigate      Enter / A  Select      Esc / B  Back"


## #429: de eenmalige aanbieding. Overslaan mag en wordt onthouden in user://tutorial.cfg.
func _offer_tutorial() -> void:
	# On the right half of the screen, beside the menu column: centred it lay over Trials, Tutorial
	# and Multiplayer (playtest).
	var panel := Control.new()
	panel.name = "TutorialOffer"
	panel.anchor_left = 0.66
	panel.anchor_right = 0.66
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -260
	panel.offset_right = 260
	panel.offset_top = -100
	panel.offset_bottom = 100
	var card_box := CrystalStyle.new()
	card_box.fill = Color(0.05, 0.07, 0.10, 0.92)
	card_box.seam_side = CrystalStyle.Side.BOTTOM
	card_box.seam_color = CrystalStyle.ICE
	card_box.cuts = Vector4(18, 8, 18, 10)
	card_box.variant = 45
	var skin := PanelContainer.new()
	skin.name = "Skin"
	skin.set_anchors_preset(Control.PRESET_FULL_RECT)
	skin.add_theme_stylebox_override("panel", card_box)
	panel.add_child(skin)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 18)
	skin.add_child(pad)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	pad.add_child(col)
	var title := Label.new()
	title.text = "NEW HERE?"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.93, 0.96, 1.0))
	col.add_child(title)
	var body := Label.new()
	body.text = "The tutorial teaches slide, dive, wallrun, surf and grapple\nin a few minutes. The game plays differently after it."
	body.add_theme_font_size_override("font_size", 15)
	body.add_theme_color_override("font_color", Color(0.78, 0.84, 0.9))
	col.add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var start := Button.new()
	start.text = "START"
	start.theme_type_variation = &"MenuButtonBig"
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(start)
	var later := Button.new()
	later.text = "NOT NOW"
	later.theme_type_variation = &"MenuButtonBig"
	later.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(later)
	start.pressed.connect(func() -> void:
		Tutorial.mark_seen()
		panel.visible = false
		tutorial_pressed.emit())
	later.pressed.connect(func() -> void:
		Tutorial.mark_seen() # niet meer spontaan aanbieden
		panel.visible = false)
	add_child(panel)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Top-right corner, part of the menu only: hidden with it in game (HUD, pause, killcam).
	version_label.text = version_line()
	version_label.visible = not version_label.text.is_empty()
	$Center/Home/SoloButton.pressed.connect(func() -> void: show_screen("solo"))
	$Center/Home/MpButton.pressed.connect(func() -> void: show_screen("mp"))
	$Center/Home/SettingsButton.pressed.connect(func() -> void: show_screen("settings"))
	$Center/Home/ClassesButton.pressed.connect(func() -> void: show_screen("classes"))
	if has_node("Center/Home/TrialsButton"):
		$Center/Home/TrialsButton.pressed.connect(func() -> void: trials_pressed.emit())
	if has_node("Center/Home/TutorialButton"):
		$Center/Home/TutorialButton.pressed.connect(func() -> void: tutorial_pressed.emit())
	# #429: bij de eerste start één keer aanbieden; daarna staat hij gewoon onder Singleplayer.
	if not Tutorial.seen():
		_offer_tutorial()
	class_editor = ClassEditor.new()
	class_editor.name = "Classes"
	class_editor.visible = false
	$Center.add_child(class_editor)
	class_editor.back_pressed.connect(func() -> void: show_screen("home"))
	# #387: the killstreak pick sits right under Classes.
	streak_editor = StreakEditor.new()
	streak_editor.name = "Killstreaks"
	streak_editor.visible = false
	$Center.add_child(streak_editor)
	streak_editor.back_pressed.connect(func() -> void: show_screen("home"))
	$Center/Home/QuitButton.pressed.connect(func() -> void: get_tree().quit())
	$Center/Solo/PlayButton.pressed.connect(func() -> void: play_local_pressed.emit())
	$Center/Solo/BackButton.pressed.connect(func() -> void: show_screen("home"))
	$Center/Mp/HostButton.pressed.connect(func() -> void: host_pressed.emit())
	$Center/Mp/JoinRow/JoinButton.pressed.connect(func() -> void: connect_pressed.emit())
	_build_recent_servers()
	$Center/Mp/BackButton.pressed.connect(func() -> void: show_screen("home"))
	$Center/Lobby/StartButton.pressed.connect(func() -> void: start_match_pressed.emit())
	$Center/Lobby/LeaveButton.pressed.connect(func() -> void: lobby_leave_pressed.emit())
	$Center/Lobby/TeamRow/BlueButton.pressed.connect(func() -> void: lobby_team_picked.emit(0))
	$Center/Lobby/TeamRow/OrangeButton.pressed.connect(func() -> void: lobby_team_picked.emit(1))
	$Center/Settings/BackButton.pressed.connect(func() -> void: show_screen("home"))
	$Center/Solo/TeamRow/BlueButton.pressed.connect(func() -> void: set_team(0))
	$Center/Solo/TeamRow/OrangeButton.pressed.connect(func() -> void: set_team(1))
	_filling_match = true
	_build_match_rows($Center/Solo, $Center/Solo/TeamRow.get_index())
	var before := $Center/Mp.get_children()
	_build_match_rows($Center/Mp, $Center/Mp/HostButton.get_index())
	for c in $Center/Mp.get_children():
		if not before.has(c):
			_host_nodes.append(c)
	_filling_match = false
	_build_mp_tabs()
	_lobby_info = Label.new()
	_lobby_info.name = "MatchInfo"
	_lobby_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_info.add_theme_font_size_override("font_size", 18)
	_lobby_info.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	$Center/Lobby.add_child(_lobby_info)
	$Center/Lobby.move_child(_lobby_info, $Center/Lobby/Title.get_index() + 1)
	for c in $Center.get_children():
		var screen := c as Control
		screen.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		screen.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_crystal_home()
	_hook_hover_focus(self)
	set_match_choice(Game.last_map, Game.last_mode)
	set_team(0)
	if solo_name:
		solo_name.max_length = Game.NAME_MAX
	if mp_name:
		mp_name.max_length = Game.NAME_MAX
	set_player_name(Game.player_name)
	if solo_name and not solo_name.text_changed.is_connected(_on_name_edited):
		solo_name.text_changed.connect(_on_name_edited)
		solo_name.focus_exited.connect(_commit_name_fields)
		solo_name.text_submitted.connect(func(_t: String) -> void: _commit_name_fields())
	if mp_name and not mp_name.text_changed.is_connected(_on_name_edited):
		mp_name.text_changed.connect(_on_name_edited)
		mp_name.focus_exited.connect(_commit_name_fields)
		mp_name.text_submitted.connect(func(_t: String) -> void: _commit_name_fields())
	if not Game.local_name_changed.is_connected(set_player_name):
		Game.local_name_changed.connect(set_player_name)
	show_screen("home")


## Crystal layout of the home screen (docs/ui-crystal/mockups/menu.png): the wordmark, a hint in
## each button, unequal widths, a red seam on Quit and the key hints as a footer shard.
func _crystal_home() -> void:
	var home := $Center/Home as VBoxContainer
	var mark := CrystalUi.wordmark()
	home.add_child(mark)
	home.move_child(mark, 0)
	var tag := $Center/Home/Tag as Label
	tag.add_theme_color_override("font_color", CrystalUi.MUTE.lightened(0.2))
	# Air between the tag line and the buttons, like the mockup's hero block.
	var gap := Control.new()
	gap.name = "Gap"
	gap.custom_minimum_size = Vector2(0, 28)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home.add_child(gap)
	home.move_child(gap, tag.get_index() + 1)
	# #387: the killstreak pick, right under Classes.
	var streak_btn := Button.new()
	streak_btn.name = "StreaksButton"
	streak_btn.text = "KILLSTREAKS"
	streak_btn.theme_type_variation = &"MenuButtonBig"
	streak_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	home.add_child(streak_btn)
	home.move_child(streak_btn, $Center/Home/ClassesButton.get_index() + 1)
	streak_btn.pressed.connect(func() -> void: show_screen("streaks"))
	var buttons := [$Center/Home/SoloButton, $Center/Home/MpButton, $Center/Home/ClassesButton,
		streak_btn, $Center/Home/SettingsButton, $Center/Home/QuitButton]
	# Playtest: the small caption on the right of each button ran into the title (KILLSTREAKS over
	# "3 KILLS · 5 KILLS · 7 KILLS") and only repeated what the button says. The buttons carry their
	# title only.
	for i in buttons.size():
		(buttons[i] as Button).custom_minimum_size.y = 60 if i == 0 else 54
	CrystalUi.stagger(buttons, [560, 500, 440, 430, 410, 340])
	CrystalUi.seam_color($Center/Home/QuitButton, CrystalUi.DANGER)
	# Status (connection errors; empty when there is nothing to say) under the buttons, not inside
	# the hero block.
	home.move_child(status_label, home.get_child_count() - 1)
	CrystalUi.footer($Footer)
	_crystal_back($Center/Settings/BackButton)


## The settings screen's Back: a short pale shard under the list (mockup settings.png).
static func _crystal_back(b: Button) -> void:
	b.theme_type_variation = &"PrimaryButton"
	b.text = "‹  BACK"
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.custom_minimum_size = Vector2(160, 44)


## Map, mode, kills, time and bots (singleplayer, and host settings under Multiplayer).
## Built here so both screens share one list (Maps.ORDER) and stay in sync.
func _build_match_rows(screen: VBoxContainer, at: int) -> void:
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
	var kill_box := _make_spin(Game.KILLS_MIN, Game.KILLS_MAX, 1, "")
	var time_box := _make_spin(Game.TIME_MIN_MINUTES, Game.TIME_MAX_MINUTES, 1, "min")
	var bot_box := _make_spin(0, Game.BOT_COUNT_MAX, 1, "")
	var ally_box := _make_spin(0, Game.BOT_COUNT_MAX, 1, "")
	var enemy_box := _make_spin(0, Game.BOT_COUNT_MAX, 1, "")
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
		_labeled_row("KillsRow", "Kills", kill_box),
		_labeled_row("TimeRow", "Time", time_box),
		_labeled_row("BotsRow", "Bots", bot_box),
		_labeled_row("BotsAllyRow", "Bots with you", ally_box),
		_labeled_row("BotsEnemyRow", "Bots against you", enemy_box),
		_labeled_row("BotSkillRow", "Bot skill", skill_opt),
		blurb,
	]
	for i in rows.size():
		screen.add_child(rows[i])
		screen.move_child(rows[i], at + i)
	_map_opts.append(map_opt)
	_mode_opts.append(mode_opt)
	_kill_boxes.append(kill_box)
	_time_boxes.append(time_box)
	_bot_boxes.append(bot_box)
	_ally_boxes.append(ally_box)
	_enemy_boxes.append(enemy_box)
	_skill_opts.append(skill_opt)
	skill_opt.item_selected.connect(func(i: int) -> void:
		_sync_opts(_skill_opts, i)
		_on_choice_changed())
	_map_blurbs.append(blurb)
	map_opt.item_selected.connect(func(i: int) -> void:
		_sync_opts(_map_opts, i)
		_on_choice_changed())
	mode_opt.item_selected.connect(func(i: int) -> void:
		_sync_opts(_mode_opts, i)
		_on_mode_changed())
	kill_box.value_changed.connect(func(v: float) -> void: _on_spin_changed(_kill_boxes, v))
	time_box.value_changed.connect(func(v: float) -> void: _on_spin_changed(_time_boxes, v))
	bot_box.value_changed.connect(func(v: float) -> void: _on_bots_total_changed(v))
	ally_box.value_changed.connect(func(_v: float) -> void: _on_bot_split_changed())
	enemy_box.value_changed.connect(func(_v: float) -> void: _on_bot_split_changed())


func _labeled_row(row_name: String, label_text: String, field: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(70, 0)
	row.add_child(l)
	row.add_child(field)
	return row


func _make_spin(lo: float, hi: float, step: float, suffix: String) -> SpinBox:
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


func _on_mode_changed() -> void:
	if _filling_match:
		return
	var mo := selected_mode()
	var old := Game.last_mode
	if mo != old and selected_kills() == Game.default_kills_for(old):
		_on_spin_changed(_kill_boxes, Game.default_kills_for(mo))
		return
	_on_choice_changed()


## The picker the player touched wins: copy it to the twin on the other screen before anything
## reads selected_map()/selected_mode() (those read the first picker, the Solo one).
func _sync_opts(opts: Array, i: int) -> void:
	if _filling_match:
		return
	_filling_match = true
	for o in opts:
		o.select(i)
	_filling_match = false


func _on_spin_changed(boxes: Array[SpinBox], v: float) -> void:
	if _filling_match:
		return
	_filling_match = true
	for b in boxes:
		b.set_value_no_signal(v)
	_filling_match = false
	_on_choice_changed()


## The total row (FFA, or a check that just wants a small match): split it evenly over the two
## sides, so switching to a team mode still starts from that number.
func _on_bots_total_changed(v: float) -> void:
	if _filling_match:
		return
	var n := clampi(int(v), 0, Game.BOT_COUNT_MAX)
	var ally := int(ceil(n / 2.0))
	_filling_match = true
	for b in _bot_boxes:
		b.set_value_no_signal(n)
	for b in _ally_boxes:
		b.set_value_no_signal(ally)
	for b in _enemy_boxes:
		b.set_value_no_signal(n - ally)
	_filling_match = false
	_on_choice_changed()


## One of the two side boxes: the pair together is the bot total, so clamp the other one and keep
## the (hidden) total row in step.
func _on_bot_split_changed() -> void:
	if _filling_match or _ally_boxes.is_empty():
		return
	var ally := clampi(int(_ally_boxes[0].value), 0, Game.BOT_COUNT_MAX)
	var enemy := clampi(int(_enemy_boxes[0].value), 0, Game.BOT_COUNT_MAX)
	if ally + enemy > Game.BOT_COUNT_MAX:
		enemy = Game.BOT_COUNT_MAX - ally
	_filling_match = true
	for b in _ally_boxes:
		b.set_value_no_signal(ally)
	for b in _enemy_boxes:
		b.set_value_no_signal(enemy)
	for b in _bot_boxes:
		b.set_value_no_signal(ally + enemy)
	_filling_match = false
	_on_choice_changed()


## Sets the bot total from one number (a balanced split), the way the Bots row does it.
## Used by the checks that only want a small match, in any mode.
func set_bots_total(n: int) -> void:
	_on_bots_total_changed(float(clampi(n, 0, Game.BOT_COUNT_MAX)))


func selected_bot_allies() -> int:
	if _ally_boxes.is_empty():
		return Game.last_bot_allies
	return clampi(int(_ally_boxes[0].value), 0, Game.BOT_COUNT_MAX)


func selected_bot_enemies() -> int:
	if _enemy_boxes.is_empty():
		return Game.last_bot_enemies
	return clampi(int(_enemy_boxes[0].value), 0, Game.BOT_COUNT_MAX)


func _on_choice_changed() -> void:
	if _filling_match:
		return
	Game.remember_match_choice(selected_map(), selected_mode(), selected_kills(), selected_time_min(), selected_bots(),
		selected_bot_difficulty(), selected_bot_allies(), selected_bot_enemies())
	set_match_choice(selected_map(), selected_mode())
	match_choice_changed.emit(selected_map(), selected_mode())


func set_match_choice(map_id: StringName, mode: int) -> void:
	var mi := maxi(Maps.ORDER.find(map_id), 0)
	var mo := clampi(mode, Game.MODE_TDM, Game.MODE_LAST)
	_filling_match = true
	for o in _map_opts:
		o.select(mi)
	# #160: CTF only where the map has flag bases; picking such a map falls back to TDM.
	var ctf_ok := CTF.available(Maps.ORDER[mi])
	if mo == Game.MODE_CTF and not ctf_ok:
		mo = Game.MODE_TDM
	# #161: Defuse only where the map has bomb sites; picking another map falls back to TDM too.
	var defuse_ok := Defuse.available(Maps.ORDER[mi])
	if mo == Game.MODE_DEFUSE and not defuse_ok:
		mo = Game.MODE_TDM
	for o in _mode_opts:
		o.set_item_disabled(Game.MODE_CTF, not ctf_ok)
		o.set_item_tooltip(Game.MODE_CTF, "" if ctf_ok else "This map has no flag bases yet (Quay has).")
		o.set_item_disabled(Game.MODE_DEFUSE, not defuse_ok)
		o.set_item_tooltip(Game.MODE_DEFUSE, "" if defuse_ok else "This map has no bomb sites (Defuse maps: %s)." % _defuse_maps())
		o.select(mo)
	for b in _kill_boxes:
		b.set_value_no_signal(Game.last_kills)
	for b in _time_boxes:
		b.set_value_no_signal(Game.last_time_min)
	var total := Game.last_bots
	var ally := Game.last_bot_allies
	var enemy := Game.last_bot_enemies
	if ally < 0 or enemy < 0 or ally + enemy != total:
		# A total was set from outside (CLI, a check, an older settings file): split it evenly.
		ally = int(ceil(total / 2.0))
		enemy = total - ally
	for b in _bot_boxes:
		b.set_value_no_signal(total)
	for b in _ally_boxes:
		b.set_value_no_signal(ally)
	for b in _enemy_boxes:
		b.set_value_no_signal(enemy)
	for o in _skill_opts:
		o.select(Game.last_bot_difficulty)
	_filling_match = false
	_refresh_match_blurb(mi, mo)
	$Center/Solo/TeamRow.visible = not Game.is_ffa(mo)
	_refresh_bot_rows(mo)
	_refresh_limit_labels(mo)


## #161: the maps with bomb sites, for the greyed-out Defuse chip ("Quay, Foundry").
func _defuse_maps() -> String:
	var names: PackedStringArray = []
	for id in Maps.ORDER:
		if Defuse.available(id):
			names.append(Maps.display_name(id))
	return ", ".join(names)


## #82: style modes reuse the Kills box as the style limit in hundreds (30 → 3000 style).
## Gun Game, CTF and Defuse hide the row: their rules fix the limit. Defuse also hides Time: its
## rounds have their own clock and the match ends on rounds won.
func _refresh_limit_labels(mo: int) -> void:
	var style := Game.is_style_mode(mo)
	for b in _time_boxes:
		_show_match_row(b, not Game.is_defuse(mo))
	for b in _kill_boxes:
		b.suffix = "×100 style/min" if style else ""
		_show_match_row(b, not Game.has_fixed_limit(mo)) # Gun Game: the ladder; CTF: CTF.CAPTURES_TO_WIN
		var row := b.get_parent()
		if row and row.get_child_count() > 0 and row.get_child(0) is Label:
			(row.get_child(0) as Label).text = "Style" if style else "Kills"


## FFA: one Bots row (no sides). Team modes: bots with you and bots against you.
func _refresh_bot_rows(mo: int) -> void:
	var teams := not Game.is_ffa(mo)
	for b in _bot_boxes:
		_show_match_row(b, not teams)
	for b in _ally_boxes:
		_show_match_row(b, teams)
	for b in _enemy_boxes:
		_show_match_row(b, teams)


## A match row exists on both screens; the Multiplayer copies belong to the Host tab, so a row the
## mode wants visible must still not appear on the Join tab (it did: Kills and the two bot rows
## leaked through and pushed the server list down).
func _show_match_row(field: Control, on: bool) -> void:
	var row := field.get_parent() as Control
	if row == null:
		return
	if row.get_parent() == $Center/Mp:
		on = on and _mp_tab == 0
	row.visible = on


func _refresh_match_blurb(mi: int = -1, mo: int = -1) -> void:
	if mi < 0:
		mi = maxi(Maps.ORDER.find(selected_map()), 0)
	if mo < 0:
		mo = selected_mode()
	var info := Maps.info(Maps.ORDER[mi])
	var rule := "first to %d kills" % selected_kills()
	if Game.is_ctf(mo):
		rule = "first to %d flag captures" % CTF.CAPTURES_TO_WIN
	elif Game.is_defuse(mo):
		rule = "first to %d rounds, no respawns, sides swap after %d" % [Defuse.ROUNDS_TO_WIN, Defuse.ROUNDS_TO_WIN - 1]
	elif Game.is_gun_game(mo):
		rule = "first through the %d-gun ladder (knife kill = victim down a gun)" % GunGame.LADDER.size()
	elif Game.is_style_mode(mo):
		rule = "first to %d style" % Game.style_limit_for(selected_kills(), float(selected_time_min() * 60))
	var bots_line := "%d %s bots" % [selected_bots(), Game.BOT_DIFFICULTY_IDS[selected_bot_difficulty()]]
	if not Game.is_ffa(mo):
		bots_line = "%d %s bots with you, %d against" % [
			selected_bot_allies(), Game.BOT_DIFFICULTY_IDS[selected_bot_difficulty()], selected_bot_enemies()
		]
	var clock := " or %d min" % selected_time_min() if not Game.is_defuse(mo) else ""
	for b in _map_blurbs:
		b.text = "%s\n%s · %s%s · %s" % [info.blurb, Game.mode_name(mo), rule, clock, bots_line]


func selected_map() -> StringName:
	if _map_opts.is_empty():
		return Maps.DEFAULT
	return Maps.ORDER[clampi(_map_opts[0].selected, 0, Maps.ORDER.size() - 1)]


func selected_mode() -> int:
	if _mode_opts.is_empty():
		return Game.MODE_TDM
	return clampi(_mode_opts[0].selected, Game.MODE_TDM, Game.MODE_LAST)


func selected_kills() -> int:
	if _kill_boxes.is_empty():
		return Game.last_kills
	return clampi(int(_kill_boxes[0].value), Game.KILLS_MIN, Game.KILLS_MAX)


func selected_time_min() -> int:
	if _time_boxes.is_empty():
		return Game.last_time_min
	return clampi(int(_time_boxes[0].value), Game.TIME_MIN_MINUTES, Game.TIME_MAX_MINUTES)


func selected_bots() -> int:
	if _bot_boxes.is_empty():
		return Game.last_bots
	return clampi(int(_bot_boxes[0].value), 0, Game.BOT_COUNT_MAX)


func selected_bot_difficulty() -> int:
	if _skill_opts.is_empty():
		return Game.last_bot_difficulty
	return clampi(_skill_opts[0].selected, Game.BOT_EASY, Game.BOT_HARD)


## Lobby header: what the server runs. FFA: one player list, no team buttons.
func set_lobby_match_info(map_id: StringName, mode: int) -> void:
	if _lobby_info:
		_lobby_info.text = "%s  ·  %s  ·  first to %d %s" % [
			Maps.display_name(map_id), Game.mode_name(mode), Game.score_limit(), Game.score_word()
		]
		if not Game.is_defuse(mode): # #161: Defuse has no match clock
			_lobby_info.text += "  ·  %d min" % int(Game.round_time / 60.0)
	var ffa := Game.is_ffa(mode)
	$Center/Lobby/TeamRow.visible = not ffa
	$Center/Lobby/Teams/OrangeCol.visible = not ffa
	var head := $Center/Lobby/Teams/BlueCol/Head as Label
	head.text = "PLAYERS" if ffa else "BLUE"
	head.add_theme_color_override("font_color", Color(0.9, 0.9, 0.92) if ffa else Color(0.35, 0.55, 0.95))
	($Center/Lobby/Hint as Label).text = (
		"Everyone vs everyone. Host starts the match." if ffa else "Pick a team. Host starts the match."
	)


## Mouse hover moves keyboard/pad focus too, so there is only ever one highlighted entry.
func _hook_hover_focus(n: Node) -> void:
	for c in n.get_children():
		if c is BaseButton:
			var b := c as BaseButton
			b.mouse_entered.connect(func() -> void:
				if b.is_visible_in_tree() and not b.disabled and b.focus_mode != Control.FOCUS_NONE:
					b.grab_focus()
			)
		_hook_hover_focus(c)


## Card behind every screen but Home; it follows the screen's rect (screens are plain VBoxes).
func _process(_delta: float) -> void:
	var card := $Card as Panel
	var cur := _current_screen()
	card.visible = visible and cur != null and _screen != "home"
	if card.visible:
		var r := cur.get_global_rect().grow_individual(28, 24, 28, 24)
		card.global_position = r.position
		card.size = r.size
		card.modulate.a = cur.modulate.a


func _current_screen() -> Control:
	match _screen:
		"home": return $Center/Home
		"solo": return $Center/Solo
		"mp": return $Center/Mp
		"settings": return $Center/Settings
		"lobby": return $Center/Lobby
		"classes": return class_editor
		"streaks": return streak_editor
	return null


## Esc / pad B steps back one screen (lobby needs the explicit Leave button).
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _BACK_TO.has(_screen):
		return
	if event.is_action_pressed("ui_cancel"):
		show_screen(_BACK_TO[_screen])
		get_viewport().set_input_as_handled()


func _focus_first(n: Node) -> bool:
	for c in n.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.visible:
			continue
		if (ctl is BaseButton or ctl is Range or ctl is LineEdit) and ctl.focus_mode == Control.FOCUS_ALL \
				and not (ctl is BaseButton and (ctl as BaseButton).disabled):
			ctl.grab_focus()
			return true
		if _focus_first(ctl):
			return true
	return false


func _enter_screen() -> void:
	var cur := _current_screen()
	if cur == null:
		return
	if _fade and _fade.is_valid():
		_fade.kill()
	cur.modulate.a = 0.0
	_fade = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade.tween_property(cur, "modulate:a", 1.0, 0.18)
	if is_visible_in_tree():
		# Home focuses its first entry; other screens their first button so pad users can start right away.
		var first: Control = null
		if _screen == "home":
			first = $Center/Home/SoloButton
		elif _screen == "solo":
			first = $Center/Solo/PlayButton
		elif _screen == "mp":
			first = $Center/Mp/HostButton if _mp_tab == 0 else $Center/Mp/JoinRow/JoinButton
		elif _screen == "settings":
			first = null
		if first and first.is_visible_in_tree():
			first.grab_focus()
		else:
			_focus_first(cur)


func show_screen(id: String) -> void:
	var changed := id != _screen
	_screen = id
	# #387: the grid navigates left and right too; every other screen keeps the hint it had.
	var footer := get_node_or_null("Footer") as Label
	if footer:
		CrystalUi.footer_text.call_deferred(footer, HINT_GRID if id == "streaks" else HINT_DEFAULT)
	$Center/Home.visible = id == "home"
	$Center/Solo.visible = id == "solo"
	$Center/Mp.visible = id == "mp"
	$Center/Settings.visible = id == "settings"
	$Center/Lobby.visible = id == "lobby"
	if class_editor:
		class_editor.visible = id == "classes"
		if id == "classes":
			class_editor.refresh()
	if streak_editor:
		streak_editor.visible = id == "streaks"
		if id == "streaks":
			streak_editor.refresh()
	if id == "solo":
		solo_name.text = mp_name.text
	elif id == "mp":
		mp_name.text = solo_name.text
		if _mp_tab == 1:
			refresh_server_list()
	elif id == "settings" and settings_panel and settings_panel.has_method("refresh"):
		settings_panel.refresh.call_deferred()
	if changed or id == "home":
		_enter_screen.call_deferred()


## "v0.6.0": the build (project.godot application/config/version, bumped by the release PR).
static func version_text() -> String:
	var v := Game.build_version()
	return "" if v.is_empty() else "v" + v


## "v0.6.0 · protocol 0.5.20": what this binary is and what it speaks (#356). The build is the
## release; the protocol only moves when an older peer can no longer play. Shown top-right.
static func version_line() -> String:
	var b := version_text()
	var proto := "protocol " + Game.NET_VERSION
	return proto if b.is_empty() else "%s · %s" % [b, proto]


func set_status(t: String) -> void:
	if status_label:
		status_label.text = t
	var mp_status := get_node_or_null("Center/Mp/Status") as Label
	if mp_status:
		mp_status.text = t


## The saved profile name. The line edits write it on each change, so Play uses that, not a stale box.
func player_name() -> String:
	if Game.player_name.strip_edges() != "":
		return Game.player_name
	if $Center/Solo.visible and solo_name:
		return solo_name.text.strip_edges()
	return mp_name.text.strip_edges() if mp_name else "Player"


func host_ip() -> String:
	return ip_edit.text.strip_edges() if ip_edit else "127.0.0.1"


func host_port() -> int:
	return int(port_edit.text) if port_edit else Game.DEFAULT_PORT


## Fills both name boxes. A box that is being typed in keeps a trailing space until it loses focus.
func set_player_name(n: String) -> void:
	_apply_name_field(solo_name, n)
	_apply_name_field(mp_name, n)


func _apply_name_field(edit: LineEdit, n: String) -> void:
	if edit == null or edit.text == n:
		return
	if edit.has_focus() and Game.clean_name(edit.text) == n:
		return
	_applying_name = true
	edit.text = n
	_applying_name = false


func _on_name_edited(t: String) -> void:
	if _applying_name:
		return
	Game.set_player_name(t)


func _commit_name_fields() -> void:
	_applying_name = true
	if solo_name:
		solo_name.text = Game.player_name
	if mp_name:
		mp_name.text = Game.player_name
	_applying_name = false


var _recent_pick: OptionButton


## "Recent servers" dropdown under the join row; picking one fills IP and port.
func _build_recent_servers() -> void:
	_recent_pick = OptionButton.new()
	_recent_pick.name = "RecentServers"
	_recent_pick.custom_minimum_size = Vector2(0, 32)
	_recent_pick.item_selected.connect(_on_recent_picked)
	var row: Node = $Center/Mp/JoinRow
	row.get_parent().add_child(_recent_pick)
	row.get_parent().move_child(_recent_pick, row.get_index() + 1)
	refresh_recent_servers()


func refresh_recent_servers() -> void:
	if not _recent_pick:
		return
	_recent_pick.clear()
	_recent_pick.add_item("Recent servers")
	for e in Game.recent_servers:
		_recent_pick.add_item(e)
	_recent_pick.select(0)
	_recent_pick.visible = Game.recent_servers.size() > 0 and _mp_tab == 1


func _on_recent_picked(idx: int) -> void:
	if idx <= 0:
		return
	var e := _recent_pick.get_item_text(idx)
	var cut := e.rfind(":")
	if cut > 0:
		set_host_ip(e.substr(0, cut))
		set_host_port(int(e.substr(cut + 1)))
		Game.set_last_server(e)
	_recent_pick.select(0)


func set_host_ip(ip: String) -> void:
	if ip_edit:
		ip_edit.text = ip


func set_host_port(port: int) -> void:
	if port_edit:
		port_edit.text = str(port)


func selected_team() -> int:
	return _team


func set_team(team: int) -> void:
	_team = clampi(team, 0, 1)
	Game.preferred_team = _team
	_paint_team_button($Center/Solo/TeamRow/BlueButton, _team == 0, Color(0.35, 0.55, 0.95))
	_paint_team_button($Center/Solo/TeamRow/OrangeButton, _team == 1, Color(0.92, 0.45, 0.28))
	if has_node("Center/Lobby/TeamRow/BlueButton"):
		_paint_team_button($Center/Lobby/TeamRow/BlueButton, _team == 0, Color(0.35, 0.55, 0.95))
		_paint_team_button($Center/Lobby/TeamRow/OrangeButton, _team == 1, Color(0.92, 0.45, 0.28))


func _paint_team_button(btn: Button, on: bool, col: Color) -> void:
	if btn == null:
		return
	btn.modulate = col if on else Color(0.55, 0.55, 0.58)


## Two columns. Start is host-only. "(host)" is peer 1, not whoever created the listen server later.
func refresh_lobby(lobby: Dictionary, is_host: bool) -> void:
	var blue := $Center/Lobby/Teams/BlueCol/List as Label
	var orange := $Center/Lobby/Teams/OrangeCol/List as Label
	var start_btn := $Center/Lobby/StartButton as Button
	if start_btn:
		start_btn.visible = is_host
	set_lobby_match_info(Game.map_id, Game.mode)
	var blue_names: PackedStringArray = []
	var orange_names: PackedStringArray = []
	for id in lobby:
		var e: Dictionary = lobby[id]
		var n := str(e.get("name", "Player"))
		if int(id) == 1:
			n += "  (host)"
		if int(e.get("team", 0)) == 0 or Game.is_ffa():
			blue_names.append(n)
		else:
			orange_names.append(n)
	if blue:
		blue.text = "\n".join(blue_names) if blue_names.size() > 0 else "—"
	if orange:
		orange.text = "\n".join(orange_names) if orange_names.size() > 0 else "—"
	_paint_team_button($Center/Lobby/TeamRow/BlueButton, _team == 0, Color(0.35, 0.55, 0.95))
	_paint_team_button($Center/Lobby/TeamRow/OrangeButton, _team == 1, Color(0.92, 0.45, 0.28))


# --- Multiplayer: Host / Join tabs, saved servers, LAN ---
# Join tab, top to bottom: OFFICIAL SERVER (the built-in Game.DEFAULT_FAVORITES, pinned), SERVER LIST
# (your saved servers + LAN finds), DIRECT CONNECT (address, recent, save). Host tab: just Host game.

const _SECTION_COLOR := Color(1.0, 0.84, 0.42)
const _STATUS_DIM := Color(0.72, 0.76, 0.82)
const _STATUS_OK := Color(0.55, 0.85, 0.55)
const _STATUS_WARN := Color(0.95, 0.7, 0.3)
const _STATUS_BAD := Color(0.85, 0.4, 0.35)

var _host_nodes: Array[Node] = []
var _join_nodes: Array[Node] = []
var _mp_tab := 1
var _tab_buttons: Array[Button] = []
var _server_box: VBoxContainer
var _fixed_box: VBoxContainer
var _server_rows := {} # address -> {status: Label}
var _server_builds := {} # address -> the build that server reported in its info query ("" if none)
var _fav_name: LineEdit


## Small gold caption that opens a section of the Join tab.
func _section_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", _SECTION_COLOR)
	return l


## Builds the Host/Join tabs and the three Join sections around the scene's JoinRow.
func _build_mp_tabs() -> void:
	var mp: VBoxContainer = $Center/Mp
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for i in 2:
		var b := Button.new()
		b.text = "Join game" if i == 1 else "Host game"
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(0, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: set_mp_tab(i))
		tabs.add_child(b)
		_tab_buttons.append(b)
	mp.add_child(tabs)
	mp.move_child(tabs, $Center/Mp/NameRow.get_index() + 1)
	_host_nodes.append($Center/Mp/HostButton)
	$Center/Mp/HostButton.text = "Host game on this PC"
	var join_row: Node = $Center/Mp/JoinRow
	# 1) Official server, pinned on top.
	_fixed_box = VBoxContainer.new()
	_fixed_box.name = "FixedServer"
	_fixed_box.add_theme_constant_override("separation", 6)
	_fixed_box.add_child(_section_label("OFFICIAL SERVER"))
	var fixed_rows := VBoxContainer.new()
	fixed_rows.name = "Rows"
	fixed_rows.add_theme_constant_override("separation", 6)
	_fixed_box.add_child(fixed_rows)
	mp.add_child(_fixed_box)
	mp.move_child(_fixed_box, join_row.get_index())
	# 2) Saved servers and LAN finds.
	_server_box = VBoxContainer.new()
	_server_box.name = "ServerList"
	_server_box.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(_section_label("SERVER LIST"))
	var refresh := Button.new()
	refresh.text = "Refresh"
	refresh.tooltip_text = "Ask every server for status, players and ping again"
	refresh.pressed.connect(refresh_server_list)
	head.add_child(refresh)
	var lan := Button.new()
	lan.text = "Find LAN games"
	lan.pressed.connect(func() -> void: Game.server_query.scan_lan(host_port()))
	head.add_child(lan)
	_server_box.add_child(head)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 6)
	_server_box.add_child(rows)
	var empty := Label.new()
	empty.name = "Empty"
	empty.text = "No saved or LAN servers yet. Save one below."
	empty.theme_type_variation = &"HintLabel"
	_server_box.add_child(empty)
	mp.add_child(_server_box)
	mp.move_child(_server_box, join_row.get_index())
	# 3) Direct connect: the scene's JoinRow, then recent and save.
	var direct := _section_label("DIRECT CONNECT")
	direct.name = "DirectTitle"
	mp.add_child(direct)
	mp.move_child(direct, join_row.get_index())
	var add := HBoxContainer.new()
	add.name = "SaveRow"
	add.add_theme_constant_override("separation", 8)
	_fav_name = LineEdit.new()
	_fav_name.placeholder_text = "Name to save this address"
	_fav_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.add_child(_fav_name)
	var save := Button.new()
	save.text = "Save to list"
	save.custom_minimum_size = Vector2(100, 0)
	save.pressed.connect(func() -> void:
		if Game.add_favorite(_fav_name.text, "%s:%d" % [host_ip(), host_port()]):
			_fav_name.text = ""
			refresh_server_list()
	)
	add.add_child(save)
	mp.add_child(add)
	var after := _recent_pick if _recent_pick else join_row
	mp.move_child(add, after.get_index() + 1)
	for n in [_fixed_box, _server_box, direct, join_row, _recent_pick, add, $Center/Mp/Hint]:
		if n:
			_join_nodes.append(n)
	Game.server_query.server_info.connect(_on_server_info)
	ip_edit.text_changed.connect(func(_t: String) -> void: _remember_typed())
	port_edit.text_changed.connect(func(_t: String) -> void: _remember_typed())
	$Center/Mp/Hint.text = "Click a server to fill in its address, double-click (or Join) to connect. Status comes from UDP port + 1."
	_prefill_last_server()
	set_mp_tab(_mp_tab)


const _MP_HINTS := ["Host a game here; others join with your address.", "Join the official server, pick one from the list, or type an address."]


func set_mp_tab(i: int) -> void:
	_mp_tab = clampi(i, 0, 1)
	var st := get_node_or_null("Center/Mp/Status") as Label
	if st and (st.text in _MP_HINTS):
		st.text = _MP_HINTS[_mp_tab]
	for n in _host_nodes:
		(n as CanvasItem).visible = _mp_tab == 0
	for n in _join_nodes:
		(n as CanvasItem).visible = _mp_tab == 1
	# The host nodes are all shown on tab 0; the mode still decides which match rows belong there.
	if _mp_tab == 0:
		_refresh_bot_rows(selected_mode())
		_refresh_limit_labels(selected_mode())
	if _recent_pick and _mp_tab == 1:
		_recent_pick.visible = Game.recent_servers.size() > 0
	if _tab_buttons.size() == 2:
		_tab_buttons[_mp_tab].button_pressed = true
	if _mp_tab == 1:
		refresh_server_list()


## Last server picked or joined; else the first saved one.
func _prefill_last_server() -> void:
	var key := Game.last_server
	if key.is_empty() and not Game.recent_servers.is_empty():
		key = Game.recent_servers[0]
	if key.is_empty() and not Game.favorite_servers.is_empty():
		key = Game.favorite_servers[0].get_slice("|", 1)
	_fill_address(key)


func _fill_address(key: String) -> void:
	var cut := key.rfind(":")
	if cut <= 0:
		return
	set_host_ip(key.substr(0, cut))
	set_host_port(int(key.substr(cut + 1)))


var _typed_save_t := 0


## Typing an address counts as picking it, saved after a short pause (not per key).
func _remember_typed() -> void:
	_typed_save_t += 1
	var mine := _typed_save_t
	get_tree().create_timer(1.0, true).timeout.connect(func() -> void:
		if mine == _typed_save_t:
			Game.set_last_server("%s:%d" % [host_ip(), host_port()])
	)


## True for the built-in server(s) from Game.DEFAULT_FAVORITES (shown under OFFICIAL SERVER).
static func is_fixed_server(address: String) -> bool:
	for e in Game.DEFAULT_FAVORITES:
		if str(e).get_slice("|", 1) == address:
			return true
	return false


## Rebuilds both lists from Game.favorite_servers and asks every server (and the LAN) for status.
func refresh_server_list() -> void:
	if _server_box == null:
		return
	var rows := _server_box.get_node("Rows")
	var fixed_rows := _fixed_box.get_node("Rows")
	for box in [rows, fixed_rows]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_server_rows.clear()
	_server_builds.clear()
	for e in Game.favorite_servers:
		var label := e.get_slice("|", 0) if e.contains("|") else ""
		var address := e.get_slice("|", 1) if e.contains("|") else e
		var fixed := is_fixed_server(address)
		_add_server_row(fixed_rows if fixed else rows, label, address, true, fixed)
		Game.server_query.query(address)
	_fixed_box.visible = _mp_tab == 1 and fixed_rows.get_child_count() > 0
	_update_list_empty()
	Game.server_query.scan_lan(Game.DEFAULT_PORT)


func _update_list_empty() -> void:
	if _server_box:
		_server_box.get_node("Empty").visible = _server_box.get_node("Rows").get_child_count() == 0


## One server: its name (click fills in, double-click joins), "address · status" under it, and on the
## right Join (official) or remove/save (×/+).
func _add_server_row(rows: Node, label: String, address: String, saved: bool, fixed := false) -> void:
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 2)
	var item: Control = inner
	if fixed: # a framed card, so the official server stands out from the list
		item = PanelContainer.new()
		item.add_child(inner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	inner.add_child(row)
	var pick := Button.new()
	pick.text = label if label != "" else address
	pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.clip_text = true
	pick.tooltip_text = "%s\nClick to fill in, double-click to join" % address
	pick.pressed.connect(func() -> void:
		_fill_address(address)
		Game.set_last_server(address)
	)
	pick.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.double_click:
			_fill_address(address)
			connect_pressed.emit()
	)
	row.add_child(pick)
	var act := Button.new()
	if fixed:
		act.text = "Join"
		act.tooltip_text = "Connect to %s" % address
		act.custom_minimum_size = Vector2(72, 0)
		act.pressed.connect(func() -> void:
			_fill_address(address)
			Game.set_last_server(address)
			connect_pressed.emit()
		)
	else:
		act.text = "×" if saved else "+"
		act.tooltip_text = "Remove from list" if saved else "Save to list"
		act.custom_minimum_size = Vector2(32, 0)
		act.pressed.connect(func() -> void:
			if saved:
				Game.remove_favorite(address)
			else:
				Game.add_favorite("LAN", address)
			refresh_server_list()
		)
	row.add_child(act)
	var status := Label.new()
	status.text = "%s · Checking…" % address
	status.add_theme_font_size_override("font_size", 13)
	status.add_theme_color_override("font_color", _STATUS_DIM)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	inner.add_child(status)
	rows.add_child(item)
	_server_rows[address] = {"status": status}
	if saved:
		# No answer in 2 s: offline (or the query port is blocked).
		get_tree().create_timer(2.0, true).timeout.connect(func() -> void:
			if is_instance_valid(status) and status.text.ends_with("Checking…"):
				status.text = "%s · Offline, no reply" % address
				status.add_theme_color_override("font_color", _STATUS_BAD)
		)


func _on_server_info(address: String, info: Dictionary, ping_ms: int, lan: bool) -> void:
	if _server_box == null:
		return
	if not _server_rows.has(address):
		if not lan:
			return
		_add_server_row(_server_box.get_node("Rows"), "LAN", address, false)
		_update_list_empty()
	var status: Label = _server_rows[address].status
	if not is_instance_valid(status):
		return
	var same := str(info.get("v", "")) == Game.NET_VERSION
	var build := str(info.get("build", ""))
	_server_builds[address] = build
	status.text = "%s · Online · %d/%d players · %s %s · %d ms" % [address,
		int(info.get("players", 0)), int(info.get("max", 10)),
		str(info.get("map", "?")), str(info.get("mode", "")), ping_ms
	]
	if build != "":
		status.text = "%s · build %s" % [status.text, build]
	if not same:
		status.text = "%s · %s" % [status.text, VersionNotice.row_text(Game.NET_VERSION, str(info.get("v", "?")), build)]
	status.tooltip_text = "%d bots" % int(info.get("bots", 0))
	status.add_theme_color_override("font_color", _STATUS_OK if same else _STATUS_WARN)


## The build a server reported in its info query ("" when we never heard it answer).
func server_build(address: String) -> String:
	return str(_server_builds.get(address, ""))
