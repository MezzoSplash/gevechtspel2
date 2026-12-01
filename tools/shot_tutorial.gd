extends Node3D
## Beelden voor #429: de tutorial-baan met de HUD-kaart. Vijf opnames: de slide-poort, de
## wallrun-muur, de linker en de rechter surframp, en de finish.
## Rendert naar de gedeelde map gevechtspel2-tutorial/tut_*.png.

const BASIS := 60.0
const SHOTS := [
	{"name": "slide", "eye": Vector3(4.5, 2.2, 40.0), "look": Vector3(0.0, 0.9, 28.0), "step": 2},
	{"name": "wallrun", "eye": Vector3(-3.0, 0.2, 44.0), "look": Vector3(3.0, -0.5, 60.0), "step": 4},
	{"name": "surf_left", "eye": Vector3(-1.5, 5.0, 85.0), "look": Vector3(2.5, -1.0, 100.0), "step": 6},
	{"name": "surf_right", "eye": Vector3(1.5, -4.5, 110.0), "look": Vector3(-2.5, -12.0, 125.0), "step": 7},
	{"name": "plant", "eye": Vector3(3.5, -15.3, 157.0), "look": Vector3(0.0, -17.5, 166.0), "step": 10},
	{"name": "finish", "eye": Vector3(4.0, -14.5, 136.0), "look": Vector3(0.0, -16.0, 175.0), "step": 12},
]


func _ready() -> void:
	var course := Node3D.new()
	course.set_script(load("res://scripts/tutorial_course.gd"))
	add_child(course)

	# Een paar kristallen poppen als maat: één bij de poort, één in de corridor, één op de plaat.
	for at in [Vector3(0, 0, 33.0), Vector3(2.0, -2.6, 55.0), Vector3(0, -7.0, 110.0)]:
		var holder := Node3D.new()
		holder.position = at + Vector3(0, BASIS, 0)
		add_child(holder)
		var body := Node3D.new()
		body.name = "BodyMesh"
		holder.add_child(body)
		var torso := MeshInstance3D.new()
		torso.name = "Torso"
		body.add_child(torso)
		var head := MeshInstance3D.new()
		head.name = "HeadMesh"
		body.add_child(head)
		var crystal := CrystalBody.ensure(body)
		if crystal != null:
			crystal.repaint(Color(0.27, 0.46, 0.62))

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = ProceduralSkyMaterial.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, -0.7, 0.0)
	sun.light_energy = 1.2
	add_child(sun)

	var cam := Camera3D.new()
	cam.fov = 68.0
	add_child(cam)
	cam.current = true

	var hud := CanvasLayer.new()
	hud.set_script(load("res://scripts/hud/tutorial_hud.gd"))
	add_child(hud)
	await get_tree().process_frame

	var steps: Array = Trials.load_lines(Tutorial.MAP_ID)[0]["steps"]
	for shot in SHOTS:
		cam.global_position = (shot["eye"] as Vector3) + Vector3(0, BASIS, 0)
		cam.look_at((shot["look"] as Vector3) + Vector3(0, BASIS, 0))
		var i: int = shot["step"]
		hud.call("_on_step", i, Tutorial.prompt(Game, steps[mini(i, steps.size() - 1)]))
		for f in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "/home/gianni/OpenBot/Shared/gevechtspel2-tutorial/tut_%s.png" % shot["name"]
		get_viewport().get_texture().get_image().save_png(path)
		print("saved ", path)
	get_tree().quit()
