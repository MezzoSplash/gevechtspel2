extends "res://tools/_ambience_map_check.gd"
## #551: Skyline's own soundscape. Gusty wind bed, antennas, lift motors, a rattling kiosk panel and a
## whistling cable; helicopter, plane and siren as one-shots; both tower rooms and the kiosk are small rooms,
## the open roofs stay dry.


func _ready() -> void:
	check_map(&"skyline", {
		"points": ["AntennaB", "AntennaO", "LiftB", "LiftO", "KioskPanel", "SignCable"],
		"oneshots": ["amb_skyline_heli.wav", "amb_skyline_plane.wav", "amb_skyline_siren.wav"],
		"zones": [
			[Vector3(2, 7.6, 24), &"small"], # blue tower room
			[Vector3(-2, 7.6, -24), &"small"], # orange tower room
			[Vector3(0.5, 7.6, 0.5), &"small"], # inside the kiosk
			[Vector3(8, 7.6, 0), &""], # on the mid roof
			[Vector3(0, 13.6, 25.5), &""], # on the blue tower roof
			[Vector3(-27, 7.6, 15), &""], # on a west roof
		],
		"bounds": AABB(Vector3(-34, -30, -50), Vector3(68, 52, 100)),
	})
	finish()
