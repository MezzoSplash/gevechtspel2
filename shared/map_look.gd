class_name MapLook
## One look for every map (#525). Each map scene keeps its own sky, sun, `ambient_light_color`
## and `fog_light_color`; everything in BASE is the same on all of them, so a match on Foundry
## reads like the same game as one on Quay. `tools/check_map_look` fails when a map drifts.
## `Gfx.apply_map` still caps SSAO (High), glow and fog (Medium and up) per quality level.
## The recipe Quay and Skyline already had: AgX, SSAO, soft glow on emission only, depth fog and
## a light grade. The shade fill is a flat colour: sky ambient alone left shadows too dark to spot
## a pawn in. Change it here and in the map scenes together.

const BASE := {
	"ambient_light_source": Environment.AMBIENT_SOURCE_COLOR,
	"ambient_light_energy": 1.4,
	"reflected_light_source": Environment.REFLECTION_SOURCE_SKY,
	"tonemap_mode": Environment.TONE_MAPPER_AGX,
	"tonemap_exposure": 1.15,
	"ssao_enabled": true,
	"ssao_radius": 1.2,
	"ssao_intensity": 1.6,
	"ssao_power": 1.4,
	"ssao_detail": 0.4,
	"ssao_light_affect": 0.15,
	"glow_enabled": true,
	"glow_intensity": 0.5,
	"glow_strength": 0.9,
	"glow_bloom": 0.0,
	"glow_blend_mode": Environment.GLOW_BLEND_MODE_SCREEN,
	"glow_hdr_threshold": 1.3,
	"fog_enabled": true,
	"fog_mode": Environment.FOG_MODE_DEPTH,
	"fog_density": 0.35,
	"fog_sky_affect": 0.0,
	"fog_depth_begin": 35.0,
	"fog_depth_end": 210.0,
	"fog_depth_curve": 1.5,
	"adjustment_enabled": true,
	"adjustment_contrast": 1.06,
	"adjustment_saturation": 1.08,
}


## Keys in BASE where `env` differs, as "key: has X, wants Y" lines. Empty = on the look.
static func drift(env: Environment) -> PackedStringArray:
	var out: PackedStringArray = []
	for k in BASE:
		var want = BASE[k]
		var has = env.get(k)
		var same: bool = is_equal_approx(float(has), float(want)) if want is float else has == want
		if not same:
			out.append("%s: has %s, wants %s" % [k, has, want])
	return out
