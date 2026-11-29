extends Node3D
## Snelle losse opname van de kadegevel, om te testen welke laag de losse vlakken maakt.

func _toggle(n: Node, hide: String) -> void:
	var hit := str(n.name).contains(hide)
	if n is MultiMeshInstance3D:
		(n as Node3D).visible = not hit
	for c in n.get_children():
		_toggle(c, hide)


func _ready() -> void:
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	await get_tree().process_frame
	var hide := ""
	var argv := OS.get_cmdline_user_args()
	if argv.size() == 1:
		hide = argv[0]
		for n in get_children():
			_toggle(n, hide)
	var cam := Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	var args := OS.get_cmdline_user_args()
	var at := Vector3(5.4, 1.7, 20.0)
	var look := Vector3(11.0, 3.2, 21.5)
	if args.size() >= 6:
		at = Vector3(float(args[0]), float(args[1]), float(args[2]))
		look = Vector3(float(args[3]), float(args[4]), float(args[5]))
	cam.global_position = at
	cam.look_at(look)
	cam.current = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/kade_probe.png")
	print("saved /tmp/kade_probe.png")
	get_tree().quit()
