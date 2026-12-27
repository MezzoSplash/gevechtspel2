extends Node
## Headless check: the canal on Townhouses (#633) uses the water shader and is still the same flat box
## to stand on, and a bullet in it does not sound or spark like metal.
## Run: godot --headless --path . res://tools/check_water.tscn

const SHADER := "res://shaders/water.gdshader"

var failures := 0


func _ready() -> void:
	var map := (load(str(Maps.info(&"townhouses").scene)) as PackedScene).instantiate() as Node3D
	add_child(map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var water := map.get_node("Arena/CanalWater") as CSGBox3D
	var mat := water.material as ShaderMaterial
	_ok(mat != null and mat.shader.resource_path == SHADER, "the canal uses water.gdshader")
	_ok(water.size == Vector3(10, 0.1, 76) and water.position.is_equal_approx(Vector3(0, -3.05, 0)), "the water box kept its size and place")
	_ok(SurfaceKind.of_material(mat) != SurfaceKind.METAL, "a bullet in the water is not a hit on metal")
	var code := FileAccess.get_file_as_string(SHADER)
	_ok(not code.contains("VERTEX ="), "the ripples only bend the light, they do not lift the surface off its collision")
	var q := PhysicsRayQueryParameters3D.create(Vector3(0, -1, 28), Vector3(0, -6, 28))
	var hit := map.get_world_3d().direct_space_state.intersect_ray(q)
	_ok(not hit.is_empty() and absf(hit.position.y + 3.0) < 0.01, "the surface is hit at y -3.0 (%s)" % str(hit.get("position")))
	print("WATER CHECK %s (%d failures)" % ["OK" if failures == 0 else "FAILED", failures])
	get_tree().quit(1 if failures else 0)


func _ok(good: bool, what: String) -> void:
	print("%s %s" % ["PASS" if good else "FAIL", what])
	if not good:
		failures += 1
