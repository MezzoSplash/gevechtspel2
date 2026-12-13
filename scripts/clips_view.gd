class_name ClipsView
extends VBoxContainer
## Main menu → Clips (#427): the saved killcams, newest first. Per clip: PLAY (the same killcam player,
## in the clip's own map), VIDEO (a second copy of the game renders it with Godot's Movie Maker; ffmpeg
## makes an mp4 of it when it is installed) and DELETE (press twice). A clip from another version or of a
## map that is gone is listed with the reason and cannot be played.

signal back_pressed
signal play_pressed(path: String)

const TEXT := Color(0.93, 0.94, 0.97)
const TEXT_DIM := Color(0.62, 0.66, 0.72)
const WARN := Color(1.0, 0.52, 0.42)
const POLL := 0.5

var _title: Label
var _intro: Label
var _scroll: ScrollContainer
var _list: VBoxContainer
var _status: Label
var _back: Button
var _rows: Array[Dictionary] = [] # the list as shown: KillcamClips.list rows + their buttons
var _jobs := {} # clip path -> {"stage": "movie" | "mp4", "pid": int}
var _armed := "" # the clip whose DELETE was pressed once
var _poll_t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(760, 0)
	add_theme_constant_override("separation", 10)
	_build()
	refresh()


func _build() -> void:
	var top := Control.new()
	top.name = "TopBand"
	top.custom_minimum_size = Vector2(0, 16)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_title = Label.new()
	_title.name = "Title"
	_title.text = "CLIPS"
	_title.add_theme_font_size_override("font_size", 28)
	add_child(_title)
	_intro = Label.new()
	_intro.name = "Intro"
	_intro.add_theme_font_size_override("font_size", 14)
	_intro.add_theme_color_override("font_color", TEXT_DIM)
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_intro)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.custom_minimum_size = Vector2(0, 300)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	_scroll.add_child(_list)
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_size_override("font_size", 14)
	_status.add_theme_color_override("font_color", TEXT_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_back = Button.new()
	_back.name = "BackButton"
	CrystalUi.back_button(_back)
	_back.pressed.connect(func() -> void: back_pressed.emit())
	add_child(_back)


## Rebuilds the list from disk. Called when the screen opens and after every change.
func refresh() -> void:
	_intro.text = tr("Saved killcams. Press %s during the final killcam, or right after it, to keep one.") \
		% Game.binding_text("save_clip")
	var focus_path := ""
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for r in _rows:
		for k in ["play", "video", "delete"]:
			if r[k] == fo:
				focus_path = str(r.path) + ":" + k
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	var found := KillcamClips.list()
	if found.is_empty():
		var none := Label.new()
		none.name = "Empty"
		none.text = "No clips yet."
		none.add_theme_color_override("font_color", TEXT_DIM)
		_list.add_child(none)
	for d in found:
		_rows.append(_make_row(d))
	_wire_focus()
	if focus_path != "":
		for r in _rows:
			for k in ["play", "video", "delete"]:
				if str(r.path) + ":" + k == focus_path and (r[k] as Button).is_visible_in_tree():
					(r[k] as Button).grab_focus()


func rows() -> Array[Dictionary]:
	return _rows


func first_button() -> Control:
	for r in _rows:
		if not (r.play as Button).disabled:
			return r.play
	return _back


func _make_row(d: Dictionary) -> Dictionary:
	var path := str(d.path)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", CrystalUi.shard(Vector4(0, 8, 0, 8), 0, false,
		CrystalStyle.Side.LEFT, CrystalStyle.ICE if str(d.error) == "" else CrystalUi.MUTE, 1.0, Vector2(14, 8)))
	_list.add_child(panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	panel.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var t := Label.new()
	t.text = str(d.title)
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", TEXT)
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.clip_text = true
	v.add_child(t)
	var s := Label.new()
	s.text = str(d.sub)
	s.add_theme_font_size_override("font_size", 13)
	s.add_theme_color_override("font_color", TEXT_DIM if str(d.error) == "" else WARN)
	v.add_child(s)
	var play := _button("PLAY")
	play.disabled = str(d.error) != ""
	play.pressed.connect(func() -> void: play_pressed.emit(path))
	h.add_child(play)
	var video := _button(_video_text(path, str(d.video)))
	video.disabled = str(d.error) != "" or _jobs.has(path)
	video.pressed.connect(_on_video.bind(path))
	h.add_child(video)
	var del := _button("SURE?" if _armed == path else "DELETE")
	del.pressed.connect(_on_delete.bind(path))
	h.add_child(del)
	return {"path": path, "error": str(d.error), "video_file": str(d.video), "panel": panel,
		"title": t, "sub": s, "play": play, "video": video, "delete": del}


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = &"MenuButtonBig"
	b.add_theme_font_size_override("font_size", 14)
	b.custom_minimum_size = Vector2(104, 40)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _video_text(path: String, video: String) -> String:
	if _jobs.has(path):
		return "RENDERING…" if str(_jobs[path].stage) == "movie" else "MP4…"
	return "SHOW VIDEO" if video != "" else "VIDEO"


## Up/down moves between clips in the same column; the last row goes down to BACK.
func _wire_focus() -> void:
	for i in _rows.size():
		var r := _rows[i]
		for k in ["play", "video", "delete"]:
			var b: Button = r[k]
			var up: Control = (_rows[i - 1][k] as Control) if i > 0 else b
			var down: Control = (_rows[i + 1][k] as Control) if i + 1 < _rows.size() else _back
			b.focus_neighbor_top = b.get_path_to(up)
			b.focus_neighbor_bottom = b.get_path_to(down)
	if not _rows.is_empty():
		_back.focus_neighbor_top = _back.get_path_to(_rows[_rows.size() - 1].play)


func _on_delete(path: String) -> void:
	if _armed != path:
		_armed = path
		refresh()
		return
	_armed = ""
	KillcamClips.remove(path)
	_status.text = "Clip deleted."
	refresh()
	if is_visible_in_tree():
		first_button().grab_focus()


func _on_video(path: String) -> void:
	_armed = ""
	for r in _rows:
		if str(r.path) == path and str(r.video_file) != "":
			OS.shell_show_in_file_manager(ProjectSettings.globalize_path(str(r.video_file)))
			return
	var pid := KillcamClips.start_export(path)
	if pid <= 0:
		_status.text = "Could not start the video export."
		return
	_jobs[path] = {"stage": "movie", "pid": pid}
	_status.text = "Rendering the video in a second window. It closes by itself when it is done."
	refresh()


func _process(delta: float) -> void:
	if _jobs.is_empty():
		return
	_poll_t -= delta
	if _poll_t > 0.0:
		return
	_poll_t = POLL
	for path in _jobs.keys():
		var job: Dictionary = _jobs[path]
		if OS.is_process_running(int(job.pid)):
			continue
		_jobs.erase(path)
		var avi := KillcamClips.video_path(path)
		if str(job.stage) == "movie":
			if not FileAccess.file_exists(avi):
				_status.text = "The video export failed."
				continue
			var pid := KillcamClips.start_mp4(path)
			if pid > 0:
				_jobs[path] = {"stage": "mp4", "pid": pid}
				_status.text = "Converting to mp4…"
				continue
			_status.text = tr("Video saved (AVI): %s") % ProjectSettings.globalize_path(avi)
		else:
			var mp4 := KillcamClips.mp4_path(path)
			if FileAccess.file_exists(mp4):
				DirAccess.remove_absolute(avi)
				_status.text = tr("Video saved: %s") % ProjectSettings.globalize_path(mp4)
			else:
				_status.text = tr("Video saved (AVI): %s") % ProjectSettings.globalize_path(avi)
	refresh()
