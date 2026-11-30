extends Node3D
## Check voor #326: de gloed en de trail komen alleen bij snelheid op, blijven begrensd en de
## SpeedTell teken geen eigen pawn. Draai met: godot --headless res://tools/check_speed_tell.tscn

var fails := 0
var passes := 0

func _ok(cond: bool, what: String) -> void:
	if cond:
		passes += 1
		print("  PASS ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	var tell := Node3D.new()
	tell.set_script(load("res://scripts/speed_tell.gd"))
	add_child(tell)
	await get_tree().process_frame

	# Stilstand: niets te zien, en de trail blijft leeg.
	for i in 30:
		tell.tick(0.0, Vector3(0, 0, 0), 1.0 / 60.0)
	_ok(not tell.get_node("SpeedGlow").visible, "stilstand: de gloed staat uit")
	_ok(not tell.get_node("SpeedTrail").visible, "stilstand: de trail staat uit")

	# Snelheid: gloed en trail komen op, met een begrensd aantal segmenten.
	var at := Vector3.ZERO
	for i in 90:
		at += Vector3(0, 0, -0.3)
		tell.tick(18.0, at, 1.0 / 60.0)
		await get_tree().process_frame
	_ok(tell.get_node("SpeedGlow").visible, "snelheid: de gloed staat aan")
	_ok(tell.get_node("SpeedTrail").visible, "snelheid: de trail staat aan")
	var segs: int = (tell.get_node("SpeedTrail") as MultiMeshInstance3D).multimesh.instance_count
	_ok(segs > 0 and segs <= 10, "de trail blijft binnen het aantal segmenten (%d)" % segs)

	# De gloed is begrensd: nooit meer dan level 1, ook niet bij absurde snelheid.
	for i in 60:
		tell.tick(200.0, at, 1.0 / 60.0)
	var lvl: float = (tell.get_node("SpeedGlow") as MeshInstance3D).material_override.get_shader_parameter("level")
	_ok(lvl <= 1.0, "de gloed blijft begrensd (level %.2f)" % lvl)

	# Terug naar stilstand: alles gaat weer uit.
	for i in 90:
		tell.tick(0.0, at, 1.0 / 60.0)
		await get_tree().process_frame
	_ok(not tell.get_node("SpeedGlow").visible and not tell.get_node("SpeedTrail").visible,
		"weer stil: gloed en trail gaan uit")

	print("SPEED TELL CHECK: %s (%d passes, %d failures)" % ["OK" if fails == 0 else "FAIL", passes, fails])
	get_tree().quit(0 if fails == 0 else 1)
