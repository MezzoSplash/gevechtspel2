extends Node3D
## Check voor #326: de naden van het kristallen lichaam lichten op met de snelheid, de trail blijft
## begrensd, de eigen speler tekent niets en er komt geen extra mesh bij.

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
	var body := Node3D.new()
	add_child(body)
	var crystal := CrystalBody.ensure(body)
	_ok(crystal != null, "kristallen lichaam gebouwd voor de test")
	_ok(crystal.get_child_count() > 0, "het lichaam heeft meshes")

	# Stilstand: de naden staan op de teamkleur met de gewone energie.
	var base_energy: float = crystal.glow.emission_energy_multiplier
	var base_col: Color = crystal.glow.emission
	crystal.set_speed_glow(0.0)
	_ok(is_equal_approx(crystal.glow.emission_energy_multiplier, base_energy), "stilstand: energie ongewijzigd")

	# Snelheid: de naden branden feller en schuiven naar ijs.
	crystal.set_speed_glow(1.0)
	_ok(crystal.glow.emission_energy_multiplier > base_energy + 1.0,
		"snelheid: de naden branden feller (%.1f -> %.1f)" % [base_energy, crystal.glow.emission_energy_multiplier])
	_ok(crystal.glow.emission.b > base_col.b or crystal.glow.emission.g > base_col.g,
		"de gloed schuift naar ijs (%s -> %s)" % [base_col, crystal.glow.emission])

	# Begrensd: nooit boven level 1, ook niet bij absurde snelheid.
	crystal.set_speed_glow(50.0)
	var capped: float = crystal.glow.emission_energy_multiplier
	_ok(capped <= 10.01, "de gloed blijft begrensd (energie %.2f)" % capped)

	# Trail: komt op bij snelheid, blijft binnen het aantal segmenten.
	var tell := Node3D.new()
	tell.set_script(load("res://scripts/speed_tell.gd"))
	add_child(tell)
	await get_tree().process_frame
	var at := Vector3.ZERO
	for i in 90:
		at += Vector3(0, 0, -0.3)
		tell.tick(18.0, at, 1.0 / 60.0, crystal)
		await get_tree().process_frame
	_ok(tell.get_node("SpeedTrail").visible, "de trail staat aan bij snelheid")
	var segs: int = (tell.get_node("SpeedTrail") as MultiMeshInstance3D).multimesh.instance_count
	_ok(segs > 0 and segs <= 10, "de trail blijft binnen het aantal segmenten (%d)" % segs)
	# Playtest: as a child of the pawn the trail took the pawn's transform twice and drew outside the
	# map. Hang it under a pawn far from the origin and the newest segment must sit at the pawn.
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.global_position = Vector3(40.0, 2.0, -30.0)
	var tell2 := Node3D.new()
	tell2.set_script(load("res://scripts/speed_tell.gd"))
	pawn.add_child(tell2)
	await get_tree().process_frame
	for i in 30:
		pawn.global_position += Vector3(0.3, 0, 0)
		tell2.tick(18.0, pawn.global_position, 1.0 / 60.0, null)
		await get_tree().process_frame
	# The segments are world positions (the headless renderer keeps no MultiMesh data, so read the
	# list), and the trail node must sit at the world origin whatever the pawn does.
	var tr2 := tell2.get_node("SpeedTrail") as MultiMeshInstance3D
	var segs2: Array = tell2.get("_segs")
	var last_seg: Vector3 = segs2[-1]["pos"] if not segs2.is_empty() else Vector3.INF
	var off := last_seg.distance_to(pawn.global_position + Vector3(0, 1.0, 0))
	_ok(tr2.top_level and tr2.global_transform.is_equal_approx(Transform3D.IDENTITY) and off < 1.0,
		"de trail ligt bij de pop, niet ernaast (%.1f m, trail-node op de oorsprong)" % off)
	pawn.queue_free()
	for i in 90:
		tell.tick(0.0, at, 1.0 / 60.0, crystal)
		await get_tree().process_frame
	_ok(not tell.get_node("SpeedTrail").visible, "weer stil: de trail gaat uit")
	_ok(crystal.glow.emission_energy_multiplier <= base_energy + 0.01, "weer stil: de naden doven")
	# Playtest: a plain sprint is not "fast". At SPRINT_SPEED nothing may show.
	for i in 90:
		at += Vector3(0, 0, -0.19)
		tell.tick(Player.SPRINT_SPEED, at, 1.0 / 60.0, crystal)
		await get_tree().process_frame
	_ok(not tell.get_node("SpeedTrail").visible and crystal.glow.emission_energy_multiplier <= base_energy + 0.01,
		"sprinten (%.1f m/s) geeft geen trail en geen gloed" % Player.SPRINT_SPEED)

	# Geen extra mesh: het aantal meshes in het lichaam verandert niet door de gloed.
	var meshes := 0
	for c in crystal.get_children():
		if c is MeshInstance3D:
			meshes += 1
	crystal.set_speed_glow(1.0)
	var after := 0
	for c in crystal.get_children():
		if c is MeshInstance3D:
			after += 1
	_ok(meshes == after, "geen extra mesh voor de gloed (%d)" % after)

	print("SPEED TELL CHECK: %s (%d passes, %d failures)" % ["OK" if fails == 0 else "FAIL", passes, fails])
	get_tree().quit(0 if fails == 0 else 1)
