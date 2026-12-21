extends "res://tools/_check_base.gd"
## #554, playtest log against the own server: three engine errors without a crash.
## 1. A late respawn (`[net] respawn ... applied late`) on a pawn that is still being built: `head` is set in
##    _ready, so PawnVitals.apply_respawn_state stopped half-way with a script error.
## 2. "Lambda capture at index 0 was freed": the DAILY TRIAL card asked the master for the world record and
##    the reply came after the menu was gone.
## 3. "Target and up vectors are colinear" every frame from speed_tell.gd while someone fell straight down.
## A Logger counts what the engine reports, so the check sees the errors the log showed.


class Catch extends Logger:
	var lines: PackedStringArray = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		lines.append("%d %s %s" % [error_type, code, rationale])

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func take() -> PackedStringArray:
		var out := lines
		lines = []
		return out


var _catch := Catch.new()


func _ready() -> void:
	OS.add_logger(_catch)
	await _check_late_respawn()
	await _check_daily_reply_after_menu()
	await _check_vertical_trail()
	OS.remove_logger(_catch)
	finish()


## The exact join path: a pending respawn is taken in MainSpawn.spawn_player_node, before add_child.
func _check_late_respawn() -> void:
	print("-- late respawn before _ready")
	var id := 7001
	var xf := Transform3D(Basis(Vector3.UP, 1.2), Vector3(4.0, 3.0, -6.0))
	Game._pending_respawn[id] = xf
	_catch.take()
	var p := MainSpawn.spawn_player_node({"id": id, "pos": Vector3(30, 1, 30), "n": "Late"}) as Player
	_ok(not Game._pending_respawn.has(id), "the pending respawn is taken by the new pawn")
	_ok(not p.is_node_ready() and p.head == null, "the pawn is not ready yet (head still null)")
	p.apply_respawn_state() # a second caller before _ready must not queue it twice
	var before := _catch.take()
	_ok(before.is_empty(), "no engine error before _ready %s" % [before])
	p.hp = 1
	p.is_dead = true
	add_child(p) # _ready runs here, the late respawn right after it
	var at := p.global_position
	await get_tree().process_frame
	var after := _catch.take()
	_ok(after.is_empty(), "no engine error when the respawn lands in _ready %s" % [after])
	_ok(at.distance_to(xf.origin) < 0.01, "the pawn stands at the respawn point, not the build spot (%s)" % at)
	_ok(p._spawn_xform.origin.distance_to(xf.origin) < 0.01, "the respawn point stays the spawn point (void pull)")
	_ok(p.hp == p.MAX_HP and not p.is_dead, "the respawn state is applied (hp %d, dead %s)" % [p.hp, p.is_dead])
	_ok(p.head != null and is_zero_approx(p.head.rotation.x), "head pitch reset")
	_ok(not p.ready.is_connected(p.apply_respawn_state), "the one-shot wait is gone after _ready")
	p.queue_free()
	await get_tree().process_frame
	_catch.take()


## The world-record reply arrives after the menu, its card and the label are freed.
func _check_daily_reply_after_menu() -> void:
	print("-- daily card: master reply after the menu is gone")
	var old_online: bool = Game.trials_online
	var old_addr: String = Game.master.address
	Game.trials_online = true
	Game.master.address = "no-port" # not empty, not splittable: the client answers {} on the next frame
	var pick := {"map": "quay", "line": 0}
	# Kept: the reply still lands and hides the line when the master did not answer.
	var menu := MainMenu.new()
	var panel := Control.new()
	var label := Label.new()
	label.name = "WorldBest"
	label.visible = true
	panel.add_child(label)
	add_child(panel)
	_catch.take()
	MenuDailyCard._ask_world(menu, panel, "2026-12-21", pick)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(not label.visible, "a kept card still gets the reply (no answer: the line hides)")
	# Freed before the reply: no capture error.
	MenuDailyCard._ask_world(menu, panel, "2026-12-21", pick)
	panel.free()
	menu.free()
	await get_tree().process_frame
	await get_tree().process_frame
	var errs := _catch.take()
	var captures := Array(errs).filter(func(s: String) -> bool: return s.contains("Lambda capture"))
	_ok(captures.is_empty() and errs.is_empty(), "no freed lambda capture when the reply is late %s" % [errs])
	Game.trials_online = old_online
	Game.master.address = old_addr


## A trail straight down (a drop, a dive) and straight up, then a diagonal: no colinear warning.
func _check_vertical_trail() -> void:
	print("-- speed trail: falling straight down")
	var tell := Node3D.new()
	tell.set_script(load("res://scripts/speed_tell.gd"))
	add_child(tell)
	await get_tree().process_frame
	_catch.take()
	var at := Vector3(0, 60, 0)
	for i in 30:
		at += Vector3(0, -0.5, 0)
		tell.tick(20.0, at, 1.0 / 60.0, null)
	for i in 20:
		at += Vector3(0, 0.5, 0)
		tell.tick(20.0, at, 1.0 / 60.0, null)
	var errs := _catch.take()
	_ok(errs.is_empty(), "no colinear warning on a vertical trail %s" % [errs.slice(0, 2)])
	var mm := (tell.get_node("SpeedTrail") as MultiMeshInstance3D).multimesh
	_ok(mm.instance_count > 1, "the vertical trail still draws segments (%d)" % mm.instance_count)
	for i in 20:
		at += Vector3(0.3, -0.3, 0.1)
		tell.tick(20.0, at, 1.0 / 60.0, null)
	_ok(_catch.take().is_empty(), "a diagonal trail stays quiet too")
	tell.queue_free()
	await get_tree().process_frame
