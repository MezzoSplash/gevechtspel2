extends Node3D
## Dump van de aankleding-instances met echte transforms (headless geeft identiteit).

func _ready() -> void:
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	await get_tree().process_frame
	var fac := map.get_node_or_null("Arena/KadeblokFacades")
	if fac == null:
		print("GEEN FACADES"); get_tree().quit(); return
	for c in fac.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			var s := t.basis.get_scale()
			var col := mm.get_instance_color(i).to_html(false) if mm.use_colors else "-"
			print("%s|%s|y=%.2f|z=%.2f|sx=%.2f|sy=%.2f|sz=%.2f" % [c.name, col, t.origin.y, t.origin.z, s.x, s.y, s.z])
	get_tree().quit()
