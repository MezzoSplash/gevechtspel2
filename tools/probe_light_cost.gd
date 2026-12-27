extends Node
## Frame time per map and Graphics level (#631), to run before and after a change on a real card:
##   godot --path . res://tools/probe_light_cost.tscn -- --size 2560x1440 --msaa 2
## The bare map from two cameras of tools/shot_map.gd with ten crystal bodies in view, no match.
## `gpu` and `cpu` are the renderer's own times for the 3D view (median, and the 95th percentile of
## the GPU), so a frame cap or vsync does not hide a difference. MSAA: 0 off, 1 = 2x, 2 = 4x, 3 = 8x.
## About a minute for everything; --maps and --quality narrow it down.

const WARM := 60 # frames before measuring: shaders, shadow atlas
const FRAMES := 240
const BODIES := 10
const VIEWS := {"townhouses": ["quay", "alley"], "foundry": ["hall", "yard"], "rooftops": ["court_wide", "alley"], "quay": ["quay_e", "spawn_s"], "skyline": ["street", "west"]}

var o := {"maps": "townhouses,foundry,rooftops,quay,skyline", "quality": "", "msaa": "2", "size": "2560x1440", "frames": str(FRAMES)}
var cam := Camera3D.new()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i].begins_with("--") and o.has(args[i].substr(2)):
			o[args[i].substr(2)] = args[i + 1]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var size := str(o.size).split("x")
	var root := get_tree().root
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(int(size[0]), int(size[1]))
	root.msaa_3d = int(o.msaa) as Viewport.MSAA
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	cam.fov = 90
	add_child(cam)
	cam.current = true
	print("LIGHT COST %s, %s, asked %s, msaa %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method(), o.size, o.msaa])
	var levels: PackedStringArray = str(o.quality).split(",", false)
	if levels.is_empty():
		for i in Gfx.NAMES.size():
			levels.append(str(i))
	for id in str(o.maps).split(","):
		await _map(id, levels)
	print("LIGHT COST DONE (rendered at %s)" % root.get_visible_rect().size)
	get_tree().quit()


func _map(id: String, levels: PackedStringArray) -> void:
	var map := (load(str(Maps.info(StringName(id)).scene)) as PackedScene).instantiate() as Node3D
	add_child(map)
	var views: Dictionary = load("res://tools/shot_map.gd").VIEWS[id]
	var bodies := _bodies()
	for q in levels:
		Gfx.apply_global(int(q))
		Gfx.apply_map(map, int(q))
		for v in VIEWS[id]:
			cam.look_at_from_position(views[v][0], views[v][1])
			_spread(bodies)
			for i in WARM:
				await get_tree().process_frame
			await _measure("%s/%s %s" % [id, v, Gfx.NAMES[int(q)]])
	bodies.queue_free()
	map.queue_free()
	await get_tree().process_frame


func _measure(what: String) -> void:
	var rid := get_tree().root.get_viewport_rid()
	var gpu := PackedFloat32Array()
	var cpu := PackedFloat32Array()
	var t0 := Time.get_ticks_usec()
	for i in int(o.frames):
		await get_tree().process_frame
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / gpu.size()
	gpu.sort()
	cpu.sort()
	print("COST %-26s gpu %6.3f ms  p95 %6.3f  cpu %6.3f  frame %6.3f ms = %4.0f fps" % [what, gpu[gpu.size() / 2], gpu[gpu.size() * 95 / 100], cpu[cpu.size() / 2], ms, 1000.0 / ms])


func _bodies() -> Node3D:
	var all := Node3D.new()
	add_child(all)
	var tmpl := (load("res://scenes/player.tscn") as PackedScene).instantiate()
	for i in BODIES:
		var root := Node3D.new()
		all.add_child(root)
		var body := (tmpl.get_node("BodyMesh") as Node3D).duplicate() as Node3D
		root.add_child(body)
		Player.pose_body(body, 0.0)
	tmpl.free()
	return all


func _spread(all: Node3D) -> void:
	var fwd := -cam.global_basis.z
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	for i in all.get_child_count():
		var at := cam.global_position + fwd * (4.0 + 2.0 * i) + fwd.cross(Vector3.UP) * (1.5 if i % 2 else -1.5)
		(all.get_child(i) as Node3D).global_position = at + Vector3.DOWN * 1.6
