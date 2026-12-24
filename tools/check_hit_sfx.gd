extends "res://tools/_check_base.gd"
## #207, #239, #628: the hit confirm. A body hit and a headshot are told apart blind, a kill is heavier
## than a hit, the pitch climbs with the combo, all of it on the UI bus behind a limiter. The files start
## at once, the same body sound never plays twice in a row, fast fire cuts nothing off, and offline the
## sound comes in the very frame of the shot.
##   godot --headless res://tools/check_hit_sfx.tscn

const DIR := "res://assets/sounds/"

var _me: Player
var _w: Weapon


func _ready() -> void:
	_files()
	_sets()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.last_bots = 1
	Game.bot_count = 1
	menu.set_match_choice(&"townhouses", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	for i in 200:
		await get_tree().create_timer(0.05).timeout
		_me = Game.player_for_peer(multiplayer.get_unique_id())
		if _me != null and _me.weapon != null and not Game.play_locked():
			break
	_ok(_me != null and _me.weapon != null, "a local pawn with a weapon")
	if _me != null and _me.weapon != null:
		_w = _me.weapon
		_ladder()
		await _fast_fire()
		_melee()
		await _shots()
	Game._combos.erase(multiplayer.get_unique_id())
	print("HIT SFX CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	finish()


## The sound files themselves, from the 16-bit source (the import may compress them).
func _files() -> void:
	for f in ["hit_body_0", "hit_body_1", "hit_body_2", "hit_body_3", "hit_head_0", "hit_head_1", "hit_armor_0",
			"hit_armor_1", "hit_kill", "hit_kill_head", "melee_hit_0", "melee_hit_1", "knife_flesh_0", "knife_flesh_1"]:
		var s := _pcm(f)
		var peak := _peak(s)
		_ok(_onset_ms(s, peak) < 1.0, "%s starts at once (%.2f ms)" % [f, _onset_ms(s, peak)])
		_ok(absf(linear_to_db(peak) + 3.0) < 0.2, "%s peaks at -3 dB (%.1f)" % [f, linear_to_db(peak)])
	for i in 4:
		_ok(_pcm("hit_body_%d" % i).size() < 44100 * 0.16, "hit_body_%d is short" % i)
	# Blind: the headshot is far brighter, the plate has no low end, the kill is far lower and longer.
	var body := _low_share("hit_body_0")
	var head := _bright("hit_head_0")
	_ok(head > _bright("hit_body_0") * 1.3, "a headshot is brighter than a body hit (%.0f vs %.0f)" % [head, _bright("hit_body_0")])
	_ok(_low_share("hit_armor_0") < body * 0.25, "a hit on armour has no low knock (%.3f vs %.3f)" % [_low_share("hit_armor_0"), body])
	_ok(_low_share("hit_kill") > body * 1.5, "a kill has more low end than a hit (%.2f vs %.2f)" % [_low_share("hit_kill"), body])
	_ok(_pcm("hit_kill").size() > _pcm("hit_body_0").size() * 2, "and lasts longer")


## HitSounds.voices: what plays for which hit.
func _sets() -> void:
	var body := HitSounds.voices(false, false, HitSounds.BODY, 1.0, false)
	var head := HitSounds.voices(false, true, HitSounds.PLATE, 1.0, false)
	var plate := HitSounds.voices(false, false, HitSounds.PLATE, 1.0, false)
	var melee := HitSounds.voices(false, false, HitSounds.MELEE, 1.0, false)
	_ok(body.size() == 1 and body[0][0] == HitSounds.BODY_HITS and body[0][0].size() >= 3, "a hit is one voice out of %d" % body[0][0].size())
	_ok(head.size() == 1 and head[0][0] == HitSounds.HEAD_HITS, "a headshot stays a headshot, armour or not")
	_ok(plate[0][0] == HitSounds.PLATE_HITS, "armour has its own sound")
	_ok(float(melee[0][1]) < float(body[0][1]) - 5.0, "a melee hit leaves the room to the blow itself")
	var kill := HitSounds.voices(true, false, HitSounds.BODY, 1.0, false)
	var kill_head := HitSounds.voices(true, true, HitSounds.BODY, 1.0, false)
	_ok(kill.size() == 2 and kill[1][0] == [HitSounds.KILL] and float(kill[1][1]) > float(kill[0][1]), "a kill adds the drop on top")
	_ok(kill_head[0][0] == HitSounds.HEAD_HITS and kill_head[1][0] == [HitSounds.KILL_HEAD], "a headshot kill has its own")
	var last: AudioStream = null
	var twice := 0
	var seen := {}
	for i in 60:
		var s := HitSounds.next_of(HitSounds.BODY_HITS, last)
		twice += 1 if s == last else 0
		seen[s] = true
		last = s
	_ok(twice == 0 and seen.size() == HitSounds.BODY_HITS.size(), "60 body hits: never the same twice in a row, all %d used" % seen.size())


func _ladder() -> void:
	_ok(_w.hit_sfx.bus == &"UI", "the hits play on the UI bus")
	_combo(Combo.MULT_START)
	_ok(is_equal_approx(_w._hit_ladder(), 1.0), "no combo, no pitch offset")
	_combo(Combo.MULT_START + Combo.MULT_STEP * 5.0)
	var high := _w._hit_ladder()
	_ok(high > 1.2, "a long combo lifts the hit to %.2f" % high)
	_w.play_hit_feedback(false, false)
	_ok(absf(float(_last()[2]) / high - 1.0) < 0.031, "and the sound follows it (%.2f)" % _last()[2])
	_combo(Combo.MULT_MAX)
	_ok(_w._hit_ladder() <= ComboMeter.PITCH_MAX + 0.001, "the ladder stops at PITCH_MAX")
	_w.play_hit_feedback(false, false)
	_ok(is_equal_approx(_last()[2], HitSounds.TOP_PITCH), "the top of the ladder adds its own tick")
	var heads: Array = []
	for i in 6:
		_w.play_hit_feedback(false, true)
		heads.append(_w.hit_sfx.played[-2][0]) # the tick comes after it
	_ok(range(1, 6).all(func(i: int) -> bool: return heads[i] != heads[i - 1]), "headshots keep alternating under that tick")
	_combo(Combo.MULT_START)
	var pitches := {}
	for i in 10:
		_w.play_hit_feedback(false, false)
		pitches[snappedf(_last()[2], 0.001)] = true
	_ok(pitches.size() > 3, "body hits vary in pitch (%d of 10)" % pitches.size())
	var idx := AudioServer.get_bus_index(&"UI")
	var limited := false
	for i in AudioServer.get_bus_effect_count(idx):
		limited = limited or AudioServer.get_bus_effect(idx, i) is AudioEffectLimiter
	_ok(limited, "the UI bus carries a limiter")


## A second of SMG with every round a hit, and shotgun kills in between: every voice gets a place.
func _fast_fire() -> void:
	await get_tree().create_timer(0.5).timeout
	_w.hit_sfx.dropped = 0
	for i in 22:
		HitSounds.play(_w.hit_sfx, i % 7 == 6, i % 5 == 4, HitSounds.BODY, 1.0, true)
		await get_tree().create_timer(1.0 / 22.0).timeout
	_ok(_w.hit_sfx.dropped == 0, "22 hits in a second: no voice is dropped or cut off (%d)" % _w.hit_sfx.dropped)


func _melee() -> void:
	var gun := _w.def
	_w.play_melee_hit()
	var a := _w._melee_hit_sfx.stream
	_w.play_melee_hit()
	_ok(a in HitSounds.BUTT_HITS and _w._melee_hit_sfx.stream in HitSounds.BUTT_HITS and a != _w._melee_hit_sfx.stream,
		"the gun butt has its own sounds, not the same twice")
	_w.def = Weapon.LOADOUT.filter(func(d: WeaponDef) -> bool: return d.melee)[0]
	_w.play_melee_hit()
	_ok(_w._melee_hit_sfx.stream in HitSounds.BLADE_HITS, "the shank cuts")
	_w.def = gun


## Real shots at the bot: armour, body and the kill, each heard in the frame of the shot.
func _shots() -> void:
	var bot: Player = Game.players().filter(func(p: Player) -> bool: return p.is_bot)[0]
	for p in Game.players():
		p.set_physics_process(false) # everyone stands still and holds their fire
		if p != bot and p != _me:
			p.process_mode = PROCESS_MODE_DISABLED
	bot._spawn_protect = 0.0
	_me._spawn_protect = 0.0
	_me.global_position = Vector3(0.0, 150.0, 0.0) # nothing around to hit but the bot
	bot.global_position = _me.global_position - _me.global_basis.z * 3.0
	for i in 3:
		await get_tree().physics_frame
	var kinds: Array = []
	var note := func(_k: bool, _h: bool, kind: int) -> void: kinds.append(kind)
	Game.hit_confirmed.connect(note)
	bot.set_armour(40.0)
	Game.set_hp(bot, 100.0)
	_shoot_at(bot)
	_ok(kinds == [HitSounds.PLATE] and _last()[0] in HitSounds.PLATE_HITS, "a round the armour takes: the plate, in the same frame")
	bot.set_armour(0.0)
	_shoot_at(bot)
	_ok(kinds.size() == 2 and kinds[1] == HitSounds.BODY and _last()[0] in HitSounds.BODY_HITS, "a round in the body: the body, in the same frame")
	Game.set_hp(bot, 1.0)
	_shoot_at(bot)
	_ok(kinds.size() == 3 and _last()[0] == HitSounds.KILL, "the round that kills: the kill, in the same frame")
	var before := _w.hit_sfx.played.size()
	_me.global_rotation.y += PI
	_w._cooldown = 0.0
	_w._try_fire()
	_ok(kinds.size() == 3 and _w.hit_sfx.played.size() == before, "a miss is silent")
	Game.hit_confirmed.disconnect(note)


func _shoot_at(bot: Player) -> void:
	var eye := _w.camera.global_position
	_w.camera.look_at(Vector3(eye.x, eye.y, eye.z) + (bot.global_position + Vector3.UP * 1.0 - eye))
	_w._cooldown = 0.0
	_w.ammo = _w.def.mag_size
	_w._try_fire()


func _last() -> Array:
	return _w.hit_sfx.played.back()


## A real combo dictionary (Combo.fresh() shape): Game ticks these every frame and reads the timer.
func _combo(mult: float) -> void:
	var c := Combo.fresh()
	c["mult"] = mult
	Game._combos[_me.peer_id] = c


func _pcm(file: String) -> PackedFloat32Array:
	var raw := FileAccess.get_file_as_bytes(DIR + file + ".wav").slice(44)
	var out := PackedFloat32Array()
	out.resize(raw.size() / 2)
	for i in out.size():
		out[i] = raw.decode_s16(i * 2) / 32768.0
	return out


func _peak(s: PackedFloat32Array) -> float:
	var top := 0.0
	for v in s:
		top = maxf(top, absf(v))
	return top


func _onset_ms(s: PackedFloat32Array, peak: float) -> float:
	for i in s.size():
		if absf(s[i]) > peak * 0.1:
			return i / 44.1
	return INF


## Rough brightness in Hz: how often the first 40 ms cross zero.
func _bright(file: String) -> float:
	var s := _pcm(file).slice(0, int(0.04 * 44100))
	var n := 0
	for i in range(1, s.size()):
		n += 1 if s[i] * s[i - 1] < 0.0 else 0
	return n / 0.08


## The share of the energy under about 300 Hz (one-pole filter).
func _low_share(file: String) -> float:
	var y := 0.0
	var low := 0.0
	var all := 0.0
	for v in _pcm(file):
		y += (v - y) * 0.042
		low += y * y
		all += v * v
	return low / all
