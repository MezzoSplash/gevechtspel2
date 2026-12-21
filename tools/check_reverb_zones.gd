extends "res://tools/_check_base.gd"
## #547: reverb zones. The SFX bus carries one reverb per preset (dry 1, wet 0, off); the zone the listener
## is in fades its preset in, smoothly and without lag, and a headless or dedicated machine builds nothing.

const DT := 1.0 / 60.0

var _bus := -1


func _ready() -> void:
	MatchAudio.ensure_buses()
	Game.menu_match = false # the game boots into the menu backdrop; these checks are a real match
	_bus = AudioServer.get_bus_index(ReverbZones.BUS)
	_check_effects()
	_check_lookup()
	_check_fade()
	_check_switching()
	_check_menu_and_exit()
	_check_maps()
	_check_headless()
	finish()


func _reverbs() -> Array:
	var out := []
	for i in AudioServer.get_bus_effect_count(_bus):
		if AudioServer.get_bus_effect(_bus, i) is AudioEffectReverb:
			out.append(i)
	return out


func _rz(zones: Array) -> ReverbZones:
	var rz := ReverbZones.new()
	rz.setup(zones)
	add_child(rz)
	rz.set_process(false) # the check drives step() itself
	return rz


func _check_effects() -> void:
	print("-- effects on the SFX bus")
	ReverbZones.ensure_effects()
	ReverbZones.ensure_effects()
	var rev := _reverbs()
	_ok(rev.size() == ReverbZones.ORDER.size(), "one reverb per preset, also after a second ensure (%d)" % rev.size())
	var dry_off := true
	for i in rev:
		var r := AudioServer.get_bus_effect(_bus, i) as AudioEffectReverb
		dry_off = dry_off and r.dry == 1.0 and r.wet == 0.0 and not AudioServer.is_bus_effect_enabled(_bus, i)
	_ok(dry_off, "every reverb starts dry 1, wet 0 and switched off (no cost outside)")
	var enemies := AudioServer.get_bus_index("Enemies")
	_ok(enemies >= 0 and AudioServer.get_bus_send(enemies) == &"SFX",
		"the Enemies bus sends into SFX, so enemy steps and shots get the room too")
	var lag := true
	for p in ReverbZones.ORDER:
		lag = lag and float(ReverbZones.PRESETS[p].predelay_msec) <= 100.0
	_ok(lag and ReverbZones.FADE <= 0.5, "no extra latency: predelay <= 100 ms, fade %.2f s" % ReverbZones.FADE)


func _check_lookup() -> void:
	print("-- which zone")
	var rz := _rz([
		{"name": "Hall", "preset": &"large", "center": Vector3(0, 5, 0), "size": Vector3(40, 10, 30)},
		{"name": "Stairs", "preset": &"small", "center": Vector3(10, 3, 5), "size": Vector3(4, 6, 4)},
		{"name": "Alley", "preset": &"slap", "center": Vector3(60, 4, 0), "size": Vector3(6, 8, 30)},
		{"name": "Bad", "preset": &"cathedral", "center": Vector3.ZERO, "size": Vector3.ONE},
		{"name": "Flat", "preset": &"small", "center": Vector3.ZERO, "size": Vector3(4, 0, 4)},
	])
	_ok(rz.zones.size() == 3, "unknown preset and empty box are skipped (%d zones)" % rz.zones.size())
	_ok(rz.preset_at(Vector3(-5, 2, 0)) == &"large", "in the hall: large")
	_ok(rz.preset_at(Vector3(10, 2, 5)) == &"small", "in the stairwell inside the hall: small (the smaller box wins)")
	_ok(rz.preset_at(Vector3(60, 2, 10)) == &"slap", "in the alley: slap")
	_ok(rz.preset_at(Vector3(0, 2, 40)) == &"", "outside: dry")
	_ok(rz.preset_at(Vector3(0, 12, 0)) == &"", "above the hall roof: dry")
	rz.free()


func _check_fade() -> void:
	print("-- fading in and out")
	var rz := _rz([{"name": "Hall", "preset": &"large", "center": Vector3.ZERO, "size": Vector3(20, 10, 20)}])
	var full: float = ReverbZones.PRESETS[&"large"].wet
	var max_step := full / ReverbZones.FADE * DT + 0.0001
	rz.listener_override = Vector3(0, 1, 0)
	var prev := 0.0
	var smooth := true
	var frames := 0
	while float(rz.wet[&"large"]) < full and frames < 120:
		rz.step(DT)
		var w: float = rz.wet[&"large"]
		smooth = smooth and w >= prev and w - prev <= max_step
		prev = w
		frames += 1
	var i := ReverbZones.effect_index(&"large")
	var r := AudioServer.get_bus_effect(_bus, i) as AudioEffectReverb
	_ok(smooth, "walking in: wet rises a little per frame (max %.4f)" % max_step)
	_ok(frames <= ceili(ReverbZones.FADE / DT) + 1, "full room after %d frames (%.2f s)" % [frames, frames * DT])
	_ok(is_equal_approx(r.wet, full) and AudioServer.is_bus_effect_enabled(_bus, i), "the bus effect follows (wet %.2f, on)" % r.wet)
	rz.listener_override = Vector3(0, 1, 50)
	smooth = true
	frames = 0
	while float(rz.wet[&"large"]) > 0.0 and frames < 120:
		rz.step(DT)
		var w: float = rz.wet[&"large"]
		smooth = smooth and w <= prev and prev - w <= max_step
		prev = w
		frames += 1
	_ok(smooth and frames <= ceili(ReverbZones.FADE / DT) + 1, "walking out: it fades down as smoothly (%d frames)" % frames)
	_ok(r.wet == 0.0 and not AudioServer.is_bus_effect_enabled(_bus, i), "outside the effect is off again")
	rz.free()


## In and out of a door every frame, and from one room straight into another: never a jump, never more
## than one preset's full wet in total.
func _check_switching() -> void:
	print("-- quick switching")
	var rz := _rz([
		{"name": "Room", "preset": &"small", "center": Vector3(0, 2, 0), "size": Vector3(4, 4, 4)},
		{"name": "Hall", "preset": &"large", "center": Vector3(10, 5, 0), "size": Vector3(16, 10, 16)},
	])
	var max_step := 0.0
	for p in ReverbZones.ORDER:
		max_step = maxf(max_step, float(ReverbZones.PRESETS[p].wet) / ReverbZones.FADE * DT)
	max_step += 0.0001
	var smooth := true
	var bounded := true
	var last := rz.wet.duplicate()
	for f in 240:
		rz.listener_override = Vector3(0, 1, 0) if f % 2 == 0 else Vector3(0, 1, 30)
		if f >= 120:
			rz.listener_override = Vector3(0, 1, 0) if (f / 20) % 2 == 0 else Vector3(10, 1, 0)
		rz.step(DT)
		var total := 0.0
		for p in ReverbZones.ORDER:
			smooth = smooth and absf(float(rz.wet[p]) - float(last[p])) <= max_step
			total += float(rz.wet[p])
		bounded = bounded and total <= float(ReverbZones.PRESETS[&"large"].wet) + 0.0001
		last = rz.wet.duplicate()
	_ok(smooth, "every frame of a quick switch moves the wet by at most one fade step (no click)")
	_ok(bounded, "small fading out and large fading in never add up past one room")
	rz.free()


func _check_menu_and_exit() -> void:
	print("-- menu backdrop and leaving the map")
	var rz := _rz([{"name": "Hall", "preset": &"large", "center": Vector3.ZERO, "size": Vector3(20, 10, 20)}])
	rz.listener_override = Vector3.ZERO
	for f in 30:
		rz.step(DT)
	_ok(float(rz.wet[&"large"]) > 0.0, "in a match the hall has its reverb")
	var was: bool = Game.menu_match
	Game.menu_match = true
	for f in 30:
		rz.step(DT)
	_ok(rz.current == &"" and float(rz.wet[&"large"]) == 0.0, "behind the menu: dry")
	Game.menu_match = was
	for f in 30:
		rz.step(DT)
	remove_child(rz)
	var dry := true
	for i in _reverbs():
		dry = dry and (AudioServer.get_bus_effect(_bus, i) as AudioEffectReverb).wet == 0.0 and not AudioServer.is_bus_effect_enabled(_bus, i)
	_ok(dry, "a map that leaves (exit tree) hands the next one a dry bus")
	rz.free()


func _check_maps() -> void:
	print("-- the maps' zones")
	for id: StringName in AmbienceDefs.MAPS:
		var zones: Array = AmbienceDefs.config(id).get("zones", [])
		var rz := ReverbZones.new()
		rz.setup(zones)
		_ok(rz.zones.size() == zones.size(), "%s: every zone is valid (%d)" % [id, zones.size()])
		rz.free()
	var amb := MapAmbience.new()
	amb.setup(&"test", 1, {"bed": "", "points": [], "oneshots": {},
		"zones": [{"name": "Hall", "preset": &"large", "center": Vector3.ZERO, "size": Vector3(8, 8, 8)}]})
	_ok(amb.reverb != null and amb.reverb.get_parent() == amb, "MapAmbience builds the zones of its config")
	amb.free()
	var none := MapAmbience.new()
	none.setup(&"test", 1, {"bed": "", "points": [], "oneshots": {}, "zones": []})
	_ok(none.reverb == null, "no zones: no ReverbZones node")
	none.free()


func _check_headless() -> void:
	print("-- headless and dedicated")
	var host := Node3D.new()
	add_child(host)
	_ok(MapAmbience.attach(host, &"foundry") == null and host.get_child_count() == 0,
		"headless run: no ambience and so no reverb zones")
	var was: bool = Game.is_dedicated
	Game.is_dedicated = true
	_ok(not MapAmbience.wanted(), "dedicated server: not wanted")
	Game.is_dedicated = was
	host.free()
