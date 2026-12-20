extends Node
## Renders bullet impacts on three walls side by side, brick, steel and wood, each with the real
## Townhouses material, for before/after shots of #528 point 3. Runs the real WeaponFx.simulate_pellets
## path, so the same tool shows whatever the branch does. Needs a display (xvfb-run).
## Out: SHOT_OUT (default /tmp/impact_surface.png).
##   xvfb-run -a godot --path . --resolution 1280x800 res://tools/shot_impact_surface.tscn

const LIFT := Vector3(0, 40, 0) # in the open air above Townhouses, lit by its sun and sky
const WALLS := ["Mat_brick_w", "Mat_steel", "Mat_wood"]
const SIM_TIME := 0.05 # seconds of effect time between the shots and the picture


func _ready() -> void:
	var out := OS.get_environment("SHOT_OUT")
	if out.is_empty():
		out = "/tmp/impact_surface.png"
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate()
	add_child(map)
	var mats := {}
	for node in map.find_children("*", "CSGShape3D", true, false):
		var m := SurfaceKind.material_of(node as CSGShape3D)
		if m and m.resource_scene_unique_id in WALLS:
			mats[m.resource_scene_unique_id] = m
	var shooter := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	shooter.peer_id = 5 # no local peer id: the pawn does not take the camera
	shooter.position = LIFT
	add_child(shooter)
	shooter.set_physics_process(false)
	shooter.set_process(false)
	shooter.weapon.set_process(false)
	var walls: Array[CSGBox3D] = []
	for i in WALLS.size():
		var wall := CSGBox3D.new()
		wall.size = Vector3(1.6, 2.4, 0.3)
		wall.use_collision = true
		wall.material = mats.get(WALLS[i])
		wall.position = LIFT + Vector3((i - 1) * 1.7, 1.3, -4.0)
		add_child(wall)
		walls.append(wall)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 45
	cam.look_at_from_position(LIFT + Vector3(1.8, 1.6, -0.6), LIFT + Vector3(0, 1.2, -4.0), Vector3.UP)
	for i in 6:
		await get_tree().physics_frame
	cam.current = true
	await RenderingServer.frame_post_draw
	var eye := LIFT + Vector3(0, 1.3, 0)
	Engine.time_scale = 0.001 # the first frame after the shots compiles shaders and can take seconds
	for wall in walls:
		for k in 3:
			var aim := wall.global_position + Vector3((k - 1) * 0.35, 0.3 - k * 0.3, 0.15)
			WeaponFx.simulate_pellets(shooter.weapon, eye, aim - eye, 0.0, 7)
	# llvmpipe frames are slow and uneven: step time so the effects run SIM_TIME, then draw.
	var simulated := 0.0
	var last := Time.get_ticks_usec()
	while simulated < SIM_TIME:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var real := (now - last) / 1e6
		simulated += real * Engine.time_scale
		last = now
		Engine.time_scale = clampf((SIM_TIME - simulated) / 2.0 / maxf(real, 0.05), 0.0005, 1.0)
	Engine.time_scale = 0.0001
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("SHOT: ", out, " (", snappedf(simulated, 0.001), " s of effects)")
	Engine.time_scale = 1.0
	get_tree().quit()
