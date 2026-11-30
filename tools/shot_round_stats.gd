extends Node3D
## Rendert de eigen style-kaart (#324) over een kaartbeeld, zoals hij op het eindscherm staat.

func _ready() -> void:
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	await get_tree().process_frame
	var cam := Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	cam.global_position = Vector3(0, 2.2, 14)
	cam.look_at(Vector3(0, 1.4, -4))
	cam.current = true

	var layer := CanvasLayer.new()
	add_child(layer)
	var card := PanelContainer.new()
	card.set_script(load("res://scripts/hud/round_stats.gd"))
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 1.0
	card.anchor_bottom = 1.0
	card.offset_left = -260
	card.offset_right = 260
	card.offset_top = -210
	card.offset_bottom = -24
	layer.add_child(card)
	await get_tree().process_frame
	card.set_rows(23.8, 640, ["GRAPPLE KILL", "LONG SHOT", "AIRSHOT"], "LOS LONG", 320, {
		"wallrun": 11, "surf": 4, "dive": 6, "roll": 9, "grapple": 2})
	card.visible = true
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/round_stats.png")
	print("saved /tmp/round_stats.png")
	get_tree().quit()
