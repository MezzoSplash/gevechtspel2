extends "res://tools/_ambience_map_check.gd"
## #549: Quay's own soundscape. Waves and sea wind as the bed, water under the jetties, mooring lines, the
## gantry and its pennant; gulls, a foghorn and a far ship as one-shots; the sheds are large rooms, the
## office floors small ones, the basin and the kades stay dry.


func _ready() -> void:
	check_map(&"quay", {
		"points": ["LapB", "LapO", "RopeB", "RopeO", "Crane", "Pennant"],
		"oneshots": ["amb_quay_gull.wav", "amb_quay_foghorn.wav", "amb_quay_ship.wav"],
		"zones": [
			[Vector3(-24, 1.6, 36), &"large"], # blue west shed
			[Vector3(-24, 1.6, -42), &"large"], # orange east shed
			[Vector3(-25.5, 5.6, 2), &"small"], # blue office, ground floor
			[Vector3(25.5, 9.6, -2), &"small"], # orange office, top floor
			[Vector3(0, 1.6, 0), &""], # the basin under the gantry
			[Vector3(-25, 5.6, 15), &""], # the blue kade
			[Vector3(-24, 11.6, 39), &""], # on a shed roof
		],
		"bounds": AABB(Vector3(-46, -6, -62), Vector3(92, 36, 124)),
	})
	finish()
