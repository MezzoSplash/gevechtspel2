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
const QUAY := {"bed": AIR_BED, "bed_db": BED_DB, "points": [], "oneshots": {}, "zones": []}

# --- Rooftops (#550) ---
## City roofs: a far city murmur as the bed, the AC units humming on both roofs, a drainpipe dripping by
## each deck post, and on the courtyard's cross a buzzing sign with a flagpole above it. Sirens, car horns
## and pigeons come from the streets around. Reverb inside both buildings and under the decks (small).
## Half-turn mirror: every south (B) source has its north (O) twin at (-x, y, -z); sign and flag sit on the axis.
const ROOFTOPS := {
	"bed": DIR + "amb_rooftops_bed.wav", "bed_db": BED_DB,
	"points": [
		{"name": "ACSouth", "sound": DIR + "amb_rooftops_ac.wav", "pos": Vector3(-2.8, 6.8, 18.9), "db": -22.5, "unit": 2.5, "max": 20.0},
		{"name": "ACNorth", "sound": DIR + "amb_rooftops_ac.wav", "pos": Vector3(2.8, 6.8, -18.9), "db": -22.5, "unit": 2.5, "max": 20.0},
		{"name": "DripWest", "sound": DIR + "amb_rooftops_drip.wav", "pos": Vector3(-22.1, 1.9, 23.1), "db": -20.0, "unit": 2.5, "max": 16.0},
		{"name": "DripEast", "sound": DIR + "amb_rooftops_drip.wav", "pos": Vector3(22.1, 1.9, -23.1), "db": -20.0, "unit": 2.5, "max": 16.0},
		{"name": "Sign", "sound": DIR + "amb_rooftops_sign.wav", "pos": Vector3(0.0, 5.4, 0.0), "db": -22.5, "unit": 2.5, "max": 18.0},
		{"name": "Flagpole", "sound": DIR + "amb_rooftops_flag.wav", "pos": Vector3(0.0, 8.5, 0.0), "db": -20.0, "unit": 2.5, "max": 20.0},
	],
	"oneshots": {
		"sounds": [DIR + "amb_rooftops_siren.wav", DIR + "amb_rooftops_horn.wav", DIR + "amb_rooftops_pigeons.wav"],
		"db": -28.0, "every": Vector2(9, 22), "dist": Vector2(14, 38), "height": Vector2(-2, 10),
	},
	"zones": [
		{"name": "SouthInside", "preset": "small", "center": Vector3(0.0, 1.6, 20.6), "size": Vector3(27.2, 3.2, 12.0)},
		{"name": "NorthInside", "preset": "small", "center": Vector3(0.0, 1.6, -20.6), "size": Vector3(27.2, 3.2, 12.0)},
		{"name": "UnderDeckWest", "preset": "small", "center": Vector3(-21.4, 1.9, 24.1), "size": Vector3(10.4, 3.8, 5.8)},
		{"name": "UnderDeckEast", "preset": "small", "center": Vector3(21.4, 1.9, -24.1), "size": Vector3(10.4, 3.8, 5.8)},
	],
}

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
