extends Node
## #321 crystal shatter, headless: a kill breaks the B1 body into shards that fly away from the hit with
## the body's own speed, a headshot breaks the head first, the seams dim on a copy (not the live glow),
## the shard count is capped (lower on graphics Low), the shards fade and are freed, the live kill and
## the killcam replay both break, a replay hides live breaks, and a dedicated server breaks nothing.
##   godot --headless --path . res://tools/check_crystal_shatter.tscn   → "CRYSTAL SHATTER CHECK OK"
var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_match_choice(&"quay", Game.MODE_TDM)
	for b in menu._bot_boxes:
		b.value = 1
	menu.play_local_pressed.emit()
	for i in 200:
		await get_tree().create_timer(0.1).timeout
		if Game._round_active and Game.player_for_peer(1):
			break
	var bot: Player = null
	for n in get_tree().get_nodes_in_group("player"):
		if n is Player and n.is_bot:
			n.set_physics_process(false) # freeze the AI; this check does the killing
			if bot == null:
				bot = n
	if bot == null:
		_ok(false, "a bot to break")
		_done()
		return
	for i in 3:
		await get_tree().process_frame
	var fx := CrystalShatter.get_fx()
	fx.set_physics_process(false) # the check steps it
	CrystalShatter.clear()

	await _breaks(bot, fx)
	await _cap_and_life(bot, fx)
	await _live_kill(bot, fx)
	await _killcam(bot, fx)
	_dedicated(bot)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			await _shots(main, bot, fx, a.substr(6))
	_done()


func _parts(body: Node3D) -> int:
	var out: Array[MeshInstance3D] = []
	CrystalShatter.get_fx()._collect(body, out)
	return out.size()


func _mean_pos(fx: CrystalShatter) -> Vector3:
	var sum := Vector3.ZERO
	for s in fx._shards:
		sum += (s.node as Node3D).global_position
	return sum / maxf(float(fx._shards.size()), 1.0)


func _breaks(bot: Player, fx: CrystalShatter) -> void:
	var body := bot.body_mesh
	var crystal := body.get_node("Crystal") as CrystalBody
	var n := _parts(body)
	_ok(n >= 12 and n <= CrystalShatter.MAX_LOW, "the figure has %d drawn parts (enough to read as a break, few enough for Low)" % n)

	# Shot from +x, standing still: the shards go to -x and up.
	var centre := bot.global_position + Vector3.UP * CrystalShatter.CHEST
	var made := CrystalShatter.break_body(body, centre + Vector3(6, 0, 0), false, Vector3.ZERO)
	_ok(made == n, "a kill makes one shard per part (%d of %d)" % [made, n])
	var p0 := _mean_pos(fx)
	for i in 6:
		fx.step(1.0 / 60.0)
	var d := _mean_pos(fx) - p0
	_ok(d.x < -0.15 and d.y > 0.0, "the shards fly away from the hit and up (%.2f m sideways, %.2f up)" % [d.x, d.y])
	var energy := crystal.glow.emission_energy_multiplier
	var dimmed := -1.0
	for s in fx._shards:
		var m := (s.node as MeshInstance3D).material_override as StandardMaterial3D
		if m != null and m.emission_enabled and m != crystal.glow:
			dimmed = m.emission_energy_multiplier
	_ok(dimmed >= 0.0 and dimmed < energy, "the seams dim on a copy (%.2f < %.2f)" % [dimmed, energy])
	_ok(is_equal_approx(crystal.glow.emission_energy_multiplier, energy), "the live body's glow is left alone (it respawns with it)")
	CrystalShatter.clear()

	# A surfer: shot from the side (+z) while moving 14 m/s along +x. The break flies along.
	CrystalShatter.break_body(body, centre + Vector3(0, 0, 6), false, Vector3(14, 0, 0))
	p0 = _mean_pos(fx)
	for i in 6:
		fx.step(1.0 / 60.0)
	d = _mean_pos(fx) - p0
	_ok(d.x > 0.8 and d.z < 0.0, "a kill on a moving body carries its speed (%.2f m along, %.2f m away from the shot)" % [d.x, d.z])
	CrystalShatter.clear()

	# Headshot: the head goes first, the rest waits HEAD_LEAD.
	CrystalShatter.break_body(body, centre + Vector3(6, 0, 0), true, Vector3.ZERO)
	var start := {}
	for s in fx._shards:
		start[s.node] = (s.node as Node3D).global_position
	fx.step(CrystalShatter.HEAD_LEAD * 0.5)
	var head_moved := false
	var rest_still := true
	var heads := 0
	for s in fx._shards:
		var moved := (s.node as Node3D).global_position.distance_to(start[s.node]) > 0.001
		if s.head:
			heads += 1
			head_moved = head_moved or moved
		elif moved:
			rest_still = false
	_ok(heads >= 1 and head_moved and rest_still, "a headshot breaks the head first (%d head shards moving, the rest still)" % heads)
	CrystalShatter.clear()


func _cap_and_life(bot: Player, fx: CrystalShatter) -> void:
	var from := bot.global_position + Vector3(6, 1, 0)
	for i in 10:
		CrystalShatter.break_body(bot.body_mesh, from)
	_ok(CrystalShatter.count() <= CrystalShatter.MAX, "ten breaks stay within the cap (%d <= %d)" % [CrystalShatter.count(), CrystalShatter.MAX])
	CrystalShatter.clear()
	var q := Game.gfx_quality
	Game.gfx_quality = 0
	for i in 10:
		CrystalShatter.break_body(bot.body_mesh, from)
	_ok(CrystalShatter.count() <= CrystalShatter.MAX_LOW, "graphics Low keeps fewer (%d <= %d)" % [CrystalShatter.count(), CrystalShatter.MAX_LOW])
	Game.gfx_quality = q
	var nodes: Array = []
	for s in fx._shards:
		nodes.append(s.node)
	var faded := false
	var t := 0.0
	while t < CrystalShatter.LIFE + 0.1:
		fx.step(1.0 / 30.0)
		t += 1.0 / 30.0
		if CrystalShatter.count() > 0 and (fx._shards[0].node as MeshInstance3D).transparency > 0.5:
			faded = true
	_ok(faded, "the shards fade out before they go")
	_ok(CrystalShatter.count() == 0 and fx._glows.is_empty(), "after %.1f s nothing is left" % CrystalShatter.LIFE)
	await get_tree().process_frame
	var left := 0
	for n in nodes:
		if is_instance_valid(n):
			left += 1
	_ok(left == 0, "every shard node is freed (%d left)" % left)


func _live_kill(bot: Player, fx: CrystalShatter) -> void:
	var me := Game.player_for_peer(1)
	var head := bot.body_mesh.get_node("HeadHit") as Node3D
	var res := bot.apply_hit(head.global_position, Vector3.UP, 1000.0, true, 1, &"rifle", 1.6, me.global_position)
	_ok(bool(res.killed) and bool(res.headshot), "a headshot kill on the bot")
	var waiting := 0
	for s in fx._shards:
		if float(s.wait) > 0.0:
			waiting += 1
	_ok(CrystalShatter.count() > 0 and waiting > 0, "the live kill breaks the body, head first (%d shards, %d waiting)" % [CrystalShatter.count(), waiting])
	_ok(not bot.body_mesh.visible, "the dead pawn's body is hidden: only the shards are left")
	var corpses := PhysFx.get_fx()._corpses.size()
	_ok(corpses == 0, "no falling copy on top of the break (%d)" % corpses)
	CrystalShatter.clear()
	# A replay is playing: the live world is hidden, a death must not break into it.
	bot.apply_respawn_state()
	await get_tree().process_frame
	Game.killcam._playing = true
	bot.apply_hurt_state(0.0, true, me.global_position)
	Game.killcam._playing = false
	_ok(CrystalShatter.count() == 0 and PhysFx.get_fx()._corpses.size() == 0, "no live break or corpse while a replay plays")
	bot.apply_respawn_state()
	await get_tree().process_frame


func _killcam(bot: Player, fx: CrystalShatter) -> void:
	var k := Game.killcam
	var tmpl := (load("res://scenes/player.tscn") as PackedScene).instantiate()
	var root := Node3D.new()
	get_tree().current_scene.add_child(root)
	root.global_position = bot.global_position + Vector3(3, 0, 0)
	var body := (tmpl.get_node("BodyMesh") as Node3D).duplicate() as Node3D
	tmpl.free()
	root.add_child(body)
	Player.pose_body(body, 0.0)
	await get_tree().process_frame
	var killer := Node3D.new()
	get_tree().current_scene.add_child(killer)
	killer.global_position = root.global_position + Vector3(0, 0, 8)
	k._ghosts[9001] = {"root": root, "body": body}
	k._ghosts[9002] = {"root": killer, "body": Node3D.new()}
	k._break_ghost(9001, 9002, true)
	var made := CrystalShatter.count()
	_ok(made > 0 and not root.visible, "the replay breaks the victim's ghost and hides it (%d shards)" % made)
	var p0 := _mean_pos(fx)
	for i in 6:
		fx.step(1.0 / 60.0)
	_ok((_mean_pos(fx) - p0).z < 0.0, "away from the killer's ghost")
	k._break_ghost(9001, 9002, true)
	_ok(CrystalShatter.count() == made, "a ghost breaks once")
	KillcamPuppets.pose_ghost(k, k._ghosts[9001], [root.global_position, 0.0, 0.0, 0.0, 0, true], null, 0.0, false)
	_ok(not root.visible, "a frame that still says alive does not bring the broken ghost back")
	(k._ghosts[9002].body as Node).free()
	k._ghosts.erase(9001)
	k._ghosts.erase(9002)
	root.queue_free()
	killer.queue_free()
	CrystalShatter.clear()


func _dedicated(bot: Player) -> void:
	Game.is_dedicated = true
	var made := CrystalShatter.break_body(bot.body_mesh, bot.global_position + Vector3(6, 1, 0))
	Game.is_dedicated = false
	_ok(made == 0 and CrystalShatter.count() == 0, "a dedicated server breaks nothing")


## Needs a display: -- shots=/dir → shatter_{0,1,2,3}.png, the intact body, then 0.1 / 0.3 / 0.8 s into a
## headshot break from the camera's side.
func _shots(main: Node, bot: Player, fx: CrystalShatter, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for cl in main.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = false
	bot.set_process(false)
	bot.nametag.visible = false
	var cam := Camera3D.new()
	cam.fov = 50
	add_child(cam)
	# A side with 4 m of open air between the camera and the body (a spawn often has a wall close by).
	var space := bot.get_world_3d().direct_space_state
	var chest := bot.global_position + Vector3.UP * 1.2
	var eye := chest + Vector3(0, 0.3, 4.0)
	for i in 16:
		var cand := chest + Vector3(0, 0.3, 0) + Vector3(sin(i * TAU / 16.0), 0, cos(i * TAU / 16.0)) * 4.0
		var q := PhysicsRayQueryParameters3D.create(chest, cand + (cand - chest).normalized() * 0.5)
		q.exclude = [bot.get_rid()]
		if space.intersect_ray(q).is_empty():
			eye = cand
			break
	cam.look_at_from_position(eye, bot.global_position + Vector3.UP * 1.0)
	cam.current = true
	for i in 30:
		await get_tree().process_frame
	var times := [0.0, 0.1, 0.3, 0.8]
	var t := 0.0
	for i in times.size():
		if i == 1:
			CrystalShatter.break_body(bot.body_mesh, eye, true, Vector3.ZERO)
			bot.body_mesh.visible = false
		while t < float(times[i]) - 0.0001:
			fx.step(1.0 / 60.0)
			t += 1.0 / 60.0
		if i == 0:
			t = 0.0
		for f in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/shatter_%d.png" % [dir, i])
	bot.body_mesh.visible = true
	CrystalShatter.clear()


func _done() -> void:
	print("CRYSTAL SHATTER CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
