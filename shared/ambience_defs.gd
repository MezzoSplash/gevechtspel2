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
## A quiet canal neighbourhood: birds, soft wind and a far street as the bed, a radio behind a window in
## each canal row, a dog in each back garden that barks now and then, and the two yard cranes creaking on
## top of the outer walls (Blue's wooden beam in the south, Orange's steel jib in the north). A bike bell,
## a door slam, a far mower and a wind chime come and go. Down in the canal the walls give a slapback;
## under both roof decks it is a small covered alley.
## Half-turn mirror: radio and dog have their twin at (-x, y, -z); the cranes are the landmarks of
## TownhousesLandmarks, one per spawn yard on the axis.
const TOWNHOUSES := {
	"bed": DIR + "amb_townhouses_bed.wav", "bed_db": BED_DB,
	"points": [
		{"name": "RadioB", "sound": DIR + "amb_townhouses_radio.wav", "pos": Vector3(-11.5, 2.0, 5.2), "db": -22.5, "unit": 2.5, "max": 16.0},
		{"name": "RadioO", "sound": DIR + "amb_townhouses_radio.wav", "pos": Vector3(11.5, 2.0, -5.2), "db": -22.5, "unit": 2.5, "max": 16.0},
		{"name": "DogB", "sound": DIR + "amb_townhouses_dog.wav", "pos": Vector3(-28.0, 0.5, 2.0), "db": -22.5, "unit": 2.5, "max": 24.0, "every": Vector2(10, 24)},
		{"name": "DogO", "sound": DIR + "amb_townhouses_dog.wav", "pos": Vector3(28.0, 0.5, -2.0), "db": -22.5, "unit": 2.5, "max": 24.0, "every": Vector2(10, 24)},
		{"name": "CraneBlue", "sound": DIR + "amb_townhouses_crane.wav", "pos": Vector3(0.0, 17.5, 46.5), "db": -22.5, "unit": 2.5, "max": 24.0},
		{"name": "CraneOrange", "sound": DIR + "amb_townhouses_crane.wav", "pos": Vector3(0.0, 18.0, -45.5), "db": -22.5, "unit": 2.5, "max": 24.0},
	],
	"oneshots": {
		"sounds": [DIR + "amb_townhouses_bell.wav", DIR + "amb_townhouses_door.wav", DIR + "amb_townhouses_mower.wav", DIR + "amb_townhouses_chime.wav"],
		"db": -28.0, "every": Vector2(9, 22), "dist": Vector2(12, 35), "height": Vector2(0, 6),
	},
	"zones": [
		{"name": "Canal", "preset": "slap", "center": Vector3(0.0, -1.4, 0.0), "size": Vector3(10.0, 3.2, 76.0)},
		{"name": "UnderDeckB", "preset": "small", "center": Vector3(-21.0, 4.3, 37.0), "size": Vector3(18.6, 8.6, 6.0)},
		{"name": "UnderDeckO", "preset": "small", "center": Vector3(21.0, 4.3, -37.0), "size": Vector3(18.6, 8.6, 6.0)},
	],
}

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
