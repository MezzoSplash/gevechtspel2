extends Node
## Renders the muzzle light of four guns side by side in a dark room, for before/after shots of #528
## point 5. Each pawn fires through the real Weapon._fire, then its weapon steps SHOT_AT seconds
## (default 0) through Weapon._process, so the same tool shows whatever the branch does. Needs a display
## (xvfb-run). Writes SHOT_OUT (default /tmp/muzzle_flash.png).
##   xvfb-run -a godot --path . --resolution 1280x800 res://tools/shot_muzzle_flash.tscn

const GUNS := [&"smg", &"rifle", &"revolver", &"sniper"]
const GAP := 4.0


func _box(size: Vector3, pos: Vector3) -> void:
	var b := CSGBox3D.new()
	b.size = size
	b.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.55, 0.58)
	b.material = m
	add_child(b)


func _ready() -> void:
	var out := OS.get_environment("SHOT_OUT")
	if out.is_empty():
		out = "/tmp/muzzle_flash.png"
	var at := float(OS.get_environment("SHOT_AT")) if OS.has_environment("SHOT_AT") else 0.0
	Game.is_offline = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.05, 0.05, 0.06)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_box(Vector3(30, 0.2, 14), Vector3(0, -0.1, -4)) # floor
	_box(Vector3(30, 6, 0.2), Vector3(0, 3, -3.2)) # wall right behind the muzzles
	var weapons: Array[Weapon] = []
	for i in GUNS.size():
		var x := (i - (GUNS.size() - 1) * 0.5) * GAP
		var pawn := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
		pawn.peer_id = -1
		pawn.is_bot = false
		pawn.position = Vector3(x, 0, -1.5)
		add_child(pawn)
		pawn.set_physics_process(false)
		pawn.set_process(false)
		pawn.weapon.set_process(false)
		var def := Game.weapon_def(GUNS[i])
		pawn.weapon.def = def
		pawn.weapon.slots = [def]
		pawn.weapon._active_index = 0
		weapons.append(pawn.weapon)
		var label := Label3D.new()
		label.text = String(GUNS[i])
		label.font_size = 64
		label.pixel_size = 0.006
		label.position = Vector3(x, 0.02, 1.2)
		label.rotation_degrees = Vector3(-90, 0, 0)
		add_child(label)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 60
	cam.look_at_from_position(Vector3(0, 7.5, 7.5), Vector3(0, 0.5, -2.0), Vector3.UP)
	for i in 6:
		await get_tree().physics_frame
	cam.current = true
	for w in weapons:
		w.ammo = w.def.mag_size
		w._cooldown = 0.0
		w._fire()
		if at > 0.0:
			w._process(at)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("SHOT: ", out, " (", at, " s after the shots)")
	get_tree().quit()
