extends Node
## Before/after stills of a map's light (#631): the bare map scene, no match, so two runs show the
## same thing. Views come from tools/shot_map.gd. With --pawn a crystal body of each team stands
## in front of the camera, to judge whether a player is readable in that shade.
##   xvfb-run -a godot --path . res://tools/shot_light.tscn -- --map foundry --views flank,hall \
##     --quality 2 --msaa 0 --out /tmp/light --pawn 6
## Files: <map>_<view>_q<quality>.png. --quality takes a list ("0,2,3").

const FRAMES := 4 # rendered frames per still: the shadow atlas and SSAO need a few


func _ready() -> void:
	var o := {"map": "townhouses", "views": "", "quality": "2", "msaa": "0", "out": "/tmp", "pawn": "0", "size": "1120x630"}
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i].begins_with("--") and o.has(args[i].substr(2)):
			o[args[i].substr(2)] = args[i + 1]
	var size := str(o.size).split("x")
	get_window().size = Vector2i(int(size[0]), int(size[1]))
	get_tree().root.msaa_3d = int(o.msaa) as Viewport.MSAA
	var map := (load(str(Maps.info(StringName(o.map)).scene)) as PackedScene).instantiate() as Node3D
	add_child(map)
	var cam := Camera3D.new()
	cam.fov = 80
	cam.far = 700
	add_child(cam)
	cam.current = true
	var all: Dictionary = load("res://tools/shot_map.gd").VIEWS[str(o.map)]
	var views: PackedStringArray = str(o.views).split(",", false)
	if views.is_empty():
		views = PackedStringArray(all.keys())
	DirAccess.make_dir_recursive_absolute(str(o.out))
	var pawns: Array = _pawns() if float(o.pawn) > 0.0 else []
	for i in FRAMES: # CSG builds its meshes after entering the tree
		await get_tree().physics_frame
	for q in str(o.quality).split(","):
		Gfx.apply_global(int(q))
		Gfx.apply_map(map, int(q))
		for v in views:
			cam.look_at_from_position(all[v][0], all[v][1])
			_place(pawns, cam, float(o.pawn))
			for i in FRAMES:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var path := "%s/%s_%s_q%s.png" % [o.out, o.map, v, q]
			get_viewport().get_texture().get_image().save_png(path)
			print("SHOT ok ", path)
	get_tree().quit()


func _pawns() -> Array[Node3D]:
	var tmpl := (load("res://scenes/player.tscn") as PackedScene).instantiate()
	var out: Array[Node3D] = []
	for team in 2:
		var root := Node3D.new()
		add_child(root)
		var body := (tmpl.get_node("BodyMesh") as Node3D).duplicate() as Node3D
		var mat := StandardMaterial3D.new()
		Player.paint_body(mat, team)
		for c in body.get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).set_surface_override_material(0, mat)
		root.add_child(body)
		Player.pose_body(body, 0.0)
		out.append(root)
	tmpl.free()
	return out


## Both bodies on the ground `dist` metres ahead of the camera, a metre and a half apart.
func _place(pawns: Array, cam: Camera3D, dist: float) -> void:
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	for i in pawns.size():
		var at := cam.global_position + fwd * dist + side * (1.6 * i - 0.8)
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 30.0, 1)
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
		var p := pawns[i] as Node3D
		p.global_position = hit.position if hit else at
		p.rotation.y = cam.global_rotation.y + PI
