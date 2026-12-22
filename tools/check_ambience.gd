extends "res://tools/_check_base.gd"
## #546: map ambiance. The Ambience bus (own slider, straight to Master, a ducking stage), a valid
## config per map, loops that wrap without a click, no ambience on a headless/dedicated machine, the
## last-stretch duck and the menu mute, seeded one-shots, and the level budget against an enemy step.
##   godot --headless --path . res://tools/check_ambience.tscn   → "AMBIENCE CHECK OK"

const STEP_PATH := "res://assets/sounds/step.wav"
const STEP_DB := -9.0 # PawnFeel: an enemy step (a local one is -16, quieter still)
const STEP_UNIT := 7.0 # StepSfx in player.tscn
const MAX_DB := 3.0 # AudioStreamPlayer3D.max_db default: a 3D gain never goes over this
var _wav_cache := {}


func _ready() -> void:
	_check_bus()
	_check_configs()
	_check_headless()
	await _check_settings()
	await _check_duck()
	_check_seeded()
	_check_credits()
	print("AMBIENCE CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


## Mono 16-bit PCM from the raw file (the imported stream may be compressed): mean dB, loudest 50 ms,
## the jump over the loop seam and the typical sample-to-sample step.
func _wav(path: String) -> Dictionary:
	if _wav_cache.has(path):
		return _wav_cache[path]
	var b := FileAccess.get_file_as_bytes(path)
	var info := {}
	if b.size() < 44:
		return info
	var rate := b.decode_u32(24)
	var i := 12
	while i + 8 <= b.size():
		var id := b.slice(i, i + 4).get_string_from_ascii()
		var size := b.decode_u32(i + 4)
		if id == "data":
			var n := mini(size, b.size() - i - 8) / 2
			var sum := 0.0
			var dsum := 0.0
			var prev := 0.0
			var sq := PackedFloat64Array()
			sq.resize(n + 1)
			for k in n:
				var x := b.decode_s16(i + 8 + k * 2) / 32768.0
				sum += x * x
				sq[k + 1] = sum
				if k > 0:
					dsum += absf(x - prev)
				prev = x
			var win := mini(int(0.05 * rate), n)
			var loud := 0.0
			for k in range(0, n - win + 1, 64):
				loud = maxf(loud, (sq[k + win] - sq[k]) / win)
			var first := b.decode_s16(i + 8) / 32768.0
			info = {
				"rate": rate, "secs": float(n) / rate,
				"mean_db": linear_to_db(sqrt(sum / maxi(n, 1))),
				"loud_db": linear_to_db(sqrt(loud)),
				"seam": absf(prev - first), "step": dsum / maxi(n - 1, 1),
			}
			break
		i += 8 + size + (size & 1)
	_wav_cache[path] = info
	return info


## Godot's inverse-square 3D gain at distance d, with the player's volume and the max_db cap.
static func gain_3d(d: float, unit: float, vol_db: float) -> float:
	var r := d / unit
	return minf(linear_to_db(1.0 / (r * r + 0.0001)) + vol_db, MAX_DB)


func _check_bus() -> void:
	var idx := AudioServer.get_bus_index(MapAmbience.BUS)
	_ok(idx != -1, "bus Ambience bestaat")
	if idx == -1:
		return
	_ok(AudioServer.get_bus_send(idx) == &"Master", "Ambience stuurt naar Master, niet door de SFX-compressor (%s)" % AudioServer.get_bus_send(idx))
	_ok(MapAmbience.duck_effect() != null, "Ambience heeft een Amplify als duck-trap (effect 0)")


func _check_configs() -> void:
	var step := _wav(STEP_PATH)
	_ok(not step.is_empty(), "step.wav is leesbaar als referentie")
	if step.is_empty():
		return
	var step_loud: float = step.loud_db
	for id in Maps.ORDER:
		var cfg := AmbienceDefs.config(id)
		_ok(AmbienceDefs.MAPS.has(id), "%s heeft een ambiance-config" % id)
		var bed_path := str(cfg.get("bed", ""))
		_ok(bed_path != "" and ResourceLoader.exists(bed_path), "%s: bed %s bestaat" % [id, bed_path])
		if bed_path != "" and ResourceLoader.exists(bed_path):
			_check_loop(id, "bed", bed_path, 30.0, 60.0)
			var w := _wav(bed_path)
			var lvl: float = w.mean_db + float(cfg.bed_db)
			var cap := step_loud + gain_3d(AmbienceDefs.BED_REF_M, STEP_UNIT, STEP_DB) - AmbienceDefs.STEP_MARGIN_DB
			_ok(lvl <= cap, "%s: bed %.1f dB in de mix, onder een vijandelijke stap op %d m (max %.1f)" % [id, lvl, int(AmbienceDefs.BED_REF_M), cap])
			_ok(absf(w.mean_db - AmbienceDefs.FILE_MEAN_DB) <= 1.0, "%s: bedbestand op %.1f dBFS gemiddeld (afspraak %.0f)" % [id, w.mean_db, AmbienceDefs.FILE_MEAN_DB])
		var points: Array = cfg.get("points", [])
		_ok(points.is_empty() or (points.size() >= 3 and points.size() <= 6), "%s: 0 of 3-6 puntbronnen (%d)" % [id, points.size()])
		for p: Dictionary in points:
			var path := str(p.get("sound", ""))
			_ok(ResourceLoader.exists(path), "%s/%s: geluid %s bestaat" % [id, p.get("name", "?"), path])
			_ok(p.get("pos") is Vector3, "%s/%s: heeft een positie" % [id, p.get("name", "?")])
			if not ResourceLoader.exists(path):
				continue
			if p.get("every", Vector2.ZERO) == Vector2.ZERO:
				_check_loop(id, str(p.get("name", "?")), path, 2.0, 60.0)
			var w := _wav(path)
			var worst := -INF
			var d := 1.0
			while d <= float(p.get("max", 40.0)):
				var src: float = w.mean_db + gain_3d(d, float(p.get("unit", 4.0)), float(p.get("db", -6.0)))
				worst = maxf(worst, src - (step_loud + gain_3d(d, STEP_UNIT, STEP_DB)))
				d += 0.5
			_ok(worst <= -AmbienceDefs.STEP_MARGIN_DB, "%s/%s: op elke afstand %.1f dB onder een stap daar (eis %.0f)" % [id, p.get("name", "?"), -worst, AmbienceDefs.STEP_MARGIN_DB])
		var shots: Dictionary = cfg.get("oneshots", {})
		for path in shots.get("sounds", []):
			_ok(ResourceLoader.exists(str(path)), "%s: one-shot %s bestaat" % [id, path])
			if not ResourceLoader.exists(str(path)):
				continue
			var near: float = Vector2(shots.get("dist", Vector2(25, 60))).x
			var src: float = _wav(str(path)).mean_db + gain_3d(near, float(shots.get("unit", 12.0)), float(shots.get("db", -8.0)))
			var cap := step_loud + gain_3d(near, STEP_UNIT, STEP_DB) - AmbienceDefs.STEP_MARGIN_DB
			_ok(src <= cap, "%s: one-shot %s op %.0f m %.1f dB (max %.1f)" % [id, str(path).get_file(), near, src, cap])
		if not shots.is_empty():
			var every: Vector2 = shots.get("every", Vector2.ZERO)
			_ok(every.x >= 8.0 and every.y <= 25.0 and every.x <= every.y, "%s: one-shots elke 8-25 s (%s)" % [id, every])


## A loop: the right length, played as a forward loop over the whole file, and the seam no bigger than
## a normal step between two samples (no click when it wraps).
func _check_loop(id: StringName, what: String, path: String, min_s: float, max_s: float) -> void:
	var w := _wav(path)
	_ok(w.secs >= min_s and w.secs <= max_s, "%s/%s: loop %.1f s (verwacht %.0f-%.0f)" % [id, what, w.secs, min_s, max_s])
	_ok(w.seam <= 4.0 * w.step + 0.002, "%s/%s: naad %.4f, normale stap %.4f (naadloos)" % [id, what, w.seam, w.step])
	var s := MapAmbience.looped(load(path))
	var ok := false
	if s is AudioStreamWAV:
		var wv := s as AudioStreamWAV
		ok = wv.loop_mode == AudioStreamWAV.LOOP_FORWARD and wv.loop_begin == 0 and wv.loop_end > 0
		var plays: float = wv.loop_end / float(wv.mix_rate)
		_ok(absf(plays - w.secs) < 0.02, "%s/%s: speelt de hele loop (%.1f van %.1f s)" % [id, what, plays, w.secs])
	elif s is AudioStreamOggVorbis:
		ok = (s as AudioStreamOggVorbis).loop
	_ok(ok, "%s/%s: speelt als loop" % [id, what])


func _check_headless() -> void:
	_ok(not MapAmbience.wanted(), "headless: geen ambiance gewenst")
	var map := Node3D.new()
	add_child(map)
	_ok(MapAmbience.attach(map, &"townhouses") == null and map.get_child_count() == 0, "headless: attach bouwt geen nodes")
	var was := Game.is_dedicated
	Game.is_dedicated = true
	_ok(not MapAmbience.wanted(), "dedicated server: geen ambiance")
	Game.is_dedicated = was
	map.free()
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	_ok(main_src.contains("MapAmbience.attach(map_node, id)"), "Main._load_map hangt de ambiance aan de map")


func _check_settings() -> void:
	var was := Game.ambience_vol
	Game.set_ambience_vol(0.5)
	var idx := AudioServer.get_bus_index(MapAmbience.BUS)
	_ok(absf(AudioServer.get_bus_volume_db(idx) - linear_to_db(0.5)) < 0.05, "schuif Omgeving 50% zet de bus op -6 dB")
	Game.set_ambience_vol(0.0)
	_ok(AudioServer.is_bus_mute(idx), "schuif op 0 dempt de bus")
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	_ok(cfg.has_section_key("audio", "ambience"), "de schuif wordt opgeslagen")
	Game.set_ambience_vol(was)
	await _check_row()
	_ok(TranslationServer.get_translation_object("nl") != null and FileAccess.get_file_as_string("res://i18n/nl.po").contains("msgid \"Ambience\"\nmsgstr \"Omgeving\""), "in het Nederlands heet hij Omgeving")


## The real panel, on its Audio tab: a row called Ambience, on screen, and its slider moves the setting.
func _check_row() -> void:
	var was := Game.ambience_vol
	var panel: Node = (load("res://scenes/settings_panel.tscn") as PackedScene).instantiate()
	add_child(panel)
	await get_tree().process_frame
	panel.show_tab(panel._TABS.find("Audio"))
	var slider: HSlider = null
	for l: Label in panel.find_children("*", "Label", true, false):
		if l.text == "Ambience" and l.is_visible_in_tree():
			var found := l.get_parent().find_children("*", "HSlider", true, false)
			slider = found[0] if not found.is_empty() else null
	_ok(slider != null and slider.is_visible_in_tree(), "Settings > Audio heeft de rij Ambience met een schuif")
	if slider:
		var to := 0.25 if was > 0.5 else 0.75
		slider.value = lerpf(slider.min_value, slider.max_value, to)
		_ok(absf(Game.ambience_vol - to) < 0.03, "die schuif zet de ambiance (%.2f)" % Game.ambience_vol)
	Game.set_ambience_vol(was)
	panel.free()


func _check_duck() -> void:
	var a := MapAmbience.new()
	a.setup(&"townhouses", 1)
	add_child(a)
	a.set_process(false)
	var amp := MapAmbience.duck_effect()
	var was_menu := Game.menu_match
	Game.menu_match = false
	Game._tension_final = false
	a._process(0.1)
	_ok(amp != null and is_equal_approx(amp.volume_db, 0.0), "in een potje: geen duck")
	Game.menu_match = true
	a._process(0.1)
	_ok(amp.volume_db <= MapAmbience.MENU_DB, "menu-achtergrond: ambiance uit (%.0f dB)" % amp.volume_db)
	Game.menu_match = false
	a._process(0.1)
	_ok(is_equal_approx(amp.volume_db, 0.0), "uit het menu: meteen terug")
	# Last stretch: MatchAudio's looping final cue on the tension player.
	Game._tension_final = true
	var tension_was: bool = Game._tension.playing
	if Game._tension.stream == null:
		Game._tension.stream = Game._tension_final_stream
	Game._tension.play()
	await get_tree().process_frame
	_ok(MapAmbience.target_duck() == MapAmbience.DUCK_DB, "eindfase: doel %.0f dB" % MapAmbience.DUCK_DB)
	a._process(0.5)
	var mid := amp.volume_db
	_ok(mid < -0.5 and mid > MapAmbience.DUCK_DB + 0.5, "de duck glijdt (na 0,5 s %.1f dB)" % mid)
	for _i in 10:
		a._process(0.3)
	_ok(is_equal_approx(amp.volume_db, MapAmbience.DUCK_DB), "na %.1f s %.0f dB zachter" % [MapAmbience.DUCK_TIME, -amp.volume_db])
	_ok(MapAmbience.DUCK_DB <= -4.0 and MapAmbience.DUCK_DB >= -6.0, "duck 4-6 dB")
	Game._tension.stop()
	if tension_was:
		Game._tension.play()
	Game._tension_final = false
	for _i in 10:
		a._process(0.3)
	_ok(is_equal_approx(amp.volume_db, 0.0), "na de eindfase weer op 0 dB")
	Game.menu_match = was_menu
	a.free()
	amp.volume_db = 0.0


func _check_seeded() -> void:
	var cfg := {
		"bed": "", "points": [],
		"oneshots": {"sounds": [AmbienceDefs.AIR_BED, STEP_PATH], "db": -20.0, "every": Vector2(8, 25),
			"dist": Vector2(25, 60), "height": Vector2(2, 15)},
	}
	var rolls := []
	for s in [42, 42, 43]:
		var a := MapAmbience.new()
		a.setup(&"test", s, cfg)
		var seq := []
		for _i in 6:
			seq.append(a.roll_oneshot())
		rolls.append(seq)
		_ok(a._next_oneshot >= 8.0 and a._next_oneshot <= 25.0, "seed %d: eerste one-shot na %.1f s (8-25)" % [s, a._next_oneshot])
		a.free()
	_ok(rolls[0] == rolls[1], "zelfde seed: zelfde reeks one-shots")
	_ok(rolls[0] != rolls[2], "andere seed: andere reeks")
	var spread_ok := true
	for r: Dictionary in rolls[0]:
		var flat := Vector2(r.offset.x, r.offset.z).length()
		spread_ok = spread_ok and flat >= 25.0 and flat <= 60.0 and r.wait >= 8.0 and r.wait <= 25.0
	_ok(spread_ok, "one-shots 25-60 m weg, 8-25 s uit elkaar")
	var re := RegEx.create_from_string("(?<![\\w.])rand(f|i|f_range|i_range|omize)\\(")
	_ok(re.search(FileAccess.get_file_as_string("res://scripts/map_ambience.gd")) == null,
		"MapAmbience gebruikt alleen zijn eigen RNG (de replay merkt niets)")


func _check_credits() -> void:
	var credits := FileAccess.get_file_as_string("res://CREDITS.md")
	var assets := FileAccess.get_file_as_string("res://ASSETS.md")
	for id in Maps.ORDER:
		var cfg := AmbienceDefs.config(id)
		var files: Array = [str(cfg.get("bed", ""))]
		for p: Dictionary in cfg.get("points", []):
			files.append(str(p.sound))
		for f in cfg.get("oneshots", {}).get("sounds", []):
			files.append(str(f))
		for f in files:
			if f == "":
				continue
			var name := str(f).get_file()
			_ok(credits.contains(name) and assets.contains(name), "%s staat in CREDITS.md en ASSETS.md" % name)
