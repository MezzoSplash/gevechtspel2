extends Node
## Renders the tracer of every gun, stacked with its name, for before/after shots of #528 point 4.
## Runs the real WeaponFx.spawn_tracer, so the same tool shows whatever the branch does. Needs a
## display (xvfb-run). SHOT_OUT (default /tmp/tracers.png) is taken SHOT_AT seconds after the shots
## (default 0.02).
##   xvfb-run -a godot --path . --resolution 1280x800 res://tools/shot_tracers.tscn

const LIFT := Vector3(0, 40, 0) # in the open air above Townhouses, lit by its sun and sky
const GUNS := [&"pistol", &"smg", &"rifle", &"lmg", &"revolver", &"sniper", &"shotgun", &"slug"]


func _ready() -> void:
	var out := OS.get_environment("SHOT_OUT")
	if out.is_empty():
		out = "/tmp/tracers.png"
	var at := float(OS.get_environment("SHOT_AT")) if OS.has_environment("SHOT_AT") else 0.02
	add_child((load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate())
	var shooter := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	shooter.peer_id = 5 # no local peer id: the pawn does not take the camera
	shooter.position = LIFT + Vector3(0, -20, 0)
	add_child(shooter)
	shooter.set_physics_process(false)
	shooter.set_process(false)
	shooter.weapon.set_process(false)
	for i in GUNS.size():
		var label := Label3D.new()
		label.text = String(GUNS[i])
		label.font_size = 48
		label.pixel_size = 0.004
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.position = LIFT + Vector3(-2.3, 2.6 - i * 0.32, -4.0)
		add_child(label)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 50
	cam.look_at_from_position(LIFT + Vector3(-0.4, 1.5, -0.2), LIFT + Vector3(-0.4, 1.5, -4.0), Vector3.UP)
	for i in 6:
		await get_tree().physics_frame
	cam.current = true
	await RenderingServer.frame_post_draw
	Engine.time_scale = 0.001 # the first frame after the shots compiles shaders and can take seconds
	for i in GUNS.size():
		shooter.weapon.def = Game.weapon_def(GUNS[i])
		var y := 2.6 - i * 0.32
		WeaponFx.spawn_tracer(shooter.weapon, LIFT + Vector3(-2.0, y, -4.0), LIFT + Vector3(14.0, y, -4.6))
	# Effects run on the process delta, which the engine caps well below a slow frame's real time,
	# so add up that delta and aim the time scale at what is left.
	var simulated := 0.0
	while simulated < at:
		await get_tree().process_frame
		var step := get_process_delta_time()
		simulated += step
		var base := step / maxf(Engine.time_scale, 0.0001) # this frame's delta at time scale 1
		Engine.time_scale = clampf((at - simulated) / 2.0 / maxf(base, 0.001), 0.0005, 1.0)
	Engine.time_scale = 0.0001
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("SHOT: ", out, " (", snappedf(simulated, 0.001), " s after the shots)")
	Engine.time_scale = 1.0
	get_tree().quit()
