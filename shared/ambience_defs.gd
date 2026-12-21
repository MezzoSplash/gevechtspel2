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
