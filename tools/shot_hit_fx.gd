extends Node
## Renders one local shot on a pawn (and one on a wall) from the side, for before/after shots of the
## hit effects (#528). Runs the real WeaponFx.simulate_pellets path, so the same tool shows whatever
## the branch does. Needs a display (xvfb-run). Out: SHOT_OUT (default /tmp/hit_fx.png).
##   xvfb-run -a godot --path . --resolution 1280x800 res://tools/shot_hit_fx.tscn

const LIFT := Vector3(0, 40, 0) # in the open air above Townhouses, lit by its sun and sky


func _pawn(pos: Vector3, id: int, team: int) -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = id
	p.team_id = team
	p.position = pos
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.weapon.set_process(false)
	return p


func _ready() -> void:
	var out := OS.get_environment("SHOT_OUT")
	if out.is_empty():
		out = "/tmp/hit_fx.png"
	add_child((load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate())
	var shooter := _pawn(LIFT, 5, 0) # no local peer id: neither pawn takes the camera
	var target := _pawn(LIFT + Vector3(0, 0, -6), 6, 1)
	target.rotation.y = PI
	target.set_process(true) # the body is posed in _process
	target.is_dead = false
	target.body_mesh.visible = true
	var wall := CSGBox3D.new()
	wall.size = Vector3(3, 3, 0.4)
	wall.use_collision = true
	wall.position = LIFT + Vector3(2.2, 1.5, -7.5)
	add_child(wall)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 50
	cam.look_at_from_position(LIFT + Vector3(3.2, 1.6, -3.6), LIFT + Vector3(0.8, 1.1, -6.4), Vector3.UP)
	cam.current = true
	for i in 6:
		await get_tree().physics_frame
	cam.current = true
	await RenderingServer.frame_post_draw
	var w := shooter.weapon
	var eye := LIFT + Vector3(0, 1.3, 0)
	Engine.time_scale = 0.04 # slow frames on llvmpipe would let a 40-70 ms effect end before the draw
	WeaponFx.simulate_pellets(w, eye, target.global_position + Vector3(0, 1.1, 0) - eye, 0.0, 7)
	WeaponFx.simulate_pellets(w, eye, wall.global_position + Vector3(0, -0.4, 0) - eye, 0.0, 7)
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("SHOT: ", out)
	Engine.time_scale = 1.0
	get_tree().quit()
