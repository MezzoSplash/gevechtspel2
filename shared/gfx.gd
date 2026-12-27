class_name Gfx
## Graphics quality. The map scene carries the full look (sky, AgX, SSAO, glow, depth fog,
## world paint); this switches the heavy parts per level. Low is close to the old flat look, High
## is the default and Ultra (#631) is for a card with room to spare.
## Nothing here changes collision or anything the server simulates.
## Saved as a number: only ever add a level at the end.

enum { LOW, MEDIUM, HIGH, ULTRA }
const NAMES := ["Low", "Medium", "High", "Ultra"]

## The one table of shadow qualities, for the Graphics level and for the Shadows setting alike.
## `soft`: edges widen with the distance to what casts them (the sun's light_angular_distance).
## That looks up the shadow map twice, so the cheap rows go without.
const SHADOW_ROWS := [
	{"size": 2048, "bits16": false, "filter": RenderingServer.SHADOW_QUALITY_HARD, "soft": false},
	{"size": 4096, "bits16": true, "filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "soft": false},
	{"size": 4096, "bits16": true, "filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, "soft": true},
	{"size": 8192, "bits16": true, "filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "soft": true},
	{"size": 8192, "bits16": true, "filter": RenderingServer.SHADOW_QUALITY_SOFT_ULTRA, "soft": true},
]
const LEVEL_SHADOWS := [0, 1, 2, 4] # row per Graphics level
const CHOICE_SHADOWS := [-1, -1, 0, 1, 3] # row per Shadows setting (Game.SHADOW_NAMES); Auto and Off have none


## The SHADOW_ROWS index for a Graphics level and a Shadows setting together.
static func shadow_row(level: int, choice := 0) -> int:
	var own: int = CHOICE_SHADOWS[clampi(choice, 0, CHOICE_SHADOWS.size() - 1)]
	return own if own >= 0 else int(LEVEL_SHADOWS[clampi(level, LOW, ULTRA)])


## Global shader detail, shadow filter/size. Call once per level change (any viewport).
static func apply_global(level: int) -> void:
	RenderingServer.global_shader_parameter_set(&"world_detail", 0.0 if level == LOW else 1.0)
	if level >= ULTRA:
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, false, 0.5, 2, 50.0, 300.0)
	elif level == HIGH:
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	apply_shadow_row(null, shadow_row(level))


## Atlas and filter of a row, and on `map` whether the sun's shadow edges widen.
static func apply_shadow_row(map: Node, row: int) -> void:
	var r: Dictionary = SHADOW_ROWS[row]
	RenderingServer.directional_shadow_atlas_set_size(int(r.size), bool(r.bits16))
	RenderingServer.directional_soft_shadow_filter_set_quality(r.filter)
	for l in suns(map):
		if not l.has_meta(&"gfx_angle"):
			l.set_meta(&"gfx_angle", l.light_angular_distance)
		l.light_angular_distance = float(l.get_meta(&"gfx_angle")) if bool(r.soft) else 0.0


static func suns(map: Node) -> Array[DirectionalLight3D]:
	var out: Array[DirectionalLight3D] = []
	if map:
		for n in map.find_children("*", "DirectionalLight3D", true, false):
			out.append(n as DirectionalLight3D)
	return out


## Per map: the scene's own wishes are remembered once, then capped by the level.
static func apply_map(map: Node, level: int) -> void:
	if map == null:
		return
	for we in map.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env == null:
			continue
		if not env.has_meta(&"gfx_base"):
			env.set_meta(&"gfx_base", {"ssao": env.ssao_enabled, "glow": env.glow_enabled, "fog": env.fog_enabled})
		var base: Dictionary = env.get_meta(&"gfx_base")
		env.ssao_enabled = bool(base.ssao) and level >= HIGH
		env.glow_enabled = bool(base.glow) and level >= MEDIUM
		env.fog_enabled = bool(base.fog) and level >= MEDIUM
	for l in suns(map):
		if not l.has_meta(&"gfx_dist"):
			l.set_meta(&"gfx_dist", l.directional_shadow_max_distance)
		l.directional_shadow_max_distance = minf(float(l.get_meta(&"gfx_dist")), 60.0 if level == LOW else 1000.0)
		l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if level == LOW else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	apply_shadow_row(map, shadow_row(level))
