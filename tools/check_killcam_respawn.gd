extends "res://tools/_check_base.gd"
## #566: a player who dies early in the replay and respawns inside it must come back. The death breaks
## their crystal ghost (#321) and used to leave it hidden for the rest of the clip, so in Style FFA on
## Quay a player ran around invisible while their shots and tracers still showed. A made-up clip:
##   - ghost B dies at 3.0 s (the snapshots say alive 0.1 s longer, like a client's lag), lies dead
##     for RESPAWN_TIME and respawns 2 s later somewhere else;
##   - the killer dies at 2.8 s and respawns at 4.8 s (a trade: their viewmodel ghost has to come back too);
##   - ghost C leaves the snapshots for a while after its death instead of reading dead, then respawns;
##   - the victim dies at the kill and respawns before the replay ends: that ghost stays broken.
##   ./run.sh --headless res://tools/check_killcam_respawn.tscn   → "KILLCAM RESPAWN CHECK OK"

const B := 9101
const C := 9102
const V := 9103
const T0 := 2.5 # the first snapshot: the replay cannot start before it
const T_KILL := 8.0
const T_LAST := 10.2


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(0.6).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.last_bots = 1
	Game.bot_count = 1
	menu.set_match_choice(&"quay", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	var me: Player = null
	for i in 200:
		await get_tree().create_timer(0.1).timeout
		me = Game.player_for_peer(multiplayer.get_unique_id())
		if me != null and me.weapon != null and not Game.play_locked() and Game._round_active:
			break
	if me == null:
		_ok(false, "a round started")
		_finish()
		return
	if main.class_select != null and main.class_select.is_open():
		main.class_select.close_silently()
	Game.pause_open = false
	for n in get_tree().get_nodes_in_group("player"):
		if n is Player and n.is_bot:
			n.set_physics_process(false)
	main.get_node("CanvasLayer").visible = false

	var K := me.peer_id
	var kc: Killcam = Game.killcam
	kc._clips[V] = _clip(K)
	kc.play_final({"k": K, "v": V, "kt": 0, "vt": 1, "kn": "CHECK", "vn": "VICTIM", "w": "rifle", "hs": false})
	_ok(kc.is_playing(), "the replay starts")
	_ok(kc._pt <= 2.8, "the replay starts before the first death (%.2f s)" % kc._pt)
	if not kc.is_playing():
		_finish()
		return
	var whole := _parts(kc._ghosts[B].body)
	_ok(whole > 0, "ghost B has a crystal body to count (%d parts)" % whole)

	# Per ghost: was it seen hidden while dead, and seen again (visible, every part drawn) after respawning.
	var seen := {}
	for id in [B, C, K, V]:
		seen[id] = {"hidden_dead": false, "back": false, "parts": 0, "victim_back": false}
	var broke_b := false
	for i in 1200:
		kc._process(1.0 / 30.0)
		if not kc.is_playing():
			break
		var t := kc._pt
		broke_b = broke_b or bool(kc._ghosts[B].get("broken", false))
		_note(seen[B], kc._ghosts[B], t, 3.3, 4.9, 5.2, T_KILL)
		_note(seen[C], kc._ghosts[C], t, 3.3, 4.9, 5.2, T_KILL)
		_note(seen[K], kc._ghosts[K], t, 3.1, 4.7, 5.0, T_KILL)
		if t > 9.6 and (kc._ghosts[V].root as Node3D).visible:
			seen[V].victim_back = true
	_ok(broke_b, "B's death breaks B's ghost (#321)")
	for id in [B, C]:
		var s: Dictionary = seen[id]
		var name := "B" if id == B else "C (gone from the snapshots while dead)"
		_ok(s.hidden_dead, "ghost %s is hidden while dead" % name)
		_ok(s.back, "ghost %s is visible again after its respawn" % name)
		_ok(int(s.parts) == whole, "ghost %s comes back whole (%d of %d parts)" % [name, int(s.parts), whole])
	_ok(seen[K].hidden_dead and seen[K].back, "the killer's ghost (viewmodel) comes back after the trade")
	_ok(not seen[V].victim_back, "the victim's ghost stays broken after the kill, also when they respawn")
	if kc.is_playing():
		kc._end_playback()
	_finish()


func _note(s: Dictionary, g: Dictionary, t: float, dead_from: float, dead_to: float, back_from: float, back_to: float) -> void:
	var root: Node3D = g.root
	if t > dead_from and t < dead_to and not root.visible:
		s.hidden_dead = true
	if t > back_from and t < back_to and root.visible and bool(s.hidden_dead):
		s.back = true
		s.parts = maxi(int(s.parts), _parts(g.body))


func _parts(body: Node3D) -> int:
	var out: Array[MeshInstance3D] = []
	CrystalShatter.get_fx()._collect(body, out)
	return out.size()


func _clip(k: int) -> Dictionary:
	var frames: Array = []
	var t := T0
	while t <= T_LAST:
		var pawns := {}
		# The killer: dies at 2.8, respawns at 4.8 somewhere else, then lines up the kill.
		pawns[k] = _pawn(Vector3(0, 1, 0) if t < 4.8 else Vector3(-2, 1, 6), t < 2.9 or t >= 4.8)
		# B: dies at 3.0 (the snapshots say alive 0.1 s longer, a client's lag), respawns at 5.0 eight metres away.
		pawns[B] = _pawn(Vector3(3, 1, -6) if t < 5.0 else Vector3(-6, 1, -10), t < 3.1 or t >= 5.0)
		# C: dies at 3.0 and drops out of the snapshots until its respawn at 5.0.
		if t < 3.1 or t >= 5.0:
			pawns[C] = _pawn(Vector3(-3, 1, -6) if t < 5.0 else Vector3(8, 1, -12), true)
		# The victim: killed at T_KILL, back at 9.5, still inside the POST.
		pawns[V] = _pawn(Vector3(0, 1, -8) if t < 9.5 else Vector3(10, 1, 10), t < T_KILL + 0.1 or t >= 9.5)
		frames.append([t, pawns, PackedVector3Array(), []])
		t += 1.0 / Killcam.RATE
	var events: Array = [
		[2.8, "death", k, null, null, null],
		[3.0, "death", B, null, null, null],
		[3.0, "death", C, null, null, null],
		[T_KILL, "death", V, null, null, null],
	]
	var meta := {k: ["CHECK", 0], B: ["B", 1], C: ["C", 1], V: ["VICTIM", 1]}
	return {"t_kill": T_KILL, "frames": frames, "events": events, "meta": meta}


func _pawn(pos: Vector3, alive: bool) -> Array:
	return [pos, 0.0, 0.0, 0.0, 0, alive, Player.MOVE_NONE]


func _finish() -> void:
	print("KILLCAM RESPAWN CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)
