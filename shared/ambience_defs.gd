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
const FOUNDRY := {"bed": AIR_BED, "bed_db": BED_DB, "points": [], "oneshots": {}, "zones": []}

# --- Quay (#549) ---
## Harbour: waves and sea wind as the bed, water slapping under both jetties, a mooring line creaking now
## and then at the kade edge, the gantry's hum and groan and its pennant overhead. Gulls, a foghorn and a
## passing ship come from far off. Reverb in the four sheds (large) and both office floors (small).
## Half-turn mirror: every B source has its O twin at (-x, y, -z); the gantry sits on the axis.
const QUAY := {
	"bed": DIR + "amb_quay_bed.wav", "bed_db": BED_DB,
	"points": [
		{"name": "LapB", "sound": DIR + "amb_quay_lap.wav", "pos": Vector3(-16.4, 0.3, -1.6), "db": -21.0, "unit": 2.5, "max": 20.0},
		{"name": "LapO", "sound": DIR + "amb_quay_lap.wav", "pos": Vector3(16.4, 0.3, 1.6), "db": -21.0, "unit": 2.5, "max": 20.0},
		{"name": "RopeB", "sound": DIR + "amb_quay_rope.wav", "pos": Vector3(-18.6, 0.5, 20.0), "db": -14.0, "unit": 2.5, "max": 20.0, "every": Vector2(6, 14)},
		{"name": "RopeO", "sound": DIR + "amb_quay_rope.wav", "pos": Vector3(18.6, 0.5, -20.0), "db": -14.0, "unit": 2.5, "max": 20.0, "every": Vector2(6, 14)},
		{"name": "Crane", "sound": DIR + "amb_quay_crane.wav", "pos": Vector3(0.0, 9.9, 0.0), "db": -25.5, "unit": 3.0, "max": 30.0},
		{"name": "Pennant", "sound": DIR + "amb_quay_flag.wav", "pos": Vector3(0.0, 14.2, 0.0), "db": -21.0, "unit": 2.5, "max": 20.0},
	],
	"oneshots": {
		"sounds": [DIR + "amb_quay_gull.wav", DIR + "amb_quay_foghorn.wav", DIR + "amb_quay_ship.wav"],
		"db": -28.0, "every": Vector2(9, 22), "dist": Vector2(14, 38), "height": Vector2(3, 16),
	},
	"zones": [
		{"name": "WestShedB", "preset": "large", "center": Vector3(-24.0, 1.6, 39.0), "size": Vector3(17.2, 3.2, 19.2)},
		{"name": "EastShedB", "preset": "large", "center": Vector3(24.0, 1.6, 39.0), "size": Vector3(17.2, 3.2, 19.2)},
		{"name": "WestShedO", "preset": "large", "center": Vector3(24.0, 1.6, -39.0), "size": Vector3(17.2, 3.2, 19.2)},
		{"name": "EastShedO", "preset": "large", "center": Vector3(-24.0, 1.6, -39.0), "size": Vector3(17.2, 3.2, 19.2)},
		{"name": "OfficeLowB", "preset": "small", "center": Vector3(-25.5, 5.7, 0.0), "size": Vector3(10.0, 3.4, 9.0)},
		{"name": "OfficeLowO", "preset": "small", "center": Vector3(25.5, 5.7, 0.0), "size": Vector3(10.0, 3.4, 9.0)},
		{"name": "OfficeHighB", "preset": "small", "center": Vector3(-25.5, 9.6, 0.0), "size": Vector3(10.0, 3.6, 9.0)},
		{"name": "OfficeHighO", "preset": "small", "center": Vector3(25.5, 9.6, 0.0), "size": Vector3(10.0, 3.6, 9.0)},
	],
}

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
