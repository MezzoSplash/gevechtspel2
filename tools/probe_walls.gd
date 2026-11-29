extends Node3D
## Prikt horizontale stralen door de kaart om te vinden waar blinde verticale vlakken staan.

func _ready() -> void:
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	for i in 4:
		await get_tree().physics_frame
	var space := map.get_world_3d().direct_space_state
	for y in [1.5, 3.0, 4.5, 6.0, 7.5]:
		for z in [28, 24, 20, 16, 12, 8, 4, 0, -4, -8]:
			for dir in [-1.0, 1.0]:
				var from := Vector3(-28.0, y, float(z))
				var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(dir * 18.0, 0, 0))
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
