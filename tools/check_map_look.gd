extends Node
## #525: every map has the same look (MapLook.BASE): tone mapping, SSAO, glow, depth fog, grade
## and ambient fill. Per map only the sky, sun, ambient colour and fog colour differ. A map that
## drifts from BASE fails here, and so does a quality level that no longer caps the heavy parts.
## #631: the sun is shared too (MapLook.SUN), no material of a map may go black in the shade, and
## the saved Graphics and Shadows numbers keep the shadow quality they always had.

const MAP_DIR := "res://scenes/maps/"
## Light a material sends back in full shade: albedo * texture * ambient, without the metal part.
## Foundry's steel (0.0023) and Townhouses' cobbles (0.0045) were black holes on the screen.
const SHADE_MIN := 0.005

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
		_shade(f, map, env)
		_sun(f, map)
		Gfx.apply_map(map, Gfx.LOW)
		_ok(not env.ssao_enabled and not env.glow_enabled and not env.fog_enabled, "%s: Low turns SSAO, glow and fog off" % f)
		Gfx.apply_map(map, Gfx.MEDIUM)
		_ok(not env.ssao_enabled and env.glow_enabled and env.fog_enabled, "%s: Medium has glow and fog, no SSAO" % f)
		Gfx.apply_map(map, Gfx.HIGH)
		_ok(env.ssao_enabled and env.glow_enabled and env.fog_enabled, "%s: High has the full look" % f)
		Gfx.apply_map(map, Gfx.ULTRA)
		_ok(env.ssao_enabled and env.glow_enabled and env.fog_enabled, "%s: Ultra has the full look" % f)
		map.free()
	_rows()
	print("MAP LOOK CHECK: %s (%d maps, %d fail)" % ["OK" if fail == 0 else "FAIL", maps.size(), fail])
	get_tree().quit(1 if fail > 0 else 0)


func _sun(f: String, map: Node) -> void:
	var suns := Gfx.suns(map)
	_ok(suns.size() == 1, "%s: one sun (got %d)" % [f, suns.size()])
	for sun in suns:
		for line in MapLook.drift(sun, MapLook.SUN):
			_ok(false, "%s: sun %s" % [f, line])
		for level in Gfx.NAMES.size():
			Gfx.apply_map(map, level)
			_ok((sun.light_angular_distance > 0.0) == (level >= Gfx.HIGH), "%s: soft shadow edges on High and Ultra only (level %d)" % [f, level])
		Gfx.apply_shadow_row(map, Gfx.shadow_row(Gfx.LOW, 4))
		_ok(is_equal_approx(sun.light_angular_distance, 1.0), "%s: Low with Shadows on High gets the scene's own angle back" % f)


func _shade(f: String, map: Node, env: Environment) -> void:
	var fill := env.ambient_light_color.srgb_to_linear() * env.ambient_light_energy
	var seen := {}
	for n in map.find_children("*", "CSGShape3D", true, false):
		var m := n.get("material") as Material
		if m == null or seen.has(m):
			continue
		seen[m] = true
		var c: Color
		var metal := 0.0
		if m is ShaderMaterial:
			c = (m as ShaderMaterial).get_shader_parameter(&"albedo")
			var v = (m as ShaderMaterial).get_shader_parameter(&"metallic")
			metal = float(v) if v != null else 0.0
			c = c.srgb_to_linear()
		else:
			var b := m as BaseMaterial3D
			c = b.albedo_color.srgb_to_linear() * _mean(b.albedo_texture)
			metal = b.metallic
		var lum := (c * fill).get_luminance() * (1.0 - metal)
		_ok(lum >= SHADE_MIN, "%s: %s on %s is not black in the shade (%.4f)" % [f, m.resource_path.get_slice("::", 1), n.name, lum])
	_ok(seen.size() >= 5, "%s: found the materials (%d)" % [f, seen.size()])


func _mean(tex: Texture2D) -> Color:
	var im := tex.get_image() if tex else null
	if im == null:
		return Color.WHITE
	im = im.duplicate() as Image
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBF)
	im.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	return im.get_pixel(0, 0).srgb_to_linear()


## Settings files hold numbers: 0..2 for Graphics and 0..4 for Shadows have to stay what they were.
func _rows() -> void:
	_ok(Gfx.LOW == 0 and Gfx.MEDIUM == 1 and Gfx.HIGH == 2 and Gfx.ULTRA == 3, "levels keep their number")
	_ok(Gfx.NAMES.size() == Gfx.LEVEL_SHADOWS.size(), "a shadow row for every level")
	_ok(Game.SHADOW_NAMES.size() == Gfx.CHOICE_SHADOWS.size(), "and for every Shadows setting")
	var want := {[0, 0]: 2048, [1, 0]: 4096, [2, 0]: 4096, [3, 0]: 8192, [2, 1]: 4096, [2, 2]: 2048, [2, 3]: 4096, [0, 4]: 8192, [3, 2]: 2048}
	for k in want:
		var row := Gfx.shadow_row(k[0], k[1])
		_ok(int(Gfx.SHADOW_ROWS[row].size) == int(want[k]), "graphics %d, shadows %d: atlas %d" % [k[0], k[1], want[k]])
	var was := Game.gfx_quality
	for v in Gfx.NAMES.size():
		Game.gfx_quality = v
		Game.save_settings()
		Game.gfx_quality = 0
		Game.load_settings()
		_ok(Game.gfx_quality == v, "Graphics %d comes back from the settings file" % v)
	Game.gfx_quality = was
	Game.save_settings()


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)
