extends "res://tools/_ambience_map_check.gd"
## #550: Rooftops' own soundscape. City murmur bed, AC units, drainpipes, the sign and the flagpole on the
## courtyard cross; sirens, horns and pigeons as one-shots; both buildings and the space under the decks are
## small rooms, the courtyard and the roofs stay dry.


func _ready() -> void:
	check_map(&"rooftops", {
		"points": ["ACSouth", "ACNorth", "DripWest", "DripEast", "Sign", "Flagpole"],
		"oneshots": ["amb_rooftops_siren.wav", "amb_rooftops_horn.wav", "amb_rooftops_pigeons.wav"],
		"zones": [
			[Vector3(-4, 1.6, 18), &"small"], # inside the south building
			[Vector3(4, 1.6, -23), &"small"], # inside the north building
			[Vector3(-21, 1.6, 24), &"small"], # under the west deck
			[Vector3(0, 1.6, 8), &""], # the courtyard
			[Vector3(-2, 8.4, 20), &""], # on the south roof
			[Vector3(-13.2, 7.6, 0), &""], # on the west bridge
		],
		"bounds": AABB(Vector3(-29.2, -1, -41.2), Vector3(58.4, 21, 82.4)),
	})
	finish()
