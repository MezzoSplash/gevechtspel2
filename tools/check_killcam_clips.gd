extends Node
## #427: killcam-clips bewaren, teruglezen en terugkijken.
## - Tijdens de final killcam bewaart de save-toets (K) de replay in user://clips; een tweede druk maakt
##   geen tweede bestand; na de replay kan het nog SAVE_AFTER seconden, daarna niet meer.
## - Het bestand terugleest is precies de clip die speelde (frames, events, meta, t_kill, info).
## - Een clip van een andere versie, van een onbekende map of een kapot bestand wordt geweigerd met een
##   reden, en staat zo in de lijst (PLAY uit).
## - Menu → Clips → PLAY speelt de clip in zijn eigen map met de killcam-speler; Esc gaat terug naar Clips.
## - DELETE vraagt één keer "SURE?" en verwijdert dan clip en video.
## - --play-clip en de exportargumenten voor --write-movie.
## Raakt de echte clips niet: KillcamClips.folder wijst tijdens de check naar user://clips_check.
##   godot --headless --path . res://tools/check_killcam_clips.tscn   → "KILLCAM CLIPS CHECK: OK"
const SCRATCH := "user://clips_check"
var fails := 0
var checks := 0


func _ok(c: bool, msg: String) -> void:
	checks += 1
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _wipe() -> void:
	var da := DirAccess.open(SCRATCH)
	if da == null:
		return
	for f in da.get_files():
		DirAccess.remove_absolute(SCRATCH.path_join(f))
	DirAccess.remove_absolute(SCRATCH)


func _files() -> PackedStringArray:
	var da := DirAccess.open(SCRATCH)
	var out := PackedStringArray()
	if da:
		for f in da.get_files():
			if f.get_extension() == KillcamClips.EXT:
				out.append(f)
	return out


func _press(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	var u := InputEventAction.new()
	u.action = action
	u.pressed = false
	Input.parse_input_event(u)
	await get_tree().process_frame


func _write_var(path: String, v: Variant) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_var(v, false)
	f.close()


func _ready() -> void:
	_wipe()
	KillcamClips.folder = SCRATCH
	await _run()
	_wipe()
	KillcamClips.folder = KillcamClips.DIR
	print("KILLCAM CLIPS CHECK: %s (%d checks, %d failures)" % ["OK" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)


func _run() -> void:
	# 0. de toets en de startargumenten
	_ok(InputMap.has_action("save_clip"), "save_clip bestaat als actie")
	_ok(Game.binding_text("save_clip") == "K", "save_clip zit standaard op K (nu %s)" % Game.binding_text("save_clip"))
	var rebind := false
	for pair in Game.REBIND_ACTIONS:
		rebind = rebind or pair[0] == "save_clip"
	_ok(rebind, "save_clip staat in de herbindbare toetsen")
	_ok(str(LaunchArgs.parse(PackedStringArray(["--play-clip", "/tmp/a.gsclip"])).play_clip) == "/tmp/a.gsclip",
		"--play-clip FILE komt in de startargumenten")
	var ea := KillcamClips.export_args("user://clips/x.gsclip")
	var ea_s := " ".join(ea)
	_ok(ea.has("--write-movie") and ea.has("--play-clip") and ea.has("--fixed-fps"), "de export gebruikt --write-movie, --fixed-fps en --play-clip (%s)" % ea_s)
	_ok(ea_s.find("x.avi") >= 0 and ea_s.find("x.gsclip") >= 0, "de video komt naast de clip (x.avi)")
	_ok(ea.find("--play-clip") > ea.find("--"), "--play-clip staat achter -- (een gebruikersargument)")

	# 1. een echte match met de recorder aan
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(0.6).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.last_bots = 3
	Game.bot_count = 3
	menu.set_match_choice(&"townhouses", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	var me: Player = null
	for i in 200:
		await get_tree().create_timer(0.1).timeout
		me = Game.player_for_peer(multiplayer.get_unique_id())
		if me != null and me.weapon != null and not Game.play_locked() and Game._round_active:
			break
	if me == null:
		_ok(false, "er start een ronde")
		return
	if main.class_select != null and main.class_select.is_open():
		main.class_select.close_silently()
	Game.pause_open = false
	var kc: Killcam = Game.killcam
	for i in 100:
		kc._process(1.0 / 30.0)
	var victim := 0
	for n in get_tree().get_nodes_in_group("player"):
		var p := n as Player
		if p != null and p.peer_id != me.peer_id and not p.is_dead:
			victim = p.peer_id
			break
	var frames: Array = kc._frames.duplicate()
	var t_kill := float(frames[frames.size() - 1][0]) - 0.2
	var events: Array = [[t_kill - 0.5, "fire", me.peer_id, &"rifle", null, null], [t_kill, "death", victim, null, null, null]]
	kc._clips[victim] = {"t_kill": t_kill, "frames": frames, "events": events, "meta": kc._meta.duplicate(true)}
	var info := {"k": me.peer_id, "v": victim, "kt": 0, "vt": 1, "kn": "CHECK", "vn": "BOT", "w": "rifle",
		"hs": true, "bank": 1240}
	_ok(not kc.can_save_clip(), "zonder replay valt er niets te bewaren")
	kc.play_final(info)
	_ok(kc.is_playing(), "de final killcam speelt")
	_ok(kc.can_save_clip(), "tijdens de killcam kan hij bewaard worden")
	_ok(kc._save_label != null and kc._save_label.text == "K  SAVE CLIP", "de hint in de bovenbalk zegt K  SAVE CLIP (%s)" % (kc._save_label.text if kc._save_label else "geen"))
	var played: Dictionary = kc._clip.duplicate(true)

	# 2. K bewaart; een tweede K niet nog eens
	await _press(&"save_clip")
	_ok(kc._saved_path != "" and FileAccess.file_exists(kc._saved_path), "K bewaart de clip (%s)" % kc._saved_path)
	_ok(kc._saved_path.begins_with(SCRATCH), "in de map van de check, niet bij de echte clips")
	_ok(kc._save_label != null and kc._save_label.text == "CLIP SAVED", "de hint wordt CLIP SAVED")
	await _press(&"save_clip")
	_ok(_files().size() == 1, "een tweede druk maakt geen tweede bestand (%d)" % _files().size())
	var path := kc._saved_path
	var size := FileAccess.get_file_as_bytes(path).size()
	_ok(size > 0 and size < 2 * 1024 * 1024, "het bestand is klein (%d KB)" % (size / 1024))

	# 3. teruglezen = wat speelde
	var d := KillcamClips.read(path)
	_ok(str(d.error) == "", "de clip leest terug zonder fout (%s)" % str(d.error))
	_ok(int(d.version) == KillcamClips.VERSION and str(d.map) == "townhouses" and int(d.mode) == Game.MODE_FFA,
		"versie, map en modus staan erin")
	var back: Dictionary = d.clip
	_ok(back.frames == played.frames, "de frames zijn gelijk aan de buffer (%d)" % (back.frames as Array).size())
	_ok(back.events == played.events, "de events zijn gelijk")
	_ok(back.meta == played.meta, "namen en teams zijn gelijk")
	_ok(is_equal_approx(float(back.t_kill), float(played.t_kill)), "t_kill is gelijk")
	_ok(back.info == played.info, "de kill-info is gelijk")
	_ok(KillcamClips.title(d).begins_with("CHECK  →  BOT") and KillcamClips.title(d).find("1 240 style") >= 0,
		"titel: killer → slachtoffer en de combo (%s)" % KillcamClips.title(d))

	# 4. na de replay nog even, daarna niet meer
	kc._end_playback()
	_ok(not kc.is_playing() and kc.can_save_clip(), "na de replay kan hij nog bewaard worden")
	for i in int((Killcam.SAVE_AFTER + 1.0) * 10.0):
		kc._process(0.1)
	_ok(not kc.can_save_clip(), "na %.0f s niet meer" % Killcam.SAVE_AFTER)

	# 5. weigeren: andere versie, onbekende map, kapot
	var old := (d.duplicate(true) as Dictionary)
	old.erase("path")
	old.erase("error")
	old.version = KillcamClips.VERSION + 1
	old.saved_at = int(d.saved_at) - 10
	_write_var(SCRATCH.path_join("old." + KillcamClips.EXT), old)
	var gone := (old.duplicate(true) as Dictionary)
	gone.version = KillcamClips.VERSION
	gone.map = "no_such_map"
	gone.saved_at = int(d.saved_at) - 20
	_write_var(SCRATCH.path_join("gone." + KillcamClips.EXT), gone)
	var f := FileAccess.open(SCRATCH.path_join("junk." + KillcamClips.EXT), FileAccess.WRITE)
	f.store_string("geen clip")
	f.close()
	_ok(str(KillcamClips.read(SCRATCH.path_join("old." + KillcamClips.EXT)).error) == "old", "een andere versie wordt geweigerd (old)")
	_ok(str(KillcamClips.read(SCRATCH.path_join("gone." + KillcamClips.EXT)).error) == "map", "een onbekende map wordt geweigerd (map)")
	_ok(str(KillcamClips.read(SCRATCH.path_join("junk." + KillcamClips.EXT)).error) == "broken", "een kapot bestand wordt geweigerd (broken)")
	var thin := (gone.duplicate(true) as Dictionary)
	thin.map = "townhouses"
	(thin.clip as Dictionary).frames = [(thin.clip.frames as Array)[0]]
	_ok(not KillcamClips.playable(thin.clip), "één frame is niet af te spelen")
	var lst := KillcamClips.list()
	_ok(lst.size() == 4, "de lijst toont alle vier (%d)" % lst.size())
	if lst.size() == 4:
		_ok(str(lst[0].path) == path and str(lst[0].error) == "", "de nieuwste en goede clip staat bovenaan")
		_ok(str(lst[1].error) == "old" and str(lst[1].sub).find("older version") >= 0, "daarna de oude, met de reden (%s)" % str(lst[1].sub))

	# 6. Menu → Clips
	main._leave_to_menu()
	await get_tree().process_frame
	menu.show_screen("clips")
	await get_tree().process_frame
	await get_tree().process_frame
	var cv: ClipsView = menu.clips_view
	_ok(cv != null and cv.is_visible_in_tree(), "het Clips-scherm staat open")
	var rows := cv.rows()
	_ok(rows.size() == 4, "vier rijen (%d)" % rows.size())
	var bad := 0
	for r in rows:
		if str(r.error) != "":
			bad += 1
			_ok((r.play as Button).disabled and (r.video as Button).disabled, "PLAY en VIDEO staan uit bij %s" % str(r.path).get_file())
	_ok(bad == 3, "drie rijen zijn geweigerd")
	_ok(get_viewport().gui_get_focus_owner() == rows[0].play, "de focus staat op PLAY van de nieuwste clip")
	await _press(&"ui_down")
	_ok(get_viewport().gui_get_focus_owner() == cv._back or get_viewport().gui_get_focus_owner() == rows[1].play,
		"↓ gaat naar de volgende rij of BACK")

	# 7. PLAY: de clip in zijn eigen map, Esc terug naar Clips
	menu.set_match_choice(&"quay", Game.MODE_FFA) # de menu-achtergrond staat op een andere map
	await get_tree().process_frame
	(rows[0].play as Button).pressed.emit()
	await get_tree().process_frame
	_ok(main.clip_view and kc.is_viewing() and kc.is_playing(), "PLAY speelt de clip met de killcam-speler")
	_ok(Game.map_id == &"townhouses" and main._loaded_map == &"townhouses", "in de map van de clip (%s)" % main._loaded_map)
	_ok(not menu.visible and not main.hud.visible, "menu en HUD zijn weg")
	_ok(main.players_root.get_child_count() == 0, "er staan geen pawns")
	_ok(kc._save_label != null and kc._save_label.text.ends_with("BACK"), "de hint zegt Esc  BACK (%s)" % (kc._save_label.text if kc._save_label else "geen"))
	_ok(not kc.can_save_clip(), "een bewaarde clip wordt niet nog eens bewaard")
	await get_tree().create_timer(0.3).timeout
	_ok(main._match_state == main.MatchState.WARMUP and main.players_root.get_child_count() == 0, "er start geen match achter de clip")
	await _press(&"toggle_mouse")
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(not main.clip_view and not kc.is_playing(), "Esc stopt de clip")
	_ok(menu.visible and menu._screen == "clips", "terug in Clips (%s)" % menu._screen)
	_ok(main._loaded_map == &"quay", "de menu-achtergrond staat weer op de gekozen map (%s)" % main._loaded_map)
	# tot het eind afspelen
	(cv.rows()[0].play as Button).pressed.emit()
	await get_tree().process_frame
	var ended := false
	for i in int((Killcam.play_length() + 2.0) * 30.0):
		await get_tree().process_frame
		kc._process(1.0 / 30.0)
		if not main.clip_view:
			ended = true
			break
	await get_tree().process_frame
	_ok(ended and menu._screen == "clips", "aan het eind gaat de clip vanzelf terug naar Clips")
	_ok(_files().size() == 4, "afspelen maakt geen nieuw bestand")
	_ok(not main._play_clip(SCRATCH.path_join("junk." + KillcamClips.EXT)), "een kapotte clip start niet")
	_ok(menu.visible and not main.clip_view, "en het menu blijft staan")

	# 8. DELETE: één keer SURE?, dan weg (met video)
	FileAccess.open(KillcamClips.video_path(path), FileAccess.WRITE).store_string("avi")
	cv.refresh()
	var row0: Dictionary = cv.rows()[0]
	_ok((row0.video as Button).text == "SHOW VIDEO", "met een video ernaast zegt de knop SHOW VIDEO")
	(row0.delete as Button).pressed.emit()
	_ok(FileAccess.file_exists(path) and (cv.rows()[0].delete as Button).text == "SURE?", "de eerste DELETE vraagt SURE?")
	(cv.rows()[0].delete as Button).pressed.emit()
	_ok(not FileAccess.file_exists(path) and not FileAccess.file_exists(KillcamClips.video_path(path)), "de tweede verwijdert clip en video")
	_ok(cv.rows().size() == 3, "drie rijen over")
