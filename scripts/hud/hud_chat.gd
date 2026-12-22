class_name HudChat
extends RefCounted
## Chat (part of the HUD): the chat box (T opens, Enter sends, Esc closes without unlocking the cursor)
## and the log above it: newest at the bottom, fading after 8 s. Who joined or left is a line in that same
## log (#596). The log ends above the HP corner and never grows into the streak column. The HUD owns the
## nodes from its scene and the key handling; this holds what happens to them.

const LOG_MAX := 6
const LOG_HOLD := 8.0 # s before a chat line fades
const LOG_HEIGHT := 156.0 # px: from the input box up to the streak column on the 720 px base screen
const _JOIN := Color(0.55, 0.92, 0.62)
const _LEAVE := Color(0.95, 0.6, 0.55)

var log: VBoxContainer
var input: LineEdit
## (name: String, team: int) -> Color: the HUD's team/FFA-aware name colour.
var name_color: Callable


func _init(log_box: VBoxContainer, input_box: LineEdit, colour: Callable) -> void:
	log = log_box
	input = input_box
	name_color = colour
	if log:
		log.minimum_size_changed.connect(_trim, CONNECT_DEFERRED)
	if input:
		input.visible = false
		input.text_submitted.connect(_on_submit)
		input.gui_input.connect(_on_gui_input)


## Player text must not become BBCode ([img], [font_size], …). [lb] is a literal "[".
static func bb_escape(s: String) -> String:
	return s.replace("[", "[lb]")


## Deferred focus so the T that opened chat is not typed into the box. Old lines light up again.
func open() -> void:
	Game.chat_open = true
	if input:
		input.visible = true
		input.text = ""
		input.call_deferred("grab_focus")
	if log:
		for c in log.get_children():
			(c as CanvasItem).modulate.a = 1.0


func close(send: bool) -> void:
	if send and input:
		Game.send_chat(input.text)
	Game.chat_open = false
	if input:
		input.release_focus()
		input.text = ""
		input.visible = false


func _on_submit(text: String) -> void:
	Game.send_chat(text)
	close(false)


func _on_gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_mouse"):
		close(false)
		input.get_viewport().set_input_as_handled()


## A chat line: the name in its team colour, then the text.
func add_message(n: String, team: int, text: String) -> void:
	var col: Color = (name_color.call(n, team) as Color).lightened(StandingLine.TEAM_LIFT)
	_add_line("[color=#%s]%s[/color]  %s" % [col.to_html(false), bb_escape(n), bb_escape(text)])


## "X joined (Team)" in green, "X left" in red, between the chat lines.
func add_presence(player_name: String, joined: bool, team: int) -> void:
	var line := ""
	if not joined:
		line = tr("%s left") % player_name
	elif Game.is_ffa():
		line = tr("%s joined") % player_name
	else:
		line = tr("%s joined  (%s)") % [player_name, tr(Game.TEAM_NAMES[clampi(team, 0, 1)])]
	_add_line("[color=#%s]%s[/color]" % [(_JOIN if joined else _LEAVE).to_html(false), bb_escape(line)])


func _add_line(bb: String) -> void:
	if log == null:
		return
	var row := RichTextLabel.new()
	row.bbcode_enabled = true
	row.fit_content = true
	row.scroll_active = false
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_font_size_override("normal_font_size", 16)
	row.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	row.add_theme_constant_override("outline_size", 5)
	row.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # #432: a name stays a name
	row.text = bb
	log.add_child(row)
	while log.get_child_count() > LOG_MAX:
		_drop_oldest()
	var tw := row.create_tween()
	tw.tween_interval(LOG_HOLD)
	tw.tween_property(row, "modulate:a", 0.0, 0.5)


func _drop_oldest() -> void:
	var old := log.get_child(0)
	log.remove_child(old)
	old.queue_free()


## Long lines wrap: once their height is known the oldest make room, so the log keeps its place.
func _trim() -> void:
	while log.get_child_count() > 1 and log.get_combined_minimum_size().y > LOG_HEIGHT:
		_drop_oldest()
