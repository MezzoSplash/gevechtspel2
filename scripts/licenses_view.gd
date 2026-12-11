class_name LicensesView
extends Control
## #135: het licentie- en creditscherm. Toont LICENSES.txt, het bestand dat met de build meegaat,
## in een scrollbaar paneel bovenop het menu of het pauzemenu. Sluit met BACK of Esc.
##
## Waarom dit scherm en geen los bestand alleen: in een export zit LICENSES.txt in de pck en ziet een
## speler of reviewer hem nergens. Dit scherm leest hetzelfde bestand uit res://, dus de tekst is één
## bron: wat je hier leest is precies wat er in de build zit.
##
## Het scherm is één Control die zich aan de CanvasLayer van het menu hangt, niet aan het
## instellingenpaneel: dat paneel scrolt en zou het scherm meenemen. Zo werkt het in het hoofdmenu en
## in het pauzemenu met dezelfde code.
##
## Het paneel is bewust dekkend: het menu erachter (tabs, rijen, een tweede BACK) mag niet door de
## tekst heen schemeren.

signal closed

const THEME := "res://ui/menu_theme.tres"
const TEXT_PATH := "res://LICENSES.txt"
const PANEL_MAX := Vector2(1040.0, 840.0)
const EDGE := 40.0

var _panel: PanelContainer
var _back: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # ook in het pauzemenu (de boom staat dan stil)
	theme = load(THEME) as Theme
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 100 # boven de menu-elementen, ook als de CanvasLayer zijn kinderen anders zou sorteren
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_layout()
	resized.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	_back.grab_focus.call_deferred()


func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	# Volledig dekkend, niet bijna: Godot mengt lineair, dus 8% transparant laat nog ~30% sRGB van het
	# menu zien. Een licentiescherm hoort rustig te lezen, niet te mengen met de knoppen erachter.
	dim.color = Color(0.02, 0.026, 0.038, 1.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = PANEL_MAX
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.055, 0.07, 0.10, 1.0)
	box.border_color = Color(0.55, 0.78, 0.95, 0.45)
	box.set_border_width_all(1)
	box.set_corner_radius_all(10)
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	_panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)

	var title := Label.new()
	title.text = "LICENSES AND CREDITS"
	title.add_theme_font_override("font", CrystalUi.light_font())
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.93, 0.95, 0.97))
	col.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	var text := RichTextLabel.new()
	text.name = "Text"
	text.text = _licenses_text()
	text.fit_content = true
	text.scroll_active = false
	text.custom_minimum_size = Vector2(940, 0)
	text.add_theme_font_size_override("normal_font_size", 17)
	text.add_theme_color_override("default_color", Color(0.86, 0.89, 0.93))
	scroll.add_child(text)

	_back = Button.new()
	_back.name = "BackButton"
	_back.text = "BACK"
	_back.custom_minimum_size = Vector2(180, 46)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_back.pressed.connect(close)
	col.add_child(_back)


## Het paneel wordt zelf geplaatst: een CenterContainer onder een CanvasLayer centert niet betrouwbaar
## (die heeft geen Control-ouder om zich aan te meten), dus rekenen we de maat hier uit.
func _layout() -> void:
	if _panel == null:
		return
	# De viewport-maat, niet die van dit Control: bij de eerste _ready is onze eigen rect nog niet
	# uitgemeten, en dan zou het paneel met een halve maat op 0,0 belanden.
	var vp := get_viewport_rect().size
	# Onszelf ook echt op de viewport zetten: een Control onder een CanvasLayer krijgt zijn rect niet
	# altijd van de anchors (dan blijft de dim een hoekje en schemert het menu erlangs).
	if size != vp:
		size = vp
	position = Vector2.ZERO
	var room := vp - Vector2(EDGE, EDGE) * 2.0
	var want := Vector2(minf(PANEL_MAX.x, room.x), minf(PANEL_MAX.y, room.y))
	_panel.size = want
	_panel.position = (vp - want) * 0.5


## Het licentietekst uit de build. Ontbreekt het bestand (bijv. een kale checkout zonder export),
## dan blijft het scherm werken met de namen die er echt in zitten.
func _licenses_text() -> String:
	if FileAccess.file_exists(TEXT_PATH):
		var f := FileAccess.open(TEXT_PATH, FileAccess.READ)
		if f != null:
			var body := f.get_as_text().strip_edges()
			if body != "":
				return body
	return "LICENSES\n\nGodot Engine 4.7 (MIT), discord-rich-presence-godot (MIT), Piper voice (MIT model, public-domain training data).\n\nWeapons: Pizdover and sqorchtech. SMG and RC-XD: sqorchtech. Sounds: The Free Firearm Sound Library and Kenney (CC0).\n\nThe full notices file (LICENSES.txt) is missing from this build."


func close() -> void:
	closed.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
