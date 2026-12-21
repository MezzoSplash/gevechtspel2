extends "res://tools/_ambience_map_check.gd"
## #548: Foundry's own soundscape. Factory hum bed, presses, steam, the stack fan and the hall lamps; metal
## creaks, chains and a far clang as one-shots; the hall is a large room, the sheds and the walk under the
## mezzanines are small ones, the yard stays dry.


func _ready() -> void:
	check_map(&"foundry", {
		"points": ["PressB", "PressO", "SteamB", "SteamO", "StackFan", "HallLamps"],
		"oneshots": ["amb_foundry_creak.wav", "amb_foundry_chain.wav", "amb_foundry_clang.wav"],
		"zones": [
			[Vector3(0, 1.6, 10), &"large"], # hall floor beside the press
			[Vector3(9.6, 1.0, -8), &"small"], # under the orange mezzanine (inside the hall)
			[Vector3(-24, 1.6, -29.5), &"small"], # blue shed
			[Vector3(24, 1.6, 29.5), &"small"], # orange shed
			[Vector3(0, 1.6, 30), &""], # the yard
			[Vector3(-28, 1.6, 0), &""], # the flank
			[Vector3(0, 9, 0), &""], # on the hall roof
		],
		"bounds": AABB(Vector3(-32.4, -1, -45.4), Vector3(64.8, 31, 90.8)),
	})
	finish()
