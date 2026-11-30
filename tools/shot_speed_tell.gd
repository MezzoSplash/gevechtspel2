extends Node3D
## Beelden voor #326: echte kristallen poppen op 9, 14 en 18 m/s, van voren en schuin, plus een pop
## achter de kademuur om te laten zien dat de gloed niet door muren heen komt.
## `-- --on` toont de gloed; zonder argument is het de nulmeting. Beide printen de draw calls.

const CAM_AT := Vector3(0.0, 1.75, 0.5)
const CAM_LOOK := Vector3(0.0, 1.15, -4.5)
const SPEEDS := [9.0, 14.0, 18.0]
const TEAM := [Color(0.27, 0.46, 0.62), Color(0.7, 0.44, 0.18)]

## Een kristallen lichaam zoals op een pawn: dezelfde node-namen die CrystalBody verwacht.
func _pawn_body(parent: Node3D) -> CrystalBody:
	var body_mesh := Node3D.new()
	body_mesh.name = "BodyMesh"
	parent.add_child(body_mesh)
	var torso := MeshInstance3D.new()
	torso.name = "Torso"
	body_mesh.add_child(torso)
	var head := MeshInstance3D.new()
	head.name = "HeadMesh"
	body_mesh.add_child(head)
	return CrystalBody.ensure(body_mesh)


func _ready() -> void:
	var with_fx := OS.get_cmdline_user_args().has("--on")
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	await get_tree().process_frame

	var cam := Camera3D.new()
	cam.fov = 62.0
	add_child(cam)
	cam.global_position = CAM_AT
	cam.look_at(CAM_LOOK)
	cam.current = true

	var pawns: Array = []
	for i in SPEEDS.size():
		var holder := Node3D.new()
		holder.position = Vector3(-3.0 + float(i) * 3.0, 0.0, -4.5)
		add_child(holder)
		# Zelfde opbouw als de BodyMesh van een pawn: Torso + HeadMesh, daar bouwt CrystalBody op.
		var crystal := _pawn_body(holder)
		if crystal == null:
			continue
		# Eén blauw en één oranje pand, om te zien dat de gloed niet met de teamkleur botst.
		crystal.repaint(TEAM[i % TEAM.size()])
		var tell := Node3D.new()
		tell.set_script(load("res://scripts/speed_tell.gd"))
		holder.add_child(tell)
		pawns.append({"crystal": crystal, "tell": tell, "speed": SPEEDS[i], "at": holder.position})

	# Achter de kademuur (x = 11): hier mag van de gloed niets te zien zijn.
	var hidden := Node3D.new()
	hidden.position = Vector3(14.0, 0.0, 20.0)
	add_child(hidden)
	var hc := _pawn_body(hidden)
	if hc != null:
		hc.repaint(TEAM[1])
		var ht := Node3D.new()
		ht.set_script(load("res://scripts/speed_tell.gd"))
		hidden.add_child(ht)
		pawns.append({"crystal": hc, "tell": ht, "speed": 18.0, "at": hidden.position})

	for f in 40:
		if with_fx:
			for p in pawns:
				# De trail wordt gevuld met een pad dat op de pop eindigt, zodat de streep erachter hangt.
				var back := (p["at"] as Vector3) + Vector3(0.16 * float(40 - f), 0, 0)
				p["tell"].tick(p["speed"], back, 1.0 / 60.0, p["crystal"])
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var tag := "on" if with_fx else "off"
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	get_viewport().get_texture().get_image().save_png("/tmp/speed_tell_%s.png" % tag)
	print("SPEED TELL %s: draw_calls=%d primitives=%d saved=/tmp/speed_tell_%s.png" % [tag, draws, prims, tag])

	# Schuin van opzij.
	cam.global_position = Vector3(6.0, 2.6, 3.5)
	cam.look_at(Vector3(0.0, 1.0, -3.0))
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/speed_tell_%s_oblique.png" % tag)
	print("saved /tmp/speed_tell_%s_oblique.png" % tag)

	# Door-de-muur: de pop achter de kademuur mag niet oplichten door de muur heen.
	cam.global_position = Vector3(8.0, 1.6, 20.0)
	cam.look_at(Vector3(14.0, 1.2, 20.0))
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/speed_tell_%s_wall.png" % tag)
	print("saved /tmp/speed_tell_%s_wall.png" % tag)
	get_tree().quit()
