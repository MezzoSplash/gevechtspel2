extends Node
## #161 top-down picture of a map's Defuse sites (needs a display: xvfb-run, --rendering-driver opengl3):
## the sites as discs with their letter, both yards, the navmesh walk from each yard to each site
## (attackers red from the +Z yard, defenders blue from the -Z yard), the defenders' rotation A-B
## (yellow) and 10 m grid labels. Not a check (run_checks skips shot_*).
##   xvfb-run -a godot --rendering-driver opengl3 --path . --resolution 1400x1400 \
##     res://tools/shot_defuse_sites.tscn -- --map quay [--sites "A:x,y,z,r;B:x,y,z,r"] [--out /tmp/x.png]
## Without --sites it draws the map's own bomb_sites. A close-up: --centre x,z --size 44 [--tilt 35]
## (degrees off straight down, looking north, so walls and cover show); --title puts a line on top.
const M := preload("res://tools/defuse_site_metrics.gd")
const SITE_COL := Color(1.0, 0.72, 0.22, 0.55)
const ATT_COL := Color(0.95, 0.25, 0.2)
const DEF_COL := Color(0.25, 0.55, 1.0)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var map := &"quay"
	var sites_arg := ""
	var out := ""
	var title := ""
	var centre := Vector2.ZERO
	var view := 0.0
	var tilt := 0.0
	for i in args.size():
		var nxt := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--map":
				map = StringName(nxt)
			"--sites":
				sites_arg = nxt
			"--out":
				out = nxt
			"--title":
				title = nxt
			"--centre": # x,z: a close-up around this point
				var c := nxt.split(",")
				centre = Vector2(float(c[0]), float(c[1]))
			"--size":
				view = float(nxt)
			"--tilt": # degrees off straight down, looking north (-Z): shows walls and cover
				tilt = float(nxt)
	if out == "":
		out = "/tmp/defuse_sites_%s.png" % map
	var sites: Array = Maps.bomb_sites(map)
	if sites_arg != "":
		sites = []
		for part in sites_arg.split(";"):
			var kv := part.split(":")
			var v := kv[1].split(",")
			sites.append({"name": kv[0], "pos": Vector3(float(v[0]), float(v[1]), float(v[2])), "radius": float(v[3]) if v.size() > 3 else 4.5})
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_match_choice(map, Game.MODE_TDM)
	main._on_menu_match_choice(map, Game.MODE_TDM)
	await get_tree().create_timer(3.0).timeout
	for n in get_tree().get_nodes_in_group("player"):
		n.queue_free()
	main.get_node("CanvasLayer").visible = false
	var nav: RID = get_viewport().get_world_3d().navigation_map
	# The menu backdrop has no navmesh (main.gd bakes one for a match).
	await M.bake_nav(get_tree(), main.map_node, map, nav)
	var root := Node3D.new()
	add_child(root)
	_grid(root)
	for side in 2:
		for s in Maps.team_spawns(map, side):
			_disc(root, s, 0.7, ATT_COL if side == 0 else DEF_COL)
	var att_from := _centre(Maps.team_spawns(map, 0))
	var def_from := _centre(Maps.team_spawns(map, 1))
	for s in sites:
		var at: Vector3 = s.pos
		_disc(root, at, float(s.radius), SITE_COL)
		_label(root, at + Vector3(0, 1, 0), str(s.name), 160, Color(1, 0.85, 0.3))
		_path(root, NavigationServer3D.map_get_path(nav, att_from, at, true), ATT_COL)
		_path(root, NavigationServer3D.map_get_path(nav, def_from, at, true), DEF_COL)
	if sites.size() >= 2:
		_path(root, NavigationServer3D.map_get_path(nav, sites[0].pos, sites[1].pos, true), Color(1, 0.85, 0.3))
	if title != "":
		_label(root, Vector3(0, 30, -Maps.team_spawns(map, 1)[0].z * 0.0 - 58.0), title, 220, Color.WHITE)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = view if view > 0.0 else (128.0 if map == &"quay" else 100.0)
	cam.far = 400.0
	add_child(cam)
	var pitch := deg_to_rad(90.0 - tilt)
	cam.rotation = Vector3(-pitch, 0, 0)
	cam.global_position = Vector3(centre.x, 0, centre.y) + Vector3(0, sin(pitch), cos(pitch)) * 120.0
	cam.current = true
	await get_tree().create_timer(0.6).timeout
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()


func _centre(list: Array) -> Vector3:
	var c := Vector3.ZERO
	for p in list:
		c += p
	return c / float(list.size())


func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if col.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.no_depth_test = true
	m.render_priority = 10
	return m


func _disc(root: Node3D, at: Vector3, r: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = 0.05
	mi.mesh = cyl
	mi.material_override = _mat(col)
	root.add_child(mi)
	mi.global_position = at + Vector3(0, 0.08, 0)


func _path(root: Node3D, pts: PackedVector3Array, col: Color) -> void:
	if pts.size() < 2:
		return
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat(col))
	for i in range(1, pts.size()):
		var a := pts[i - 1] + Vector3(0, 0.15, 0)
		var b := pts[i] + Vector3(0, 0.15, 0)
		var side := (b - a).cross(Vector3.UP).normalized() * 0.35
		im.surface_add_vertex(a - side)
		im.surface_add_vertex(b - side)
		im.surface_add_vertex(b + side)
		im.surface_add_vertex(a - side)
		im.surface_add_vertex(b + side)
		im.surface_add_vertex(a + side)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	root.add_child(mi)


func _label(root: Node3D, at: Vector3, text: String, size: int, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.02
	l.outline_size = size / 6
	l.modulate = col
	l.no_depth_test = true
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.rotation = Vector3(-PI / 2, 0, 0)
	root.add_child(l)
	l.global_position = at + Vector3(0, 0.3, 0)


func _grid(root: Node3D) -> void:
	for x in range(-40, 41, 10):
		for z in range(-60, 61, 10):
			_label(root, Vector3(x, 0, z), "%d,%d" % [x, z], 40, Color(1, 1, 1, 0.55))
