class_name SettingsHint
extends Label
## #596: one short sentence about the settings row you are on, under the list and above Back. It takes the
## place of the paragraphs at the end of each tab, which nobody could match to a row. The two lines are
## always reserved, so the list never moves under the mouse.
##
## A row gets its sentence from SettingsWidgets.row(); a row that explains itself has none.

const LINES := 2
const HEIGHT := 46.0
const META := &"settings_hint"


func _init() -> void:
	name = "RowHint"
	theme_type_variation = &"HintLabel"
	add_theme_color_override("font_color", SettingsWidgets.HINT)
	add_theme_font_size_override("font_size", 16)
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	max_lines_visible = LINES
	custom_minimum_size = Vector2(500, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Follows every row under `page`: mouse over it, or focus on one of its controls.
func watch(page: Node) -> void:
	for strip in page.get_children():
		if strip.has_meta(META):
			_follow(strip, str(strip.get_meta(META)))


func _follow(node: Node, sentence: String) -> void:
	var c := node as Control
	if c != null and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		c.mouse_entered.connect(say.bind(sentence))
		c.focus_entered.connect(say.bind(sentence))
	for child in node.get_children(true): # a SpinBox keeps its text field as an internal child
		if not child is Window:
			_follow(child, sentence)


func say(sentence: String) -> void:
	text = sentence
