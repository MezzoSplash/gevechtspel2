extends Node
## Renders map views to /tmp/<map>_<view>.png (needs a display, e.g. xvfb-run).
## Map id comes from the user args: `-- --map rooftops`. Default: rooftops.
## `--views a,b` renders only those views, `--out <dir>` writes there instead of /tmp (#525).

const VIEWS := {
	"rooftops": {
		"skylights": [Vector3(3.0, 11.5, 29.0), Vector3(9.0, 6.0, 18.0)],
		"tank": [Vector3(-8.0, 8.5, 18.0), Vector3(-19.0, 8.0, 24.0)],
		"overview": [Vector3(34, 36, 48), Vector3(0, 3, 0)],
		"top": [Vector3(0.1, 95, 0.1), Vector3(0, 0, 0)],
		"court_wide": [Vector3(22, 13, 22), Vector3(-2, 2, -2)],
		"alley": [Vector3(0, 2.4, 11.5), Vector3(0, 2.2, -11)],
		"bridge_w": [Vector3(-13, 8.2, 10), Vector3(-13, 6, -11)],
		"bridge_side": [Vector3(2, 9, 16), Vector3(-13, 6, 0)],
		"spawn_blue": [Vector3(0, 3.6, 39), Vector3(0, 3, 14)],
	},
	"foundry": {
		"overview": [Vector3(44, 40, 60), Vector3(0, 3, 0)],
		"overview_o": [Vector3(-44, 40, -60), Vector3(0, 3, 0)],
		"bunker": [Vector3(-26, 12.0, 38), Vector3(-29, 5, 0)],
		"flank": [Vector3(-20, 2.0, 30), Vector3(-22, 1.5, -20)],
		"hall": [Vector3(0, 2.0, 12.5), Vector3(0, 1.8, -10)],
		"hall_mezz": [Vector3(-9.6, 4.6, 12.5), Vector3(4, 1.0, -4)],
		"furnace_yard": [Vector3(26, 3.0, 34), Vector3(0, 8, 0)],
		"sand_ladle": [Vector3(28, 2.4, -6), Vector3(10, 5, 18)],
		"roof": [Vector3(14, 9.5, 18), Vector3(-4, 6, -6)],
		"yard": [Vector3(20, 3, 28), Vector3(-10, 2, 0)],
		"spawn": [Vector3(0, 2.0, 42), Vector3(0, 2, 10)],
		# #568: pipes with their valves and riser, the supports, the hall floor and rails.
		"pipes": [Vector3(-22, 2.2, -36), Vector3(-32, 4.6, -27)],
		"pipes_corner": [Vector3(-20, 2.6, 41), Vector3(-32, 4.6, 45)],
		"support_bunker": [Vector3(-12, 1.8, 36), Vector3(-20.5, 6.5, 26)],
		"support_roof": [Vector3(18, 1.8, 19), Vector3(12.6, 5.6, 12)],
		"ramp_under": [Vector3(19, 1.7, 24), Vector3(13, 3.0, 19)],
		"surf_mark": [Vector3(-20, 3.0, 7), Vector3(-30, 6.5, 0)],
		"pour_line": [Vector3(3.5, 3.4, 5.6), Vector3(7, 0.4, 1.4)],
	},
	"skyline": {
		"overview": [Vector3(60, 46, 70), Vector3(0, 6, 0)],
		"overview_n": [Vector3(-60, 46, -70), Vector3(0, 6, 0)],
		"roof_mid": [Vector3(0, 17.0, 40), Vector3(0, 6.0, -20)],
		"tower": [Vector3(18, 16, 22), Vector3(0, 10, 0)],
		"street": [Vector3(0, 18.0, 42), Vector3(0, 8.0, -10)],
		"west": [Vector3(-34, 12, 30), Vector3(-20, 6, -10)],
		"east": [Vector3(34, 12, -30), Vector3(20, 6, 10)],
		"spawn_b": [Vector3(0, 14.0, 46), Vector3(0, 11, 20)],
	},
	"quay": {
		"overview": [Vector3(56, 34, 70), Vector3(0, 3, 0)],
		"overview_n": [Vector3(-56, 34, -70), Vector3(0, 3, 0)],
		"quay_e": [Vector3(25, 3.2, 40), Vector3(25, 2, -20)],
		"quay_w": [Vector3(-25, 3.2, -40), Vector3(-25, 2, 20)],
		"water": [Vector3(44, 14.0, 56), Vector3(0, 2.0, -6)],
		"crane": [Vector3(34, 10.0, 40), Vector3(0, 3, -10)],
		"spawn_s": [Vector3(0, 3.4, 30), Vector3(0, 3.0, 52)],
		"spawn_n": [Vector3(0, 3.4, -30), Vector3(0, 3.0, -52)],
	},
	"townhouses": {
		"overview": [Vector3(42, 40, 62), Vector3(0, 2, 0)],
		"overview_o": [Vector3(-42, 40, -62), Vector3(0, 2, 0)],
		"canal": [Vector3(0, 2.0, 34), Vector3(0, -1.0, 0)],
		"roof": [Vector3(-17, 11.5, 39), Vector3(-12, 5, 0)],
		"quay": [Vector3(9, 2.0, 30), Vector3(6, 1.5, -10)],
		"drawbridge": [Vector3(14, 6, 10), Vector3(0, 6, 0)],
		"alley": [Vector3(-28, 2.0, 30), Vector3(-28, 1.5, -10)],
		"alley_w": [Vector3(-27, 2.0, -28), Vector3(-33, 13, 4)],
		"alley_e": [Vector3(27, 2.0, 28), Vector3(33, 13, -4)],
		"yard_b": [Vector3(0, 2.0, 8), Vector3(0, 11, 48)],
		"yard_o": [Vector3(0, 2.0, -8), Vector3(0, 11, -48)],
		"row_n": [Vector3(0.0, 5.0, 9.0), Vector3(13.5, 6.5, 2.0)],
		"row_s": [Vector3(0.0, 5.0, -9.0), Vector3(13.5, 6.5, -6.0)],
		"row_wide": [Vector3(-6.0, 7.0, 0.0), Vector3(13.5, 6.0, 0.0)],
		"row_water": [Vector3(3.0, 1.7, 4.0), Vector3(13.5, 5.0, -2.0)],
		"row_close": [Vector3(7.5, 1.7, 0.0), Vector3(12.9, 5.0, 0.0)],
		"kade_n": [Vector3(1.5, 1.8, 24.0), Vector3(11.0, 3.2, 24.0)],
		"kade_s": [Vector3(-1.5, 1.8, -24.0), Vector3(-11.0, 3.2, -24.0)],
		"kade_close": [Vector3(5.4, 1.7, 20.0), Vector3(11.0, 3.2, 21.5)],
		"bike": [Vector3(8.0, 1.5, -9.8), Vector3(10.6, 0.7, -12.0)],
		"boat": [Vector3(4.2, 1.2, 26.5), Vector3(0.0, -2.6, 33.0)],
		"spawn": [Vector3(0, 2.0, 46), Vector3(0, 2, 20)],
	},
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var map := &"rooftops"
	var only: PackedStringArray = []
	var out := "/tmp"
	for i in args.size():
		if i + 1 >= args.size():
			break
		match args[i]:
			"--map": map = StringName(args[i + 1])
			"--views": only = args[i + 1].split(",", false)
			"--out": out = args[i + 1]
	var views: Dictionary = VIEWS.get(String(map), {}).duplicate()
	if not only.is_empty():
		for k in views.keys():
			if not only.has(k):
				views.erase(k)
	if views.is_empty():
		print("SHOT: no views for map ", map)
		get_tree().quit(1)
		return
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_match_choice(map, Game.MODE_TDM)
	main._on_menu_match_choice(map, Game.MODE_TDM)
	await get_tree().create_timer(2.0).timeout
	main.get_node("CanvasLayer").visible = false
	var cam := Camera3D.new()
	cam.fov = 80
	cam.far = 700
	add_child(cam)
	cam.current = true
	for k in views:
		var v: Array = views[k]
		cam.global_position = v[0]
		cam.look_at(v[1])
		await get_tree().create_timer(0.4).timeout
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, map, k])
		print("saved ", k)
	get_tree().quit()
