extends Node3D
## Toont alleen de nieuwe pandenrij (#322 v3). De kaart is één CSGCombiner3D, dus verbergen helpt
## niet: de rij wordt losgekoppeld en de rest van de kaart gaat weg.

func _ready() -> void:
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	await get_tree().process_frame
	var row := map.get_node_or_null("Arena/CanalRowEast")
	if row == null:
		print("GEEN RIJ GEVONDEN")
		get_tree().quit()
		return
	row.reparent(self)
	map.queue_free()
	await get_tree().process_frame
	for k in row.get_children():
		var mmi := k as MultiMeshInstance3D
		if mmi and mmi.multimesh and mmi.multimesh.instance_count > 0:
			print("%s: %d at %s" % [k.name, mmi.multimesh.instance_count, mmi.multimesh.get_instance_transform(0).origin])

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 145, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.3, 0.45, 0.65)
	sky.sky_horizon_color = Color(0.85, 0.72, 0.55)
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	we.environment = env
	add_child(we)

	var shots := [
		["front", Vector3(4.0, 4.0, -2.0), Vector3(13.0, 6.0, -2.0)],
		["oblique", Vector3(6.0, 3.0, 10.0), Vector3(13.0, 6.0, 0.0)],
		["wide", Vector3(-6.0, 6.0, 2.0), Vector3(13.0, 6.0, 2.0)],
	]
	for s in shots:
		var cam := Camera3D.new()
		cam.fov = 70.0
		add_child(cam)
		cam.global_position = s[1]
		cam.look_at(s[2])
		cam.current = true
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/rowonly_%s.png" % s[0])
		print("saved /tmp/rowonly_%s.png" % s[0])
		cam.queue_free()
	get_tree().quit()
