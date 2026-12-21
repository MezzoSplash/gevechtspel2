class_name AmbienceDefs
extends RefCounted
## What each map sounds like when nobody shoots (#546): the data MapAmbience plays. One entry per map id:
##   bed       looping 2D bed (path), `bed_db` its volume
##   points    fixed 3D sources: {name, sound, pos, db, unit, max} and, for a sound that comes back now and
##             then instead of looping (a dog, a horn), `every` = Vector2(min_s, max_s)
##   oneshots  {sounds: [paths], db, every: Vector2(min_s, max_s), dist: Vector2(min_m, max_m),
##             height: Vector2(min_m, max_m)}: one random sound from a random direction around the listener
##   zones     #547 reverb boxes {name, preset: small|large|slap, center, size} (ReverbZones)
## Every ambience file is written at the same mean level (gen_sounds.py AMB_MEAN_DB, -18 dBFS), so the
## volume here is the only knob. check_ambience holds every entry under the footstep budget below.

const DIR := "res://assets/sounds/ambience/"
const FILE_MEAN_DB := -18.0
## The bed: file -18 dBFS + -22 dB = about -40 dBFS mean in the mix.
const BED_DB := -22.0
## Budget against an enemy step (StepSfx: -9 dB, inverse square, unit 7 m): at the same distance an
## ambience source stays this much under the loudest 50 ms of step.wav, the bed under the step at 8 m.
const STEP_MARGIN_DB := 6.0
const BED_REF_M := 8.0

const AIR_BED := DIR + "amb_air_bed.wav"

## One block per map, each its own const, so the map issues (#548-#552) never touch the same lines.

# --- Foundry (#548) ---
## A working foundry at rest: mains hum in the hall, two drop presses, leaking steam at the yard tanks, the
## draught fan on the furnace stack just over the roof and buzzing lamps under the skylight (both on the axis). The map is a half-turn mirror,
## so every source has its twin at (-x, y, -z) or sits on the centre line.
const FOUNDRY := {
	"bed": DIR + "amb_foundry_bed.wav", "bed_db": BED_DB,
	"points": [
		{"name": "PressB", "sound": DIR + "amb_foundry_press.wav", "pos": Vector3(2.2, 2.8, 8.8), "db": -22.5, "unit": 3.0, "max": 30.0},
		{"name": "PressO", "sound": DIR + "amb_foundry_press.wav", "pos": Vector3(-2.2, 2.8, -8.8), "db": -22.5, "unit": 3.0, "max": 30.0},
		{"name": "SteamB", "sound": DIR + "amb_foundry_steam.wav", "pos": Vector3(-18.0, 5.2, -12.0), "db": -22.5, "unit": 2.5, "max": 22.0},
		{"name": "SteamO", "sound": DIR + "amb_foundry_steam.wav", "pos": Vector3(18.0, 5.2, 12.0), "db": -22.5, "unit": 2.5, "max": 22.0},
		{"name": "StackFan", "sound": DIR + "amb_foundry_fan.wav", "pos": Vector3(0.0, 9.5, 0.0), "db": -25.5, "unit": 3.0, "max": 30.0},
		{"name": "HallLamps", "sound": DIR + "amb_foundry_lamp.wav", "pos": Vector3(0.0, 6.6, 0.0), "db": -22.5, "unit": 2.5, "max": 16.0},
	],
	"oneshots": {
		"sounds": [DIR + "amb_foundry_creak.wav", DIR + "amb_foundry_chain.wav", DIR + "amb_foundry_clang.wav"],
		"db": -28.0, "every": Vector2(9, 22), "dist": Vector2(12, 35), "height": Vector2(2, 12),
	},
	"zones": [
		{"name": "Hall", "preset": &"large", "center": Vector3(0.0, 3.5, 0.0), "size": Vector3(23.2, 6.9, 27.2)},
		{"name": "UnderMezzB", "preset": &"small", "center": Vector3(-9.6, 1.3, 5.8), "size": Vector3(4.0, 2.6, 15.6)},
		{"name": "UnderMezzO", "preset": &"small", "center": Vector3(9.6, 1.3, -5.8), "size": Vector3(4.0, 2.6, 15.6)},
		{"name": "ShedB", "preset": &"small", "center": Vector3(-24.0, 1.5, -29.5), "size": Vector3(7.4, 3.1, 6.4)},
		{"name": "ShedO", "preset": &"small", "center": Vector3(24.0, 1.5, 29.5), "size": Vector3(7.4, 3.1, 6.4)},
	],
}

# --- Quay (#549) ---
const QUAY := {"bed": AIR_BED, "bed_db": BED_DB, "points": [], "oneshots": {}, "zones": []}

# --- Rooftops (#550) ---
const ROOFTOPS := {"bed": AIR_BED, "bed_db": BED_DB, "points": [], "oneshots": {}, "zones": []}

# --- Skyline (#551) ---
const SKYLINE := {"bed": AIR_BED, "bed_db": BED_DB, "points": [], "oneshots": {}, "zones": []}

# --- Townhouses (#552) ---
const TOWNHOUSES := {"bed": AIR_BED, "bed_db": BED_DB, "points": [], "oneshots": {}, "zones": []}

# --- end of the map blocks ---

const MAPS := {
	&"foundry": FOUNDRY,
	&"quay": QUAY,
	&"rooftops": ROOFTOPS,
	&"skyline": SKYLINE,
	&"townhouses": TOWNHOUSES,
}


## The config of `map_id`, or an empty one (silence) for a map without an entry.
static func config(map_id: StringName) -> Dictionary:
	return MAPS.get(map_id, {"bed": "", "bed_db": BED_DB, "points": [], "oneshots": {}, "zones": []})
