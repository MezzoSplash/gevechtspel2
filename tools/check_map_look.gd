extends Node
## #525: every map has the same look (MapLook.BASE): tone mapping, SSAO, glow, depth fog, grade
## and ambient fill. Per map only the sky, sun, ambient colour and fog colour differ. A map that
## drifts from BASE fails here, and so does a quality level that no longer caps the heavy parts.

const MAP_DIR := "res://scenes/maps/"

var fail := 0


func _ready() -> void:
	var maps: PackedStringArray = []
	for f in DirAccess.get_files_at(MAP_DIR):
		if f.ends_with(".tscn"):
			maps.append(f)
	_ok(maps.size() >= 5, "at least the five maps found (got %d)" % maps.size())
	var fills: Array[Color] = []
	for f in maps:
		var map := (load(MAP_DIR + f) as PackedScene).instantiate()
		var worlds := map.find_children("*", "WorldEnvironment", true, false)
		_ok(worlds.size() == 1, "%s: one WorldEnvironment (got %d)" % [f, worlds.size()])
		if worlds.size() != 1 or (worlds[0] as WorldEnvironment).environment == null:
			map.free()
			continue
		var env := (worlds[0] as WorldEnvironment).environment.duplicate() as Environment
		(worlds[0] as WorldEnvironment).environment = env
		for line in MapLook.drift(env):
			_ok(false, "%s: %s" % [f, line])
		_ok(env.background_mode == Environment.BG_SKY and env.sky != null, "%s: keeps its own sky" % f)
		var fill := env.ambient_light_color
		_ok(fill.get_luminance() > 0.35, "%s: ambient fill bright enough to read a pawn in the shade (%.2f)" % [f, fill.get_luminance()])
		fills.append(fill)
		Gfx.apply_map(map, Gfx.LOW)
		_ok(not env.ssao_enabled and not env.glow_enabled and not env.fog_enabled, "%s: Low turns SSAO, glow and fog off" % f)
		Gfx.apply_map(map, Gfx.MEDIUM)
		_ok(not env.ssao_enabled and env.glow_enabled and env.fog_enabled, "%s: Medium has glow and fog, no SSAO" % f)
		Gfx.apply_map(map, Gfx.HIGH)
		_ok(env.ssao_enabled and env.glow_enabled and env.fog_enabled, "%s: High has the full look" % f)
		map.free()
	print("MAP LOOK CHECK: %s (%d maps, %d fail)" % ["OK" if fail == 0 else "FAIL", maps.size(), fail])
	get_tree().quit(1 if fail > 0 else 0)


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)
