extends "res://tools/_check_base.gd"
## #596: "every piece of on-screen text must fight for its existence", for the menu. Two things: nothing
## on the Host screen runs under the footer, at 720p and 1440p in both languages, and the texts that lost
## the fight stay gone while what they told is still to be found.

const SIZES := [Vector2i(1280, 720), Vector2i(2560, 1440)]
const LANGS := ["en", "nl"] # through the TranslationServer: the Language setting stays English in a check
const PANEL_W := 508.0 # settings: 520 wide, minus the scrollbar
const ADDRESS := "10.1.2.3:7777"

var _main: Node
var _menu: Node


func _ready() -> void:
	for lang: String in LANGS:
		TranslationServer.set_locale(lang)
		for size: Vector2i in SIZES:
			await _open(size)
			await _host_fits("%s %dx%d" % [lang, size.x, size.y])
	TranslationServer.set_locale("en")
	await _open(SIZES[0])
	await _corner()
	await _server_row()
	await _join_fields()
	await _settings()
	_lists()
	TranslationServer.set_locale("en")
	print("MENU TEXT CHECK: %s (%d fail)" % ["OK" if fails == 0 else "FAIL", fails])
	finish()


func _open(size: Vector2i) -> void:
	if _main:
		_main.queue_free()
		await get_tree().process_frame
	get_window().size = size
	await get_tree().process_frame
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().create_timer(1.2).timeout
	_menu = _main.get_node("CanvasLayer/Menu")


func _host_fits(tag: String) -> void:
	_menu.show_screen("mp")
	_menu.set_mp_tab(0)
	var footer := (_menu.get_node("Footer") as Control).get_global_rect()
	for o in _menu._map_opts:
		o.select(Maps.ORDER.find(&"quay")) # the map that has every mode
	for mode in Game.MODE_NAMES.size():
		_menu._mode_opts[0].select(mode)
		_menu._match_rows().on_choice_changed()
		await get_tree().create_timer(0.1).timeout
		var back := (_menu.get_node("Center/Mp/BackButton") as Control).get_global_rect()
		var top := (_menu.get_node("Center/Mp/Title") as Control).get_global_rect().position.y
		_ok(back.end.y <= footer.position.y and top >= 0.0, "%s Host %s: title at %.0f, Back ends at %.0f, footer at %.0f" % [
			tag, Game.mode_short_name(mode), top, back.end.y, footer.position.y])
		var hint := _menu._mode_hints[1] as Label
		_ok(hint.get_line_count() == 1 and hint.text.begins_with(Game.mode_name(mode)),
			"%s: one line says the mode and what wins it (%s; %.0f px of %.0f)" % [tag, hint.text, hint.get_theme_font("font").get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x, hint.size.x])


func _corner() -> void:
	var screen := (_menu as Control).get_global_rect()
	var pill := (_menu.get_node("VersionLabel") as Control).get_global_rect()
	_ok(screen.encloses(pill) and screen.end.x - pill.end.x <= 24.0 and screen.end.y - pill.end.y <= 24.0,
		"the version sits in the corner (%.0f, %.0f px off)" % [screen.end.x - pill.end.x, screen.end.y - pill.end.y])
	for id in ["home", "solo", "mp", "settings"]:
		_menu.show_screen(id)
		await get_tree().process_frame
		await get_tree().process_frame
		for b: Control in _menu.find_children("*", "BaseButton", true, false):
			if b.is_visible_in_tree() and b.get_global_rect().intersects(pill):
				_ok(false, "%s: %s runs under the version" % [id, b.name])


func _server_row() -> void:
	var rows := VBoxContainer.new()
	add_child(rows)
	var servers: MenuServers = _menu._mp_servers()
	servers.add_server_row(rows, "Friends", ADDRESS, false)
	servers.on_server_info(ADDRESS, {"v": Game.NET_VERSION, "players": 3, "max": 10, "map": "Quay", "mode": "TDM", "bots": 4, "build": "v9"}, 23, false)
	var status: Label = _menu._server_rows[ADDRESS].status
	_ok(status.text == "3/10 players · Quay · TDM", "a server row says who is there and what they play (%s)" % status.text)
	_ok(status.tooltip_text.contains(ADDRESS) and status.tooltip_text.contains("23 ms") and status.tooltip_text.contains("4 bots"),
		"address, ping and bots are in its tooltip (%s)" % status.tooltip_text)
	servers.on_server_info(ADDRESS, {"v": "0", "build": "v0.1"}, 23, false)
	_ok(status.text.contains("build 0.1"), "another version is still said in the row itself (%s)" % status.text)
	rows.free()
	_menu._server_rows.erase(ADDRESS)
	await get_tree().process_frame


## The longest address there is and the name of a new favourite: readable to the last character.
func _join_fields() -> void:
	_menu.show_screen("mp")
	_menu.set_mp_tab(1)
	for lang: String in LANGS:
		TranslationServer.set_locale(lang)
		for f in 3:
			await get_tree().process_frame
		for pair: Array in [[_menu.ip_edit, "255.255.255.255"], [_menu._fav_name, tr(_menu._fav_name.placeholder_text)]]:
			var edit: LineEdit = pair[0]
			var w := edit.get_theme_font("font").get_string_size(pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, edit.get_theme_font_size("font_size")).x
			var room := edit.size.x - edit.get_theme_stylebox("normal").get_minimum_size().x
			_ok(w <= room, "%s: %s fits its field (%.0f of %.0f px)" % [lang, pair[1], w, room])
	TranslationServer.set_locale("en")
	_menu.set_mp_tab(0)


func _settings() -> void:
	_menu.show_screen("settings")
	var panel: Node = _menu.settings_panel
	panel.show_tab(1)
	await get_tree().create_timer(0.3).timeout
	var hint := panel.get_parent().get_node("RowHint") as Label
	var back := panel.get_parent().get_node("BackButton") as Control
	_ok(hint.get_index() == back.get_index() - 1 and hint.is_visible_in_tree(), "the line about a row sits above Back")
	_ok(hint.text == "", "and it is empty until you are on a row")
	var before: float = panel.size.y
	(panel._scale as Control).grab_focus()
	_ok(hint.text.contains("3D"), "Render scale explains itself on focus (%s)" % hint.text)
	(panel._msaa as Control).grab_focus()
	_ok(hint.text == "", "Antialiasing has nothing to add")
	for lang: String in LANGS:
		TranslationServer.set_locale(lang)
		for page: Node in panel._pages:
			for strip in page.get_children():
				if strip.has_meta(SettingsHint.META):
					hint.say(str(strip.get_meta(SettingsHint.META)))
					if hint.get_line_count() > SettingsHint.LINES:
						_ok(false, "the sentence fits two lines (%s)" % hint.text)
	await _settings_fit(panel)
	TranslationServer.set_locale("en")
	panel.show_tab(1)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(is_equal_approx(panel.size.y, before), "the list does not move when the sentence changes")
	var box: CheckBox = panel._vsync
	var img := box.get_theme_icon("unchecked").get_image()
	_ok(img.get_pixel(0, 0).get_luminance() > 0.6 and img.get_pixel(0, 0).a > 0.9, "an empty checkbox has a bright edge")


## Every tab stays inside the panel in both languages, and no choice in a dropdown is cut short.
func _settings_fit(panel: ScrollContainer) -> void:
	for lang: String in LANGS:
		TranslationServer.set_locale(lang)
		for i in panel._pages.size():
			panel.show_tab(i)
			for f in 3:
				await get_tree().process_frame
			var need: float = (panel.get_node("Body") as Control).get_combined_minimum_size().x
			_ok(need <= PANEL_W, "%s: tab %s fits the panel (%.0f of %.0f px)" % [lang, panel._TABS[i], need, PANEL_W])
			if need > PANEL_W:
				for strip: Control in panel._pages[i].get_children():
					if strip.get_combined_minimum_size().x > PANEL_W:
						print("       too wide: ", strip.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
			for opt: OptionButton in panel._pages[i].find_children("*", "OptionButton", true, false):
				var font := opt.get_theme_font("font")
				var px := opt.get_theme_font_size("font_size")
				var room := opt.size.x - opt.get_theme_stylebox("normal").get_minimum_size().x - opt.get_theme_icon("arrow").get_width() - opt.get_theme_constant("h_separation")
				for k in opt.item_count:
					var said := tr(opt.get_item_text(k))
					var w := font.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
					if w > room:
						_ok(false, "%s: the choice %s fits its box (%.0f of %.0f px)" % [lang, said, w, room])


func _lists() -> void:
	var career := CareerView.new()
	add_child(career)
	career.stats = CareerStats.fresh()
	var names: Array = career.stat_lines().map(func(l: PackedStringArray) -> String: return l[0])
	_ok(names == ["Kills", "Deaths", "K/D", "Style earned"], "a new player sees no empty Career rows (%s)" % [names])
	career.queue_free()
