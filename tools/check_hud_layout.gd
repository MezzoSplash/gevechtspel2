extends "res://tools/_check_base.gd"
## HUD layout: nothing in the top-centre column or the bottom stack may sit on top of another
## element, at every logical screen size the project can be stretched to.
## Regression guard: the streak column overlapped the minimap under 1080p, the standing line and the
## streak popup overlapped the match clock, the notice overlapped the RELOAD line, and the presence
## feed ran into the streak popup.


func _ready() -> void:
	for sz in [Vector2(1920, 1080), Vector2(1280, 720), Vector2(1600, 1000), Vector2(1280, 800)]: # 1280×800: Steam Deck (#430)
		await _check_size(sz)
	await _check_ctf_stack()
	print("HUD LAYOUT CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _check_size(sz: Vector2) -> void:
	print("-- %dx%d" % [sz.x, sz.y])
	var hud := await _live_hud(sz, Game.MODE_FFA)
	var rects := {}
	for n in ["Timer", "FfaStanding", "StreakPopup", "Minimap", "StreakSlots", "ChatLog",
			"Bottom/Notice", "Bottom/Reloading", "Speed", "HpCorner/HpWrap", "WeaponCorner/Weapons", "Fps", "KillFeed"]:
		var c := hud.get_node_or_null(n) as Control
		if c == null:
			_ok(false, "%s exists" % n)
			continue
		rects[n] = c.get_global_rect()
	# Playtest: the round-start countdown sat right on the crosshair. It lives above it, under the
	# top column, and keeps a gap to the screen centre where you aim.
	var cd := (hud.get_node("Countdown") as Control).get_global_rect()
	var mid := sz * 0.5
	_ok(cd.end.y < mid.y - 60.0, "countdown above the crosshair, with a gap (%s)" % cd)
	for n in ["Timer", "FfaStanding", "StreakPopup"]:
		if rects.has(n):
			_ok(not cd.intersects(rects[n]), "countdown clear of %s (%s / %s)" % [n, cd, rects[n]])
	_ok(cd.position.y >= 0.0, "countdown inside the screen")
	# Top-centre column, top to bottom: clock, standing line, streak/flag popup.
	_ok(not _hit(rects, "Timer", "FfaStanding"), "clock clear of the standing line")
	_ok(not _hit(rects, "FfaStanding", "StreakPopup"), "standing line clear of the streak popup")
	_ok(not _hit(rects, "Timer", "StreakPopup"), "clock clear of the streak popup")
	_ok(rects["Timer"].end.y <= rects["FfaStanding"].position.y + 0.5, "standing line below the clock")
	# Left column, top to bottom: minimap, streak slots, chat log.
	_ok(not _hit(rects, "Minimap", "StreakSlots"), "streak column clear of the minimap")
	_ok(not _hit(rects, "StreakSlots", "ChatLog"), "streak column clear of the chat log")
	# The perf overlay carries up to five lines in Full mode; every mode must clear the rest.
	for mode in range(1, Game.PERF_NAMES.size()):
		Game.perf_overlay = mode
		hud._apply_hud_settings()
		await get_tree().process_frame
		var fr := (hud.get_node("Fps") as Control).get_global_rect()
		_ok(sz.x >= fr.end.x and sz.y >= fr.end.y, "perf overlay mode %d inside the screen (%s)" % [mode, fr])
		_ok(not fr.intersects((hud.get_node("WeaponCorner/Weapons") as Control).get_global_rect()), "perf overlay mode %d clear of the weapon boxes" % mode)
		# #596: with real text, the first line is on screen and the kill feed starts under the last.
		for net: bool in [false, true]:
			Game.show_net = net
			hud.fps_label.text = hud._perf_text()
			PerfOverlay.make_room(hud.fps_label, hud.kill_feed)
			await get_tree().process_frame
			fr = hud.fps_label.get_global_rect()
			_ok(fr.position.y >= 0.0 and fr.position.x >= 0.0, "perf overlay mode %d, net %s: starts on screen (%s)" % [mode, net, fr])
			_ok(hud.kill_feed.get_global_rect().position.y >= fr.end.y, "perf overlay mode %d, net %s: kill feed under it" % [mode, net])
		Game.show_net = false
	Game.perf_overlay = 3
	hud._apply_hud_settings()
	await get_tree().process_frame
	# The FPS/perf overlay is a block in the bottom-right corner: it must clear the chat,
	# the weapon boxes and the kill feed.
	_ok(not _hit(rects, "Fps", "ChatLog"), "perf overlay clear of the chat log")
	_ok(not _hit(rects, "Fps", "WeaponCorner/Weapons"), "perf overlay clear of the weapon boxes")
	_ok(not _hit(rects, "Fps", "KillFeed"), "perf overlay clear of the kill feed")
	# #364: the network line shares that label, and it has to work with the perf overlay off — the
	# switch decides whether the line exists, not the perf level. Checked at every size because the
	# label grows a line instead of replacing one.
	var was_net := Game.show_net
	Game.perf_overlay = 0
	Game.show_net = true
	hud._apply_hud_settings()
	for i in 2:
		await get_tree().process_frame
	var lab := hud.get_node("Fps") as Control
	_ok(lab.visible, "net line shows the label with the perf overlay off")
	var nr := lab.get_global_rect()
	_ok(sz.x >= nr.end.x and sz.y >= nr.end.y, "net line inside the screen (%s)" % nr)
	_ok(not nr.intersects((hud.get_node("WeaponCorner/Weapons") as Control).get_global_rect()), "net line clear of the weapon boxes")
	Game.show_net = was_net
	Game.perf_overlay = 3
	hud._apply_hud_settings()
	for i in 2:
		await get_tree().process_frame
	# #483: Notice en RELOAD zijn tijdelijk verborgen; zet ze aan met tekst en toets ze dan echt,
	# anders wordt die overlap nooit getest.
	var notice := hud.get_node_or_null("Bottom/Notice") as Control
	var reload := hud.get_node_or_null("Bottom/Reloading") as Control
	if notice:
		notice.visible = true
	if reload:
		(reload as Label).text = "RELOAD"
		reload.visible = true
	for _i in 4:
		await get_tree().process_frame
	var rows := ["Bottom/Notice", "Bottom/Reloading", "Speed", "HpCorner/HpWrap", "WeaponCorner/Weapons"]
	for i in rows.size():
		for j in range(i + 1, rows.size()):
			var a := hud.get_node_or_null(rows[i]) as Control
			var b := hud.get_node_or_null(rows[j]) as Control
			if a == null or b == null:
				continue
			var ra := a.get_global_rect()
			var rb := b.get_global_rect()
			_ok(not ra.intersects(rb), "%s clear of %s (%s / %s)" % [rows[i], rows[j], ra, rb])
	# (Notice/RELOAD blijven aan tot na de combo-check hieronder.)
	# The combo meter sits above the bottom stack at every size (#speed meter: the stack grew a row).
	hud._on_combo_changed(1200, 3.5, 3.0, "SURF  WALLRUN  DIVE", "build", 0)
	for i in 2:
		await get_tree().process_frame
	hud._place_combo()
	await get_tree().process_frame
	var combo := hud.combo_meter.get_global_rect()
	for n in ["Bottom/Notice", "Bottom/Reloading", "Speed", "HpCorner/HpWrap", "WeaponCorner/Weapons"]:
		_ok(not combo.intersects(rects[n]), "combo meter clear of %s (%s / %s)" % [n, combo, rects[n]])
	_ok(combo.position.y > sz.y * 0.5, "combo meter stays below the crosshair (%s)" % combo)
	if notice:
		notice.visible = false
	if reload:
		reload.visible = false
	for n in rects:
		var r: Rect2 = rects[n]
		var inside := r.position.x >= -0.5 and r.position.y >= -0.5 \
			and r.end.x <= sz.x + 0.5 and r.end.y <= sz.y + 0.5
		_ok(inside, "%s inside the screen (%s)" % [n, r])
	hud.get_parent().queue_free()
	await get_tree().process_frame


## CTF at its fullest: the score, both flags away, Overdrive's timer; the popup hangs under all of it.
func _check_ctf_stack() -> void:
	print("-- CTF top stack")
	var hud := await _live_hud(Vector2(1920, 1080), Game.MODE_CTF)
	var timer := (hud.get_node("Timer") as Control).get_global_rect()
	Game.flags = [{"state": Objective.DROPPED, "carrier": 0, "drop_t": 9.0}, {"state": Objective.DROPPED, "carrier": 0, "drop_t": 4.0}]
	hud._standing.refresh(1)
	hud.show_overdrive(5.0)
	await get_tree().process_frame
	hud._standing.stack(hud.popup_control(), hud.trick, null)
	await get_tree().process_frame
	var standing := (hud.get_node_or_null("FfaStanding") as Control).get_global_rect()
	_ok(hud._standing.text.split("\n").size() == 4, "score, two flags and the timer (%s)" % hud._standing.text.c_escape())
	_ok(timer.end.y <= standing.position.y + 0.5, "CTF status block below the clock (%s / %s)" % [timer, standing])
	_ok(hud.popup_control().get_global_rect().position.y >= standing.end.y, "CTF popup below the status block")
	Game.flags = []
	hud.get_parent().queue_free()
	await get_tree().process_frame


func _live_hud(sz: Vector2, mode: int) -> Hud:
	Game.mode = mode
	# The popup and the standing line need a real HUD in a real rect.
	var root := Control.new()
	root.size = sz
	add_child(root)
	var hud: Hud = (load("res://scenes/hud.tscn") as PackedScene).instantiate()
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud._local_peer_id = 1
	var timer := hud.get_node("Timer") as Label
	timer.visible = true
	timer.text = "10:00"
	hud.show_notice("Clip saved")
	hud.show_popup("UAV", Color.GOLD, "Bot 3", 0)
	hud.set_reloading(true)
	hud.set_grenades(2, 1)
	hud.speed_meter.visible = true # normally only with a live local pawn
	hud.set_process(false) # keep the meter shown: _process would hide it without a pawn
	hud._standing.refresh(1)
	hud._standing.stack(hud.popup_control(), hud.trick, null)
	for i in 3:
		await get_tree().process_frame
	return hud


func _hit(rects: Dictionary, a: String, b: String) -> bool:
	if not rects.has(a) or not rects.has(b):
		return false
	return (rects[a] as Rect2).intersects(rects[b] as Rect2)
