class_name MenuDailyCard
extends RefCounted
## #426: de kaart "DAILY TRIAL" op het home-scherm: de Trials-lijn van vandaag (Trials.daily_pick), de
## beste tijd van vandaag en START. Rechts naast de menukolom, op de plek van de "NEW HERE?"-kaart; staat
## die er nog (eerste start), dan hangt deze eronder. Een kind van het menu met de naam "DailyCard".
## #325: daaronder de STYLE TRIAL (30 s style op de gekozen map) met het record van die map en een eigen
## START ("StyleStart").
## #427/#428: als derde regel CAREER: kills en gehaalde uitdagingen, en OPEN ("CareerOpen") naar het
## Career-scherm (stats, uitdagingen, en daaronder de bewaarde clips). Niet in de Loadout-rij: een vijfde
## knop past daar niet binnen de kolom (16 px-letters, #485).
## Met Settings > Online leaderboards aan staat onder je eigen dagtijd het wereldrecord van vandaag
## ("WorldBest"), opgevraagd bij de master. Zonder master of antwoord blijft die regel leeg.

const NAME := "DailyCard"


static func build(menu: MainMenu) -> void:
	var pick := Trials.daily_pick(Trials.today())
	if pick.is_empty():
		return
	var panel := Control.new()
	panel.name = NAME
	panel.anchor_left = 0.66
	panel.anchor_right = 0.66
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -260
	panel.offset_right = 260
	var below_offer := menu.get_node_or_null("TutorialOffer") != null
	panel.offset_top = 116 if below_offer else -146
	panel.offset_bottom = 410 if below_offer else 148
	var card_box := CrystalStyle.new()
	card_box.fill = Color(0.05, 0.07, 0.10, 0.92)
	card_box.seam_side = CrystalStyle.Side.BOTTOM
	card_box.seam_color = CrystalStyle.ICE
	card_box.cuts = Vector4(18, 8, 18, 10)
	card_box.variant = 46
	var skin := PanelContainer.new()
	skin.name = "Skin"
	skin.set_anchors_preset(Control.PRESET_FULL_RECT)
	skin.add_theme_stylebox_override("panel", card_box)
	panel.add_child(skin)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 16)
	skin.add_child(pad)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	pad.add_child(rows)
	_section(rows, "DAILY TRIAL", "", "Start", func() -> void: menu.daily_pressed.emit(), menu)
	var best := rows.find_child("Best", true, false) as Label
	var world := Label.new()
	world.name = "WorldBest"
	world.add_theme_font_size_override("font_size", 14)
	world.add_theme_color_override("font_color", Color(0.95, 0.8, 0.45)) # goud, zoals de wereld-ghost
	world.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	world.clip_text = true
	world.visible = false
	best.add_sibling(world)
	rows.add_child(HSeparator.new())
	# #325: de style-trial op de map die in het menu gekozen is.
	_section(rows, "STYLE TRIAL", "Style", "StyleStart", func() -> void: menu.style_pressed.emit(), menu)
	rows.add_child(HSeparator.new())
	# #428: stats, uitdagingen en (#427) de bewaarde killcams.
	_section(rows, "CAREER", "Career", "CareerOpen", func() -> void: menu.show_screen("career"), menu, "OPEN")
	menu.add_child(panel)
	refresh(menu)


## Eén regel van de kaart: titel, twee tekstregels (`<prefix>Line`, `<prefix>Best`) en een START-knop.
static func _section(parent: Control, title_text: String, prefix: String, button_name: String, on_press: Callable,
		menu: MainMenu, button_text := "START") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.93, 0.96, 1.0))
	col.add_child(title)
	var line := Label.new()
	line.name = prefix + "Line"
	line.add_theme_font_size_override("font_size", 16)
	line.add_theme_color_override("font_color", Color(0.78, 0.84, 0.9))
	col.add_child(line)
	var best := Label.new()
	best.name = prefix + "Best"
	best.add_theme_font_size_override("font_size", 14)
	best.add_theme_color_override("font_color", Color(0.65, 0.72, 0.8))
	col.add_child(best)
	var start := Button.new()
	start.name = button_name
	start.text = button_text
	start.theme_type_variation = &"MenuButtonBig"
	start.custom_minimum_size = Vector2(150, 0)
	start.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(start)
	start.pressed.connect(func() -> void:
		menu.get_node("Center/Home/SoloButton").grab_focus() # de kaart verdwijnt met home (#498)
		on_press.call())


## De tekst van vandaag. Het menu roept dit aan bij elke terugkeer naar home: na een run is er een tijd,
## en na middernacht een andere lijn.
static func refresh(menu: MainMenu) -> void:
	var panel := menu.get_node_or_null(NAME)
	if panel == null:
		return
	var date := Trials.today()
	var pick := Trials.daily_pick(date)
	if pick.is_empty():
		return
	var map_id := StringName(pick["map"])
	var lines := Trials.load_lines(map_id)
	var line_name := String((lines[int(pick["line"])] as Dictionary).get("name", "")) if int(pick["line"]) < lines.size() else ""
	(panel.find_child("Line", true, false) as Label).text = "%s · %s" % [Maps.display_name(map_id), line_name]
	var ms := Trials.daily_best(date)
	(panel.find_child("Best", true, false) as Label).text = (menu.tr("Best today %s") % Trials.format_ms(ms)) if ms > 0 else menu.tr("No time today yet")
	_ask_world(menu, panel, date, pick)
	var style_map := Trials.course_map(menu.selected_map())
	(panel.find_child("StyleLine", true, false) as Label).text = menu.tr("%s · %d s, land combos on targets") % [
		Maps.display_name(style_map), int(Trials.STYLE_TIME)]
	var pts := Trials.style_best(style_map)
	(panel.find_child("StyleBest", true, false) as Label).text = (menu.tr("Best %s style") % Trials.format_points(pts)) if pts > 0 else menu.tr("No score yet")
	var career := CareerStats.load_stats()
	var kills := CareerStats.total_kills(career)
	(panel.find_child("CareerLine", true, false) as Label).text = menu.tr("%d kill%s  ·  %d / %d challenges") % [
		kills, "" if kills == 1 else "s", CareerStats.completed_count(career), CareerStats.CHALLENGES.size()]
	var n := KillcamClips.list().size()
	(panel.find_child("CareerBest", true, false) as Label).text = menu.tr("Stats, challenges and %d saved clip%s") % [
		n, "" if n == 1 else "s"]


## Het wereldrecord van vandaag bij de master opvragen. Een ouder antwoord (vorige refresh, andere dag)
## telt niet: de kaart onthoudt welk verzoek het laatste was.
static func _ask_world(menu: MainMenu, panel: Node, date: String, pick: Dictionary) -> void:
	var label := panel.find_child("WorldBest", true, false) as Label
	if label == null:
		return
	if not TrialsOnline.enabled():
		label.visible = false
		return
	var gen := int(panel.get_meta("world_gen", 0)) + 1
	panel.set_meta("world_gen", gen)
	var req := {"op": "board", "map": String(pick["map"]), "line": int(pick["line"]), "daily": date,
		"id": TrialsOnline.player_id()}
	# #554: the reply can come after the menu is gone (a match started first). A lambda that captured the
	# nodes themselves then logs "Lambda capture ... was freed"; ids are looked up only when it answers.
	var label_id := label.get_instance_id()
	var panel_id := panel.get_instance_id()
	var menu_id := menu.get_instance_id()
	Game.master.request(req, func(r: Dictionary) -> void:
		var l := instance_from_id(label_id) as Label
		var p := instance_from_id(panel_id) as Node
		var m := instance_from_id(menu_id) as Node
		if l == null or p == null or m == null or int(p.get_meta("world_gen", 0)) != gen:
			return
		l.text = world_text(m, r)
		l.visible = l.text != "")


## "World record 0:39.8 Zed", "World: no times yet", of leeg als de master niet antwoordde.
static func world_text(menu: Node, reply: Dictionary) -> String:
	if not bool(reply.get("ok", false)):
		return ""
	var top: Array = reply.get("top", [])
	var world := menu.tr("World")
	if top.is_empty():
		return menu.tr("%s: no times yet") % world
	var first: Dictionary = top[0]
	return menu.tr("%s record %s") % [world, "%s %s" % [Trials.format_ms(int(first.get("ms", 0))),
		MasterLink.clean_label(first.get("n", ""), "Player")]]


static func start_button(menu: MainMenu) -> Button:
	var panel := menu.get_node_or_null(NAME)
	return panel.find_child("Start", true, false) as Button if panel else null


static func style_button(menu: MainMenu) -> Button:
	var panel := menu.get_node_or_null(NAME)
	return panel.find_child("StyleStart", true, false) as Button if panel else null


static func career_button(menu: MainMenu) -> Button:
	var panel := menu.get_node_or_null(NAME)
	return panel.find_child("CareerOpen", true, false) as Button if panel else null


## ← gaat terug naar de laatste knop van de Loadout-rij, ↑ naar de NEW HERE-kaart als die er staat, ↓ naar
## de START van de style-trial en dan naar OPEN van Career (en vandaar ↑ terug); verder blijft de focus staan. Sluit de NEW HERE-kaart,
## dan wijst de rij hierheen (rewire).
static func wire_focus(menu: MainMenu, row_last: Button) -> void:
	var start := start_button(menu)
	if start == null or row_last == null:
		return
	var style := style_button(menu)
	var clips := career_button(menu)
	start.focus_neighbor_left = start.get_path_to(row_last)
	start.focus_neighbor_right = start.get_path_to(start)
	start.focus_neighbor_bottom = start.get_path_to(style if style != null else start)
	if style != null:
		style.focus_neighbor_left = style.get_path_to(row_last)
		style.focus_neighbor_right = style.get_path_to(style)
		style.focus_neighbor_bottom = style.get_path_to(clips if clips != null else style)
		style.focus_neighbor_top = style.get_path_to(start)
		if clips != null:
			clips.focus_neighbor_left = clips.get_path_to(row_last)
			clips.focus_neighbor_right = clips.get_path_to(clips)
			clips.focus_neighbor_bottom = clips.get_path_to(clips)
			clips.focus_neighbor_top = clips.get_path_to(style)
	var offer: Button = menu._tutorial_start()
	start.focus_neighbor_top = start.get_path_to(offer if offer != null and offer.is_visible_in_tree() else start)
	if offer != null:
		offer.focus_neighbor_bottom = offer.get_path_to(start)


## De NEW HERE-kaart is weg: de rij en de dagkaart wijzen niet langer naar zijn verborgen START.
static func rewire_after_offer(menu: MainMenu) -> void:
	var start := start_button(menu)
	var row_last := menu.get_node_or_null("Center/Home/LoadoutRow/TutorialButton") as Button
	if start == null or row_last == null:
		return
	row_last.focus_neighbor_right = row_last.get_path_to(start)
	start.focus_neighbor_top = start.get_path_to(start)
