extends Node
## Check voor #429: de movement-tutorial. Geen netwerk, geen bots.
##
## Wat het bewijst:
## 1. de data klopt: één lijn, negen stappen, de technieken in de afgesproken orde;
## 2. de baan past bij de data: onder elk checkpoint zit echt een vloer op de opgegeven hoogte;
## 3. de prompt toont de echte bindingen en verandert mee als de speler herbindt;
## 4. een checkpoint telt pas als de techniek gedaan is - per techniek bewezen;
## 5. na de laatste stap is de run klaar en staat de les op "gezien".
const FAIL_LIMIT := 40

var failures := 0
var checks := 0
var failures_shown := 0


const COURSE := preload("res://scripts/tutorial_course.gd")


func _ready() -> void:
	await get_tree().physics_frame
	Tutorial.reset_seen()
	_test_data()
	await _test_course()
	await _test_gate()
	await _test_hint()
	_test_prompt()
	print("TUTORIAL CHECK: %s (%d failures, %d checks)" % ["OK" if failures == 0 else "FAIL", failures, checks])
	get_tree().quit(0 if failures == 0 else 1)


func _ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  PASS ", what)
		return
	failures += 1
	if failures_shown < FAIL_LIMIT:
		failures_shown += 1
		print("  FAIL ", what)


func _test_data() -> void:
	var lines := Trials.load_lines(Tutorial.MAP_ID)
	_ok(lines.size() == 1, "de tutorial heeft één lijn (kreeg %d)" % lines.size())
	if lines.is_empty():
		return
	var line: Dictionary = lines[0]
	_ok((line["checkpoints"] as Array).size() == 13, "dertien checkpoints (%d)" % (line["checkpoints"] as Array).size())
	var steps: Array = line.get("steps", [])
	_ok(steps.size() == 13, "dertien stappen (%d)" % steps.size())
	var techs: Array = []
	for s in steps:
		techs.append(Tutorial.tech_of(s))
	var want := ["start", "sprint", "slide", "dive+roll", "wallrun", "walljump", "surf_left", "surf_right", "grapple", "bomb", "plant", "defuse", "sprint"]
	_ok(techs == want, "de technieken staan in de afgesproken orde (%s)" % str(techs))
	for s in steps:
		_ok(String(s.get("title", "")) != "", "stap %s heeft een titel" % Tutorial.tech_of(s))
		_ok((s.get("actions", []) as Array).size() >= 1, "stap %s noemt een actie" % Tutorial.tech_of(s))


## De baan bouwen en meten: onder elk checkpoint moet de vloer op de opgegeven hoogte liggen.
func _test_course() -> void:
	var course := Node3D.new()
	course.set_script(load("res://scripts/tutorial_course.gd"))
	add_child(course)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var lines := Trials.load_lines(Tutorial.MAP_ID)
	var cps: Array = lines[0]["checkpoints"]
	var space := get_viewport().world_3d.direct_space_state
	var bad := 0
	for i in cps.size():
		var p: Vector3 = cps[i]
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 0.6, p.z), Vector3(p.x, p.y - 0.8, p.z))
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			bad += 1
			print("         geen vloer onder checkpoint %d op %s" % [i, p])
			continue
		var dy: float = absf(float((hit["position"] as Vector3).y) - p.y)
		if dy > 0.4:
			bad += 1
			print("         checkpoint %d ligt %.2f m naast de vloer" % [i, dy])
	_ok(bad == 0, "onder elk checkpoint zit een vloer op de opgegeven hoogte")

	# De slide-balk moet ruimte laten: minstens 1,0 m tussen vloer en balk, anders kun je er niet onder.
	var gate_from := Vector3(0.0, 60.5, 30.0)
	var gate_to := Vector3(0.0, 63.5, 30.0)
	var gate_q := PhysicsRayQueryParameters3D.create(gate_from, gate_to)
	var gate_hit := space.intersect_ray(gate_q)
	var gap := 0.0
	if not gate_hit.is_empty():
		gap = float((gate_hit["position"] as Vector3).y) - 60.0
	_ok(not gate_hit.is_empty(), "boven de slide-poort hangt een balk")
	_ok(gap >= 1.0, "de slide-poort laat genoeg ruimte om eronder te slidén (%.2f m)" % gap)

	# Playtest: the surf went up, and then the two ramps sat side by side (you cannot jump off a surf).
	# Now one ramp after the other: left (+x) first, a platform, then right (-x). Each is a surf slope
	# (normal.y between SURF_MIN and SURF_MAX) facing the open side, running downhill, with open air
	# next to it (no floor to walk).
	var ramps := [[1.0, [91.0, 98.0, 105.0]], [-1.0, [116.0, 123.0, 130.0]]]
	for rr in ramps:
		var side: float = rr[0]
		var hits: Array = []
		for z in rr[1]:
			var from := Vector3(2.5 * side, 75.0, z)
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -45, 0)))
			if not h.is_empty():
				hits.append(h)
		var ok := hits.size() == 3
		for h in hits:
			var n: Vector3 = h["normal"]
			ok = ok and n.y > Player.SURF_MIN_NORMAL_Y and n.y < Player.SURF_MAX_NORMAL_Y and n.x * side < -0.3
		var nm := "left (+x)" if side > 0.0 else "right (-x)"
		_ok(ok, "%s ramp: a surf slope facing the open side" % nm)
		if hits.size() == 3:
			_ok(float((hits[0]["position"] as Vector3).y) > float((hits[2]["position"] as Vector3).y) + 4.0, "%s ramp runs downhill" % nm)
		var mid_z: float = rr[1][1]
		var open := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-2.5 * side, 75.0, mid_z), Vector3(-2.5 * side, 20.0, mid_z)))
		_ok(open.is_empty(), "%s ramp: open air beside it, no floor to walk" % nm)
	_ok(COURSE.RAMP_L[1] <= COURSE.RAMP_R[0], "the ramps come one after the other, not side by side")
	# Room (playtest "veel te krap"): the lane is at least 10 m wide everywhere.
	_ok(COURSE.HALF * 2.0 >= 10.0 and COURSE.WALLJUMP_X * 2.0 >= 7.0, "the lane is 10 m wide, the walljump walls 7 m apart")
	var sl: Dictionary = lines[0]["steps"][6]
	var sr: Dictionary = lines[0]["steps"][7]
	_ok(Tutorial.prompt(Game, sl).contains(Game.binding_text("move_left")) and Tutorial.prompt(Game, sl).contains("left"),
		"SURF LEFT names the move-left key (%s)" % Tutorial.prompt(Game, sl))
	_ok(Tutorial.prompt(Game, sr).contains(Game.binding_text("move_right")) and Tutorial.prompt(Game, sr).contains("right"),
		"SURF RIGHT names the move-right key (%s)" % Tutorial.prompt(Game, sr))


func _test_gate() -> void:
	var holder := Node3D.new()
	holder.name = "RunHolder"
	add_child(holder)
	var pawn := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	pawn.peer_id = 1
	pawn.set_physics_process(false)
	holder.add_child(pawn)
	var run := Node3D.new()
	run.set_script(load("res://scripts/tutorial_run.gd"))
	holder.add_child(run)
	_ok(run.setup(holder, pawn, &"townhouses", 0), "de run zet op")
	if run.checkpoints.is_empty():
		_ok(false, "de run heeft checkpoints")
		return
	_ok(run.next_cp == 1, "na de start is stap 1 aan de beurt (next_cp %d)" % run.next_cp)

	# 1. sprint: staan op het checkpoint zonder snelheid telt niet.
	await _stand(run, pawn, 1)
	_ok(run.next_cp == 1, "zonder sprint telt checkpoint 1 niet")
	pawn.velocity = Vector3(0, 0, Player.SPRINT_SPEED)
	await _stand(run, pawn, 1)
	_ok(run.next_cp == 2, "met sprint telt checkpoint 1")

	# 2. slide
	await _stand(run, pawn, 2)
	_ok(run.next_cp == 2, "zonder slide telt checkpoint 2 niet")
	pawn.set("_sliding", true)
	await _stand(run, pawn, 2)
	_ok(run.next_cp == 3, "met slide telt checkpoint 2")
	pawn.set("_sliding", false)

	# 3. dive + rol: twee eisen in één stap
	await _stand(run, pawn, 3)
	_ok(run.next_cp == 3, "zonder dive telt checkpoint 3 niet")
	pawn.move_fx = Player.MOVE_DIVE
	await _stand(run, pawn, 3)
	_ok(run.next_cp == 3, "met alleen een dive telt checkpoint 3 nog niet (de rol mist)")
	pawn.move_fx = Player.MOVE_ROLL
	await _stand(run, pawn, 3)
	_ok(run.next_cp == 4, "met dive en rol telt checkpoint 3")
	pawn.move_fx = Player.MOVE_NONE

	# 4. wallrun
	await _stand(run, pawn, 4)
	_ok(run.next_cp == 4, "zonder wallrun telt checkpoint 4 niet")
	pawn.set("_wallrunning", true)
	await _stand(run, pawn, 4)
	_ok(run.next_cp == 5, "met wallrun telt checkpoint 4")
	pawn.set("_wallrunning", false)

	# 5. walljump: een teller, geen toestand
	await _stand(run, pawn, 5)
	_ok(run.next_cp == 5, "zonder walljump telt checkpoint 5 niet")
	pawn.walljumps += 1
	await _stand(run, pawn, 5)
	_ok(run.next_cp == 6, "met een walljump telt checkpoint 5")

	# 6-7. surf (playtest): links en rechts zijn twee stappen. Een surf op de verkeerde ramp telt niet.
	await _stand(run, pawn, 6, 2.0)
	_ok(run.next_cp == 6, "zonder surf telt checkpoint 6 niet")
	pawn.set("_surf_t", 0.2)
	pawn.set("_surf_normal", Vector3(0.8, 0.55, 0.0)) # de rechter ramp
	await _stand(run, pawn, 6, 2.0)
	_ok(run.next_cp == 6, "een surf op de rechter ramp telt niet voor SURF LEFT")
	pawn.set("_surf_normal", Vector3(-0.8, 0.55, 0.0)) # de linker ramp
	await _stand(run, pawn, 6, 2.0)
	_ok(run.next_cp == 7, "met een surf op de linker ramp telt checkpoint 6")
	await _stand(run, pawn, 7, 2.0)
	_ok(run.next_cp == 7, "nog op de linker ramp telt SURF RIGHT niet")
	pawn.set("_surf_normal", Vector3(0.8, 0.55, 0.0))
	await _stand(run, pawn, 7, 2.0)
	_ok(run.next_cp == 8, "met een surf op de rechter ramp telt checkpoint 7")
	pawn.set("_surf_t", 0.0)
	pawn.set("_surf_normal", Vector3.ZERO)

	# 8. grapple
	await _stand(run, pawn, 8, 2.0)
	_ok(run.next_cp == 8, "zonder grapple telt checkpoint 8 niet")
	pawn.set("_grapple", Grapple.new())
	(pawn.get("_grapple") as Grapple).active = true
	await _stand(run, pawn, 8, 2.0)
	_ok(run.next_cp == 9, "met een grapple telt checkpoint 8")

	# 9-11. Defuse (the HUD no longer explains it, so the lesson does): pick up, plant in the ring with
	# Interact held, defuse at the bomb with Interact held. Same times as a real round.
	await _stand(run, pawn, 9, 0.0)
	_ok(run.next_cp == 9 or run.bomb_state == run.Bomb.CARRIED, "standing on the bomb picks it up")
	await _stand(run, pawn, 9, 0.0)
	_ok(run.next_cp == 10 and run.bomb_state == run.Bomb.CARRIED, "with the bomb picked up checkpoint 9 counts")
	pawn.global_position = run.site_center() + Vector3(0, 1.1, 0)
	pawn.velocity = Vector3.ZERO
	run._tick_bomb(Defuse.PLANT_TIME + 0.2)
	_ok(run.bomb_state == run.Bomb.CARRIED, "standing in the ring without Interact plants nothing")
	run.test_hold = true
	run._tick_bomb(Defuse.PLANT_TIME * 0.5)
	_ok(run.act_progress() > 0.4 and run.act_progress() < 0.6, "holding Interact fills the plant bar (%.2f)" % run.act_progress())
	pawn.velocity = Vector3(0, 0, 6.0)
	run._tick_bomb(0.1)
	_ok(run.act_progress() == 0.0, "moving starts the plant over")
	pawn.velocity = Vector3.ZERO
	run._tick_bomb(Defuse.PLANT_TIME + 0.1)
	_ok(run.bomb_state == run.Bomb.PLANTED, "%.0f s of Interact in the ring plants the bomb" % Defuse.PLANT_TIME)
	run._tick_bomb(Defuse.DEFUSE_TIME + 0.1)
	_ok(run.bomb_state == run.Bomb.PLANTED, "the defuse waits for its own step")
	await _stand(run, pawn, 10, 0.0)
	_ok(run.next_cp == 11, "with the bomb planted checkpoint 10 counts")
	run._tick_bomb(Defuse.DEFUSE_TIME + 0.1)
	_ok(run.bomb_state == run.Bomb.DEFUSED, "%.0f s of Interact at the bomb defuses it" % Defuse.DEFUSE_TIME)
	await _stand(run, pawn, 11, 0.0)
	_ok(run.next_cp == 12, "with the bomb defused checkpoint 11 counts")
	run.test_hold = false
	var plant_prompt: String = Tutorial.prompt(Game, run.steps[10])
	_ok(plant_prompt.contains(Game.binding_text("interact")), "PLANT names the Interact key (%s)" % plant_prompt)

	# 12. finish: eerst stilstaan, dan pas sprinten
	pawn.velocity = Vector3(0, 0, 2.0)
	run._seen.clear()
	await _stand(run, pawn, 12, 2.0)
	_ok(not run.finished_run, "het laatste checkpoint telt pas met een sprint")
	pawn.velocity = Vector3(0, 0, Player.SPRINT_SPEED)
	await _stand(run, pawn, 12, 2.0)
	_ok(run.finished_run, "na de laatste stap is de run klaar")
	_ok(Tutorial.seen(), "de les staat op gezien na het halen")
	Tutorial.reset_seen()
	_ok(not Tutorial.seen(), "reset_seen zet de vlag weer uit")

	# Playtest: after the lesson you jump off the course into Townhouses and roam free; R brings you back.
	pawn.global_position = Vector3(0, run.FALL_Y - 1.0, 160.0)
	run._physics_process(1.0 / 60.0)
	_ok(run.free_roam and pawn.global_position.distance_to(run.FREE_ROAM_DROP) < 0.5, "jumping off after the finish drops you into the map (free roam)")
	run.restart()
	_ok(not run.free_roam and run.next_cp == 1, "restart from free roam goes back to the lesson")
	_ok(run.bomb_state == run.Bomb.LYING, "and the bomb lies on the course again")

	# Overslaan kan niet: staan bij het laatste checkpoint terwijl stap 1 nog moet, doet niets.
	run.restart()
	await _stand(run, pawn, 12, 2.0)
	_ok(run.next_cp == 1, "een checkpoint verderop overslaan kan niet (next_cp %d)" % run.next_cp)


## Zet de pawn op een checkpoint, laat de run één tick kijken en houd hem daar één frame.
func _stand(run: Node3D, pawn: Player, index: int, lift := 0.0) -> void:
	var p: Vector3 = run.checkpoints[mini(index, run.checkpoints.size() - 1)]
	pawn.global_position = p + Vector3.UP * (1.1 + lift)
	run._sample()
	run._check_checkpoints()
	await get_tree().process_frame


## De hintregel van de HUD moet de acties uit Settings tonen, niet een vaste letter.
func _test_hint() -> void:
	var hud := CanvasLayer.new()
	hud.set_script(load("res://scripts/hud/tutorial_hud.gd"))
	add_child(hud)
	await get_tree().process_frame
	var hint := String(hud.call("_controls_hint"))
	var restart := String(Game.binding_text("trials_restart"))
	var next := String(Game.binding_text("trials_next_line"))
	_ok(restart != "" and hint.contains(restart), "de hint toont de echte restart-toets (%s)" % restart)
	_ok(next != "" and not hint.contains(next + " "), "geen toets voor een volgende lijn: er is er maar een (%s)" % hint)
	var ev := InputEventKey.new()
	ev.keycode = KEY_F5
	Game.rebind("trials_restart", ev)
	var after := String(hud.call("_controls_hint"))
	_ok(after.contains("F5"), "na herbinden toont de hint de nieuwe toets (%s)" % after)
	Game.reset_bindings()


func _test_prompt() -> void:
	var lines := Trials.load_lines(Tutorial.MAP_ID)
	var steps: Array = lines[0]["steps"]
	var slide: Dictionary = steps[2]
	var text := Tutorial.prompt(Game, slide)
	_ok(text.contains("SLIDE"), "de prompt noemt de stap (%s)" % text)
	var ctrl := String(Game.binding_text("crouch"))
	_ok(ctrl != "" and text.contains(ctrl), "de prompt toont de echte toets voor crouch (%s)" % ctrl)
	var sprint_key := String(Game.binding_text("sprint"))
	_ok(sprint_key != "" and text.contains(sprint_key), "de prompt toont de echte toets voor sprint (%s)" % sprint_key)

	# Herbinden: de prompt moet mee veranderen, zonder dat er iets hard-coded staat.
	var old := String(Game.binding_text("crouch"))
	var ev := InputEventKey.new()
	ev.keycode = KEY_N
	Game.rebind("crouch", ev)
	var after := Tutorial.prompt(Game, slide)
	_ok(after.contains("N"), "na herbinden noemt de prompt de nieuwe toets (%s)" % after)
	_ok(old == "" or not after.contains(old), "de oude toets staat er niet meer in")
	Game.reset_bindings()
