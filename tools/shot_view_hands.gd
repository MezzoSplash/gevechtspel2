extends Node
## #526: first-person shots of the crystal hands on every gun, in a real match on Quay (no HUD).
##   SHOT_OUT=<dir>   xvfb-run godot --path . --resolution 1280x800 res://tools/shot_view_hands.tscn
## Writes <dir>/hands_<gun>.png. Only our hands change between runs, never the guns.

func _ready() -> void:
	var out := OS.get_environment("SHOT_OUT") if OS.get_environment("SHOT_OUT") != "" else "/tmp"
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.4).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.bot_count = 0
	menu.set_match_choice(&"quay", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	for _i in 300:
		await get_tree().create_timer(0.05).timeout
		if not Game.round_frozen and not Game.pause_open:
			break
	var pl: Player = null
	for _i in 200:
		await get_tree().create_timer(0.05).timeout
		for n in get_tree().get_nodes_in_group("player"):
			if (n as Player) and n.is_local() and n.weapon != null:
				pl = n
		if pl:
			break
	await get_tree().create_timer(1.0).timeout
	main.get_node("CanvasLayer").visible = false
	if pl == null:
		push_error("SHOT: no local player (frozen=%s)" % Game.round_frozen)
		get_tree().quit(1)
		return
	for d in Weapon.LOADOUT:
		WeaponSlots.equip_def(pl.weapon, d, false)
		await get_tree().create_timer(1.2).timeout # draw animation done
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/hands_%s.png" % [out, d.id])
		print("saved ", d.id)
	get_tree().quit()
