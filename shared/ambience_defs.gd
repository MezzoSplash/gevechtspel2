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
const ROOFTOPS := {"bed": AIR_BED, "bed_db": BED_DB, "points": [], "oneshots": {}, "zones": []}

# --- Skyline (#551) ---
## High-rise roofs: hard gusty wind as the bed, the antennas on both tall roofs humming, the lift motor in
## each tower room, a loose panel on the mid kiosk rattling now and then and the wind whistling in the
## cable strung between the two tower signs. A helicopter, a plane and a far siren pass by. Reverb in both
## tower rooms and the kiosk (small); the open roofs stay dry.
## Half-turn mirror: every B source has its O twin at (-x, y, -z); kiosk and cable sit on the axis.
const SKYLINE := {
	"bed": DIR + "amb_skyline_bed.wav", "bed_db": BED_DB,
	"points": [
		{"name": "AntennaB", "sound": DIR + "amb_skyline_antenna.wav", "pos": Vector3(32.2, 17.0, 34.8), "db": -22.5, "unit": 2.5, "max": 20.0},
		{"name": "AntennaO", "sound": DIR + "amb_skyline_antenna.wav", "pos": Vector3(-32.2, 17.0, -34.8), "db": -22.5, "unit": 2.5, "max": 20.0},
		{"name": "LiftB", "sound": DIR + "amb_skyline_lift.wav", "pos": Vector3(0.0, 10.5, 28.5), "db": -22.5, "unit": 2.5, "max": 16.0},
		{"name": "LiftO", "sound": DIR + "amb_skyline_lift.wav", "pos": Vector3(0.0, 10.5, -28.5), "db": -22.5, "unit": 2.5, "max": 16.0},
		{"name": "KioskPanel", "sound": DIR + "amb_skyline_rattle.wav", "pos": Vector3(0.0, 7.5, 0.0), "db": -20.0, "unit": 2.5, "max": 20.0, "every": Vector2(5, 12)},
		{"name": "SignCable", "sound": DIR + "amb_skyline_whistle.wav", "pos": Vector3(0.0, 13.3, 0.0), "db": -22.5, "unit": 2.5, "max": 24.0},
	],
	"oneshots": {
		"sounds": [DIR + "amb_skyline_heli.wav", DIR + "amb_skyline_plane.wav", DIR + "amb_skyline_siren.wav"],
		"db": -28.0, "every": Vector2(10, 24), "dist": Vector2(16, 40), "height": Vector2(-6, 20),
	},
	"zones": [
		{"name": "TowerRoomB", "preset": "small", "center": Vector3(0.0, 8.5, 25.0), "size": Vector3(12.0, 5.0, 8.0)},
		{"name": "TowerRoomO", "preset": "small", "center": Vector3(0.0, 8.5, -25.0), "size": Vector3(12.0, 5.0, 8.0)},
		{"name": "Kiosk", "preset": "small", "center": Vector3(0.0, 7.3, 0.0), "size": Vector3(4.0, 2.6, 4.0)},
	],
}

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
