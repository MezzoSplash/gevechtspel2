extends ScrollContainer
## Tabs: Game, Graphics, Controls, Audio, HUD, Access. Writes user://settings.cfg through Game.
## Used in the main menu and the pause menu. Built in code so both stay the same screen.

const _LABEL_W := 130.0
const _SECTION := CrystalStyle.ICE # section captions, same as the theme's SectionLabel
const _HINT := Color(0.7, 0.74, 0.8)

var _name_edit: LineEdit
var _window_opt: OptionButton
var _res_opt: OptionButton
var _res_sizes: Array[Vector2i] = []
var _vsync: CheckBox
var _fps: HSlider
var _fps_val: Label
var _fov: HSlider
var _fov_val: Label
var _scale: HSlider
var _scale_val: Label
var _msaa: OptionButton
var _quality: OptionButton
var _sway: OptionButton
var _lang: OptionButton # #432
var _online: CheckBox # #426
var _sens: Array = [] # [HSlider, SpinBox]
var _pad_sens: Array = [] # #430: right-stick look
var _ads: Array = []
var _invert: CheckBox
var _master: HSlider
var _master_val: Label
var _sfx: HSlider
var _sfx_val: Label
var _enemies: HSlider
var _enemies_val: Label
var _perf: OptionButton
var _music: HSlider
var _music_val: Label
var _ui: HSlider
var _ui_val: Label
var _shadows: OptionButton
var _renderer: OptionButton
var _xh_color: OptionButton
var _xh_style: OptionButton
var _xh_size: HSlider
var _xh_size_val: Label
var _minimap: CheckBox
var _killfeed: CheckBox
var _net: CheckBox # #364: network line under the perf block
var _colorblind: OptionButton
var _shake: CheckBox
var _speed_fx: CheckBox
var _bind_buttons: Dictionary = {} # action -> Button
var _bind_note: Label
var _waiting_action := "" # rebind: next key / mouse button goes here
var _tab_buttons: Array[Button] = []
var _pages: Array[VBoxContainer] = []
const _TABS := ["Game", "Graphics", "Controls", "Audio", "HUD", "Access"]
var _page_title: Label
var _filling := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	custom_minimum_size.x = 520
	($Body as Control).custom_minimum_size.x = 500
	if theme == null:
		theme = load("res://ui/menu_theme.tres") as Theme
	_build()
	refresh()
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_fit_height.call_deferred()
	)
	get_viewport().size_changed.connect(_fit_height)
	_fit_height.call_deferred()
	if not Game.local_name_changed.is_connected(_on_saved_name):
		Game.local_name_changed.connect(_on_saved_name)


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		var vp := get_viewport()
		if vp and vp.size_changed.is_connected(_fit_height):
			vp.size_changed.disconnect(_fit_height)


## Tall enough to scroll on a 720p window, short enough that Back stays on screen.
func _fit_height() -> void:
	if not is_inside_tree():
		return
	var want := ($Body as Control).get_combined_minimum_size().y
	# Hidden on the first frame the minimum can still be 0. A floor keeps the list from collapsing.
	if want < 40.0:
		want = 480.0
	# #479: the Back row sits in the same VBox (36 px) plus its 14 px separation. Without them the last
	# row of a long tab ran under Back at 1280x800. The extra 8 px is the air the issue asks for.
	var avail := get_viewport().get_visible_rect().size.y - 210.0 - 36.0 - 14.0 - 8.0
	var h := minf(want, maxf(avail, 280.0))
	custom_minimum_size.y = h
	custom_maximum_size = Vector2(520.0, h)


func refresh() -> void:
	if _name_edit == null:
		return
	_filling = true
	if not _name_edit.has_focus():
		_name_edit.text = Game.player_name
	_select_quiet(_window_opt, clampi(Game.window_mode, 0, 2))
	_fill_resolutions()
	_vsync.set_pressed_no_signal(Game.vsync)
	_fps.set_value_no_signal(Game.max_fps)
	_fps_val.text = _fps_text(Game.max_fps)
	_fov.set_value_no_signal(Game.fov)
	_fov_val.text = "%d" % roundi(Game.fov)
	_scale.set_value_no_signal(Game.render_scale * 100.0)
	_scale_val.text = "%d%%" % roundi(Game.render_scale * 100.0)
	_select_quiet(_msaa, clampi(Game.msaa, 0, 3))
	_select_quiet(_quality, clampi(Game.gfx_quality, 0, 2))
	_select_quiet(_sway, clampi(Game.view_sway, 0, 2))
	_select_quiet(_lang, Game.language)
	_set_pair(_sens, Game.mouse_sens)
	_set_pair(_ads, Game.ads_sens)
	_set_pair(_pad_sens, Game.pad_sens)
	_invert.set_pressed_no_signal(Game.invert_y)
	_master.set_value_no_signal(Game.master_vol * 100.0)
	_sfx.set_value_no_signal(Game.sfx_vol * 100.0)
	_enemies.set_value_no_signal(Game.enemies_vol * 100.0)
	_select_quiet(_perf, Game.perf_overlay)
	_music.set_value_no_signal(Game.music_vol * 100.0)
	_ui.set_value_no_signal(Game.ui_vol * 100.0)
	_select_quiet(_shadows, Game.shadow_quality)
	_select_quiet(_renderer, Game.renderer_choice)
	_select_quiet(_xh_color, Game.crosshair_color)
	_select_quiet(_xh_style, Game.crosshair_style)
	_xh_size.set_value_no_signal(Game.crosshair_size * 100.0)
	_xh_size_val.text = "%d%%" % roundi(Game.crosshair_size * 100.0)
	_minimap.set_pressed_no_signal(Game.show_minimap)
	_online.set_pressed_no_signal(Game.trials_online)
	_killfeed.set_pressed_no_signal(Game.show_killfeed)
	_net.set_pressed_no_signal(Game.show_net)
	_select_quiet(_colorblind, Game.colorblind)
	_shake.set_pressed_no_signal(Game.reduce_shake)
	_speed_fx.set_pressed_no_signal(Game.speed_fx)
	_refresh_bindings()
	_refresh_audio_labels()
	_filling = false
	_fit_height()


func _build() -> void:
	var root := $Body
	_title(root)
	# One row of joined shards (crystal mockup settings.png): the active tab is the pale chip.
	# Small tracked caps so all six fit the 500 px column; widths follow the words.
	var bar := HBoxContainer.new()
	bar.name = "Tabs"
	bar.add_theme_constant_override("separation", 3)
	var group := ButtonGroup.new()
	root.add_child(bar)
	for i in _TABS.size():
		var b := Button.new()
		b.text = String(_TABS[i]).to_upper()
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = &"ChoiceChip"
		b.add_theme_font_override("font", CrystalUi.caps_font())
		b.add_theme_font_size_override("font_size", 12)
		b.custom_minimum_size.y = 34
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_tab.bind(i))
		bar.add_child(b)
		_tab_buttons.append(b)
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 8)
		root.add_child(page)
		_pages.append(page)

	var body := _pages[0] # Game
	_section(body, "NAME")
	_name_edit = _line_edit(_row(body, "Name"))
	_name_edit.placeholder_text = "Player"
	_name_edit.max_length = Game.NAME_MAX
	_name_edit.text_changed.connect(_on_name)
	_name_edit.focus_exited.connect(_commit_name)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _commit_name())
	_lang = _options(_row(body, "Language"), Language.NAMES) # #432
	_lang.item_selected.connect(func(i: int) -> void: if not _filling: Game.set_language(i))
	# #426: je naam en Trials-tijden op de online ranglijst.
	_online = _check(_row(body, "Online leaderboards"))
	_online.name = "OnlineBoards"
	_online.tooltip_text = "Send your Trials times, ghost and name to the online leaderboards, and race the world record's ghost."
	_online.toggled.connect(func(on: bool) -> void:
		if not _filling:
			Game.trials_online = on
			Game.save_settings()
	)
	_section(body, "VIEW")
	_sway = _options(_row(body, "Weapon sway"), ["Off", "Reduced", "Full"])
	_sway.item_selected.connect(_on_sway)
	# #135: de notices en credits. Iets om één keer te bekijken, dus onderaan bij de naam, niet tussen
	# de instellingen.
	_section(body, "ABOUT")
	var notice_row := _row(body, "Notices")
	var licenses := Button.new()
	licenses.name = "LicensesButton"
	licenses.text = "Licenses and credits"
	licenses.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	licenses.pressed.connect(_open_licenses)
	notice_row.add_child(licenses)
	_hint(body, "What ships with the game and who made it: Godot and its third-party notices, the audio packs, and every contributor.")

	body = _pages[1] # Graphics
	_section(body, "DISPLAY")
	_window_opt = _options(_row(body, "Window"), ["Windowed", "Borderless", "Fullscreen"])
	_window_opt.item_selected.connect(_on_window_mode)
	_res_opt = _options(_row(body, "Resolution"), [])
	_res_opt.item_selected.connect(_on_resolution)
	_vsync = _check(_row(body, "VSync"))
	_vsync.toggled.connect(_on_vsync)
	var fps_row := _row(body, "Max FPS")
	_fps = _slider(fps_row, 0, Game.FPS_CAP_MAX, 10)
	_fps_val = _value_label(fps_row)
	_fps.value_changed.connect(_on_fps)
	var fov_row := _row(body, "FOV")
	_fov = _slider(fov_row, Game.FOV_MIN, Game.FOV_MAX, 1)
	_fov_val = _value_label(fov_row)
	_fov.value_changed.connect(_on_fov)
	_section(body, "QUALITY")
	var scale_row := _row(body, "Render scale")
	_scale = _slider(scale_row, 50, 100, 5)
	_scale_val = _value_label(scale_row)
	_scale.value_changed.connect(_on_scale)
	_msaa = _options(_row(body, "Antialiasing"), ["Off", "2×", "4×", "8×"])
	_msaa.item_selected.connect(_on_msaa)
	_quality = _options(_row(body, "Graphics"), Gfx.NAMES)
	_quality.item_selected.connect(_on_quality)
	_shadows = _options(_row(body, "Shadows"), Game.SHADOW_NAMES)
	_shadows.item_selected.connect(func(i: int) -> void:
		if not _filling:
			Game.set_shadow_quality(i)
	)
	_hint(body, "VSync follows the monitor. Max FPS is an extra cap; Unlimited means no cap. Borderless uses the monitor's resolution. Render scale changes the 3D image only. Graphics Low drops SSAO, glow, fog and wall detail for the most FPS. Shadows Auto follows Graphics.")

	body = _pages[2] # Controls
	_section(body, "MOUSE")
	_sens = _number_row(body, "Mouse", Game.MOUSE_SENS_MIN, Game.MOUSE_SENS_MAX, 0.05, Game.set_mouse_sens)
	_ads = _number_row(body, "Aim / scope", Game.ADS_SENS_MIN, Game.ADS_SENS_MAX, 0.05, Game.set_ads_sens)
	_invert = _check(_row(body, "Invert Y"))
	_invert.toggled.connect(_on_invert)
	_hint(body, "Mouse: 1.00 = default. Aim / scope multiplies it while aiming (default 0.45).")
	_section(body, "CONTROLLER")
	_pad_sens = _number_row(body, "Stick look", PadInput.SENS_MIN, PadInput.SENS_MAX, 0.05, Game.set_pad_sens)
	_hint(body, "Right stick: 1.00 = default, with a deadzone and a curve for fine aim. Aim / scope and Invert Y apply too. L3 sprints until you let go of the stick; Back shows the scoreboard; Start pauses.")
	_section(body, "KEYS")
	for pair in Game.REBIND_ACTIONS:
		var action: String = pair[0]
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_start_rebind.bind(action))
		_row(body, pair[1]).add_child(b)
		_bind_buttons[action] = b
	var reset := Button.new()
	reset.text = "Reset keys to default"
	reset.pressed.connect(func() -> void:
		_waiting_action = ""
		Game.reset_bindings()
		_bind_note.text = "Keys reset to default."
		_refresh_bindings()
	)
	body.add_child(reset)
	_bind_note = Label.new()
	_bind_note.theme_type_variation = &"HintLabel"
	_bind_note.add_theme_color_override("font_color", _HINT)
	_bind_note.text = "Click a key, then press the new key, mouse button or pad button. Esc or Start cancels. A key or button already in use swaps places."
	_bind_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bind_note.custom_minimum_size = Vector2(500, 0)
	body.add_child(_bind_note)

	body = _pages[3] # Audio
	_section(body, "VOLUME")
	var master_row := _row(body, "Master")
	_master = _slider(master_row, 0, 100, 1)
	_master_val = _value_label(master_row)
	_master.value_changed.connect(_on_master)
	var sfx_row := _row(body, "Effects")
	_sfx = _slider(sfx_row, 0, 100, 1)
	_sfx_val = _value_label(sfx_row)
	_sfx.value_changed.connect(_on_sfx)
	var en_row := _row(body, "Enemies")
	_enemies = _slider(en_row, 0, roundi(Game.ENEMIES_VOL_MAX * 100.0), 1)
	_enemies_val = _value_label(en_row)
	_enemies.value_changed.connect(func(v: float) -> void:
		if not _filling:
			Game.set_enemies_vol(v / 100.0)
			_refresh_audio_labels()
	)
	var music_row := _row(body, "Music")
	_music = _slider(music_row, 0, 100, 1)
	_music_val = _value_label(music_row)
	_music.value_changed.connect(func(v: float) -> void:
		if not _filling:
			Game.set_music_vol(v / 100.0)
			_refresh_audio_labels()
	)
	var ui_row := _row(body, "UI")
	_ui = _slider(ui_row, 0, 100, 1)
	_ui_val = _value_label(ui_row)
	_ui.value_changed.connect(func(v: float) -> void:
		if not _filling:
			Game.set_ui_vol(v / 100.0)
			_refresh_audio_labels()
	)
	_hint(body, "Effects: guns, steps, explosions. Enemies: enemy shots, steps and reloads on top of Effects (100% = as loud as yours). Music: round start. UI: hit markers, announcer, killcam.")

	body = _pages[4] # HUD
	_section(body, "CROSSHAIR")
	_xh_color = _options(_row(body, "Colour"), Game.CROSSHAIR_COLOR_NAMES)
	_xh_style = _options(_row(body, "Style"), Game.CROSSHAIR_STYLES)
	var xs_row := _row(body, "Size")
	_xh_size = _slider(xs_row, 50, 200, 10)
	_xh_size_val = _value_label(xs_row)
	_xh_color.item_selected.connect(func(_i: int) -> void: _apply_crosshair())
	_xh_style.item_selected.connect(func(_i: int) -> void: _apply_crosshair())
	_xh_size.value_changed.connect(func(_v: float) -> void: _apply_crosshair())
	_section(body, "SHOW")
	_minimap = _check(_row(body, "Minimap"))
	_minimap.toggled.connect(func(on: bool) -> void:
		if not _filling:
			Game.set_show_minimap(on)
	)
	_killfeed = _check(_row(body, "Kill feed"))
	_killfeed.toggled.connect(func(on: bool) -> void:
		if not _filling:
			Game.set_show_killfeed(on)
	)
	_perf = _options(_row(body, "Perf overlay"), Game.PERF_NAMES)
	_perf.tooltip_text = "FPS, frame time, and for the full one: CPU time, physics, draw calls, renderer and GPU."
	_perf.item_selected.connect(func(i: int) -> void:
		if not _filling:
			Game.set_perf_overlay(i)
	)
	_net = _check(_row(body, "Network stats"))
	_net.tooltip_text = "RTT, packet loss and jitter under the perf overlay. Needs a network match: in singleplayer it reads offline."
	_net.toggled.connect(func(on: bool) -> void:
		if not _filling:
			Game.set_show_net(on)
	)

	body = _pages[1] # Graphics: the renderer is a restart, so it sits with the rest of the video setup.
	var renderer_row := _row(body, "Renderer (next start)")
	_renderer = _options(renderer_row, Game.RENDERER_NAMES)
	# Honest about when it lands: Godot picks the renderer while starting, so a change cannot apply to
	# the running game (and restarting mid-match would throw the player out).
	_renderer.tooltip_text = "Applies the next time the game starts: Godot cannot switch renderer while running. Mobile and Compatibility are lighter; on a weak GPU they can be a lot faster."
	_renderer.item_selected.connect(func(i: int) -> void:
		if not _filling:
			Game.set_renderer_choice(i)
	)

	body = _pages[5] # Access
	_section(body, "ACCESSIBILITY")
	_colorblind = _options(_row(body, "Colourblind"), Game.COLORBLIND_NAMES)
	_colorblind.item_selected.connect(func(i: int) -> void:
		if not _filling:
			Game.set_colorblind(i)
	)
	_shake = _check(_row(body, "Less shake"))
	_shake.toggled.connect(func(on: bool) -> void:
		if not _filling:
			Game.set_reduce_shake(on)
	)
	_speed_fx = _check(_row(body, "Speed effects"))
	_speed_fx.toggled.connect(func(on: bool) -> void:
		if not _filling:
			Game.set_speed_fx(on)
	)
	_hint(body, "Colourblind changes the team colours on bodies, name tags, scoreboard, feed and minimap. Less shake cuts hit, blast and melee camera shake and the FOV punch to a quarter; gun recoil stays. Speed effects widen the view, draw speed lines, dip the camera on a hard landing and add wind while you move fast; off keeps the old sprint FOV only.")
	_hint(root, "Saved on this PC. Applies immediately, and again the next time you start the game.")
	show_tab(0)


func show_tab(i: int) -> void:
	_waiting_action = ""
	for j in _pages.size():
		_pages[j].visible = j == i
		_tab_buttons[j].set_pressed_no_signal(j == i)
	if _page_title:
		_page_title.text = String(_TABS[i]).to_upper()
	_refresh_bindings()
	_fit_height.call_deferred()


func _apply_crosshair() -> void:
	if _filling:
		return
	_xh_size_val.text = "%d%%" % roundi(_xh_size.value)
	Game.set_crosshair(_xh_color.selected, _xh_style.selected, _xh_size.value / 100.0)


func _start_rebind(action: String) -> void:
	_refresh_bindings()
	_waiting_action = action
	(_bind_buttons[action] as Button).text = "Press a key or pad button…"


func _refresh_bindings() -> void:
	for a in _bind_buttons:
		(_bind_buttons[a] as Button).text = PadInput.full_text(Game, a)


func _input(event: InputEvent) -> void:
	if _waiting_action == "" or not is_visible_in_tree():
		return
	var ok := false
	if event is InputEventKey and event.pressed and not event.echo:
		ok = true
		if (event as InputEventKey).physical_keycode == KEY_ESCAPE:
			_waiting_action = ""
			_refresh_bindings()
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton and event.pressed:
		var b := (event as InputEventMouseButton).button_index
		ok = b != MOUSE_BUTTON_WHEEL_UP and b != MOUSE_BUTTON_WHEEL_DOWN
	elif PadInput.is_cancel(event):
		_waiting_action = ""
		_refresh_bindings()
		get_viewport().set_input_as_handled()
		return
	else:
		ok = PadInput.is_rebind_event(event) # #430: a pad button or trigger sets the pad binding
	if not ok:
		return
	get_viewport().set_input_as_handled()
	var action := _waiting_action
	_waiting_action = ""
	var swapped := PadInput.rebind(Game, action, event) if PadInput.is_pad(event) else Game.rebind(action, event)
	_bind_note.text = (tr("Swapped with %s.") % tr(swapped)) if swapped != "" else tr("Saved.")
	_refresh_bindings()


func _on_name(t: String) -> void:
	if _filling:
		return
	Game.set_player_name(t)


func _commit_name() -> void:
	if _name_edit == null:
		return
	_filling = true
	_name_edit.text = Game.player_name
	_filling = false


## Other fields (and the pause copy of this panel) changed the name. Don't eat a trailing space mid-word.
func _on_saved_name(n: String) -> void:
	if _name_edit == null or _name_edit.text == n:
		return
	if _name_edit.has_focus() and Game.clean_name(_name_edit.text) == n:
		return
	_filling = true
	_name_edit.text = n
	_filling = false


func _on_window_mode(i: int) -> void:
	if _filling:
		return
	Game.set_window_mode(i)
	_res_opt.disabled = Game.window_mode == Game.WINDOW_BORDERLESS


func _on_resolution(i: int) -> void:
	if _filling or i < 0 or i >= _res_sizes.size():
		return
	Game.set_resolution(_res_sizes[i])
	_filling = true
	_fill_resolutions()
	_filling = false


func _on_vsync(on: bool) -> void:
	if _filling:
		return
	Game.set_vsync(on)


func _on_fps(v: float) -> void:
	if _filling:
		return
	_fps_val.text = _fps_text(int(v))
	Game.set_max_fps(int(v))


func _on_fov(v: float) -> void:
	if _filling:
		return
	_fov_val.text = "%d" % roundi(v)
	Game.set_fov(v)


func _on_scale(v: float) -> void:
	if _filling:
		return
	_scale_val.text = "%d%%" % roundi(v)
	Game.set_render_scale(v / 100.0)


func _on_sway(i: int) -> void:
	if _filling:
		return
	Game.set_view_sway(i)


func _on_quality(i: int) -> void:
	if _filling:
		return
	Game.set_gfx_quality(i)


func _on_msaa(i: int) -> void:
	if _filling:
		return
	Game.set_msaa(i)


func _on_invert(on: bool) -> void:
	if _filling:
		return
	Game.set_invert_y(on)


func _on_master(v: float) -> void:
	if _filling:
		return
	Game.set_master_vol(v / 100.0)
	_refresh_audio_labels()


func _on_sfx(v: float) -> void:
	if _filling:
		return
	Game.set_sfx_vol(v / 100.0)
	_refresh_audio_labels()


func _fill_resolutions() -> void:
	var choices: Array[Vector2i] = []
	for choice in Game.resolution_choices():
		choices.append(choice as Vector2i)
	if not _same_sizes(choices, _res_sizes):
		_res_sizes = choices
		_res_opt.set_block_signals(true)
		_res_opt.clear()
		for s in _res_sizes:
			_res_opt.add_item("%d×%d" % [s.x, s.y])
		_res_opt.set_block_signals(false)
	var pick := 0
	var best_d := 1 << 30
	for i in _res_sizes.size():
		var s := _res_sizes[i]
		var d := absi(s.x - Game.window_size.x) + absi(s.y - Game.window_size.y)
		if d < best_d:
			best_d = d
			pick = i
	_select_quiet(_res_opt, pick)
	_res_opt.disabled = Game.window_mode == Game.WINDOW_BORDERLESS


func _same_sizes(a: Array[Vector2i], b: Array[Vector2i]) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i] != b[i]:
			return false
	return true


func _select_quiet(opt: OptionButton, index: int) -> void:
	if opt == null or opt.item_count <= 0:
		return
	opt.set_block_signals(true)
	opt.select(clampi(index, 0, opt.item_count - 1))
	opt.set_block_signals(false)


func _refresh_audio_labels() -> void:
	_master_val.text = "%d%%" % roundi(Game.master_vol * 100.0)
	_sfx_val.text = "%d%%" % roundi(Game.sfx_vol * 100.0)
	_enemies_val.text = "%d%%" % roundi(Game.enemies_vol * 100.0)
	_music_val.text = "%d%%" % roundi(Game.music_vol * 100.0)
	_ui_val.text = "%d%%" % roundi(Game.ui_vol * 100.0)


func _fps_text(v: int) -> String:
	return "Unlimited" if v <= 0 else str(v)


func _set_pair(ctl: Array, v: float) -> void:
	if ctl.size() != 2:
		return
	(ctl[0] as HSlider).set_value_no_signal(v)
	(ctl[1] as SpinBox).set_value_no_signal(v)


## Small "SETTINGS" caption over the open tab's name in the light wordmark face.
func _title(body: Node) -> void:
	var cap := Label.new()
	cap.text = "SETTINGS"
	cap.add_theme_font_override("font", CrystalUi.caps_font())
	cap.add_theme_font_size_override("font_size", 13)
	cap.add_theme_color_override("font_color", CrystalStyle.ICE)
	body.add_child(cap)
	_page_title = Label.new()
	_page_title.name = "PageTitle"
	_page_title.text = String(_TABS[0]).to_upper()
	_page_title.add_theme_font_override("font", CrystalUi.light_font())
	_page_title.add_theme_font_size_override("font_size", 44)
	_page_title.add_theme_color_override("font_color", Color(0.93, 0.95, 0.97))
	body.add_child(_page_title)


func _section(body: Node, title: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(gap)
	# Amber caption with a thin rule running to the right edge.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = title
	l.theme_type_variation = &"SectionLabel"
	l.add_theme_color_override("font_color", _SECTION)
	head.add_child(l)
	var rule := ColorRect.new()
	rule.color = Color(_SECTION.r, _SECTION.g, _SECTION.b, 0.25)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(rule)
	body.add_child(head)


func _hint(body: Node, text: String) -> void:
	var hint := Label.new()
	hint.text = text
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(500, 0)
	hint.custom_maximum_size = Vector2(500, -1) # width cap only; -1 = no max on that axis
	hint.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hint.theme_type_variation = &"HintLabel"
	hint.add_theme_color_override("font_color", _HINT)
	body.add_child(hint)


func _row(body: Node, label_text: String) -> HBoxContainer:
	# Each setting sits on its own faint strip, like a modern shooter options list.
	var strip := PanelContainer.new()
	strip.theme_type_variation = &"SettingRow"
	strip.custom_minimum_size = Vector2(0, 40)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(_LABEL_W, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	strip.add_child(row)
	body.add_child(strip)
	return row


func _slider(row: HBoxContainer, lo: float, hi: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(160, 0)
	row.add_child(s)
	return s


func _value_label(row: HBoxContainer) -> Label:
	var v := Label.new()
	v.custom_minimum_size = Vector2(88, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", 19)
	v.add_theme_color_override("font_color", Color(0.93, 0.95, 0.97))
	row.add_child(v)
	return v


func _options(row: HBoxContainer, items: Array) -> OptionButton:
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		opt.add_item(str(item))
	row.add_child(opt)
	return opt


func _check(row: HBoxContainer) -> CheckBox:
	var box := CheckBox.new()
	row.add_child(box)
	return box


func _line_edit(row: HBoxContainer) -> LineEdit:
	var edit := LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	return edit


## Slider and number box move together; either one saves.
func _number_row(body: Node, label: String, lo: float, hi: float, step: float, apply: Callable) -> Array:
	var row := _row(body, label)
	var slider := _slider(row, lo, hi, step)
	var box := SpinBox.new()
	box.min_value = lo
	box.max_value = hi
	box.step = 0.01
	box.custom_minimum_size = Vector2(84, 0)
	box.select_all_on_focus = true
	row.add_child(box)
	slider.value_changed.connect(func(v: float) -> void:
		if _filling:
			return
		box.set_value_no_signal(v)
		apply.call(v)
	)
	box.value_changed.connect(func(v: float) -> void:
		if _filling:
			return
		slider.set_value_no_signal(v)
		apply.call(v)
	)
	return [slider, box]


## #135: het licentiescherm hangt aan de CanvasLayer van het menu (of het pauzemenu), niet aan dit
## paneel: dit paneel scrolt en zou het scherm meescrollen. Eén tegelijk.
func _open_licenses() -> void:
	var layer := _canvas_layer()
	if layer == null:
		return
	if layer.has_node("LicensesView"):
		return
	var view := LicensesView.new()
	view.name = "LicensesView"
	layer.add_child(view)


func _canvas_layer() -> Node:
	var n: Node = self
	while n != null:
		if n is CanvasLayer:
			return n
		n = n.get_parent()
	return null
