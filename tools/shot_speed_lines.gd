extends Node3D
## Rendert de speedlines op een vaste kaartweergave bij een paar intensiteiten, zodat de look te
## beoordelen is zonder een potje te spelen. Draai met xvfb-run en een --resolution naar keuze.

const INTENSITIES := [0.0, 0.3, 0.7, 1.0]
const CAM_AT := Vector3(9.0, 2.0, 30.0)
const CAM_LOOK := Vector3(6.0, 1.5, -10.0)

func _ready() -> void:
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	await get_tree().process_frame

	var cam := Camera3D.new()
	cam.fov = 75.0
	add_child(cam)
	cam.global_position = CAM_AT
	cam.look_at(CAM_LOOK)
	cam.current = true

	var layer := CanvasLayer.new()
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/speed_lines.gdshader")
	rect.material = mat
	layer.add_child(rect)

	await get_tree().process_frame
	var size := get_viewport().get_texture().get_image().get_size()
	var tag := "%dx%d" % [size.x, size.y]
	for v in INTENSITIES:
		mat.set_shader_parameter("intensity", float(v))
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "/tmp/speed_%s_%.1f.png" % [tag, float(v)]
		get_viewport().get_texture().get_image().save_png(path)
		print("saved ", path)
	get_tree().quit()
