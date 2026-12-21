extends "res://tools/_ambience_map_check.gd"
## #552: Townhouses' own soundscape. Quiet neighbourhood bed, radios behind windows, dogs in the back
## gardens, the creaking yard cranes; bike bell, door, mower and wind chime as one-shots; a slapback down
## in the canal, small rooms under both roof decks, the streets and gardens stay dry.


func _ready() -> void:
	check_map(&"townhouses", {
		"points": ["RadioB", "RadioO", "DogB", "DogO", "CraneBlue", "CraneOrange"],
		"oneshots": ["amb_townhouses_bell.wav", "amb_townhouses_door.wav", "amb_townhouses_mower.wav", "amb_townhouses_chime.wav"],
		"zones": [
			[Vector3(0, -1.4, 12), &"slap"], # down in the canal
			[Vector3(-20, 1.6, 37), &"small"], # under the blue roof deck
			[Vector3(20, 1.6, -37), &"small"], # under the orange roof deck
			[Vector3(8, 1.6, 10), &""], # on the canal quay
			[Vector3(-28, 1.6, 2), &""], # a back garden
			[Vector3(-21, 10.6, 37), &""], # on the roof deck
		],
		"bounds": AABB(Vector3(-32.8, -4, -48.8), Vector3(65.6, 34, 97.6)),
	})
	finish()
