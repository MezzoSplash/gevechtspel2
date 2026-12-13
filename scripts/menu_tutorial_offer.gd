class_name MenuTutorialOffer
extends RefCounted
## #429/#317: the one-time "NEW HERE?" card on the home screen that offers the movement tutorial.
## Skipping is allowed and remembered in user://tutorial.cfg (`Tutorial.mark_seen`). Split out of
## `scripts/menu.gd` as a pure move: the body is the old `MainMenu._offer_tutorial` with the menu passed
## in; the card is still a child of the menu named "TutorialOffer", which the menu and the checks find.


static func build(menu: MainMenu) -> void:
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
		MenuDailyCard.rewire_after_offer(menu) # #426
		menu.get_node("Center/Home/SoloButton").grab_focus() # #498
		menu.tutorial_pressed.emit())
	later.pressed.connect(func() -> void:
		Tutorial.mark_seen() # niet meer spontaan aanbieden
		panel.visible = false
		MenuDailyCard.rewire_after_offer(menu) # #426
		# #498: de focus stond op de nu verborgen knop, dus een controller zat vast op home.
		menu.get_node("Center/Home/SoloButton").grab_focus())
	menu.add_child(panel)
