extends Node3D
## Prikt horizontale stralen door de kaart om te vinden waar blinde verticale vlakken staan.

func _ready() -> void:
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	for i in 4:
		await get_tree().physics_frame
	var space := map.get_world_3d().direct_space_state
	for y in [4.5, 5.5, 6.5, 7.5, 8.5, 9.5]:
		for z in [-36, -30, -20, -10, -4, 4, 10, 20, 30, 36]:
			for dir in [-1.0, 1.0]:
				var from := Vector3(dir * 0.5, y, float(z))
				var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(dir * 40.0, 0, 0))
				q.collision_mask = 1
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					continue
				var p: Vector3 = hit["position"]
				var n: Vector3 = hit["normal"]
				if absf(n.y) > 0.5:
					continue
				print("y=%.1f z=%3d dir=%+.0f  x=%6.2f  normaal=(%.2f,%.2f,%.2f)" % [y, z, dir, p.x, n.x, n.y, n.z])
	get_tree().quit()
