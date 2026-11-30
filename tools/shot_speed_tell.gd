extends Node3D
## Meet en toont de #326-effecten (seam-gloed + trail) op tien bewegende poppen, met en zonder.
## `-- --on` rendert met effect, zonder argument zonder effect; beide printen de draw calls.

const PAWNS := 10
const CAM_AT := Vector3(0.0, 2.0, 3.0)
const CAM_LOOK := Vector3(0.0, 1.3, -6.0)

func _ready() -> void:
	var with_fx := OS.get_cmdline_user_args().has("--on")
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	await get_tree().process_frame

	var cam := Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	cam.global_position = CAM_AT
	cam.look_at(CAM_LOOK)
	cam.current = true

	var body := BoxMesh.new()
	body.size = Vector3(0.62, 1.8, 0.42)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.55, 0.3, 0.22)
	skin.roughness = 0.8

	var tells: Array = []
	for i in PAWNS:
		var x := -9.0 + float(i % 5) * 4.5
		var z := -2.0 - float(i / 5) * 4.0
		var at := Vector3(x, 0.9, z)
		var pop := MeshInstance3D.new()
		pop.mesh = body
		pop.material_override = skin
		pop.position = at
		add_child(pop)
		if with_fx:
			var tell := Node3D.new()
			tell.set_script(load("res://scripts/speed_tell.gd"))
			add_child(tell)
			tell.position = at
			tells.append(tell)

	# Een seconde aanloop: de trail vult zich en de gloed loopt op.
	for f in 40:
		for t in tells:
			t.tick(17.0, t.position + Vector3(0, 0, 0.02 * float(f)), 1.0 / 60.0)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var tag := "on" if with_fx else "off"
	var path := "/tmp/speed_tell_%s.png" % tag
	get_viewport().get_texture().get_image().save_png(path)
	print("SPEED TELL %s: draw_calls=%d primitives=%d saved=%s" % [tag, draws, prims, path])
	get_tree().quit()
