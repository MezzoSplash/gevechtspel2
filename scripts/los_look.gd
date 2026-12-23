class_name LosLook
extends RefCounted
## What LOS looks like: the pair of loose hands and the crystal coconut around the body they left. The
## match (LosHands) and the killcam (KillcamStreaks, #624) build the same ones.


static func add_hands(to: Node3D) -> void:
	var shell := CrystalMesh.shell_material()
	for side in [-1.0, 1.0]:
		var hand := Node3D.new()
		to.add_child(hand)
		hand.position = Vector3(side * 0.16, -0.05, -0.12)
		CrystalBody.mesh_part(hand, &"hand", shell)


static func coconut() -> MeshInstance3D:
	var shell := MeshInstance3D.new()
	shell.name = "LosCoconut"
	var sphere := SphereMesh.new()
	sphere.radius = 0.62
	sphere.height = 2.0
	# Few segments on purpose: a faceted crystal shell, not a smooth balloon.
	sphere.radial_segments = 8
	sphere.rings = 4
	shell.mesh = sphere
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.94, 1.0, 0.1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.roughness = 0.05
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_BACK
	m.rim_enabled = true
	m.rim = 1.0
	m.rim_tint = 0.7
	m.emission_enabled = true
	m.emission = Color(0.3, 0.6, 0.8)
	m.emission_energy_multiplier = 0.18
	shell.material_override = m
	shell.position = Vector3(0.0, 1.0, 0.0)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shell
