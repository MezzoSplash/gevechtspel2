extends "res://tools/_check_base.gd"
## Round-start build-up: plays from the start of the countdown (freeze), fades out 5 s into the round.
##   godot --headless res://tools/check_round_music.tscn
##   ... -- --slow   the game clock at 0.4 of real time, as on an overloaded computer
## The track (14 s) plays in real time and the round runs on the game clock. When that clock falls behind,
## the track is over by itself before second 5. Nobody stopped it, so that is not "too early"; the fade is
## then judged on a second play of the same track.

var ran_out := false # the track reached its own end at full volume


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.bot_count = 0
	menu.set_match_choice(&"quay", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	if OS.get_cmdline_user_args().has("--slow"):
		Engine.time_scale = 0.4
	# `finished` comes only from the end of the track, never from stop().
	Game._tension.finished.connect(_on_track_end)
	_ok(await _until(func() -> bool: return Game.round_frozen and _start_on(), 10.0), "it starts in the countdown")
	_ok(await _until(func() -> bool: return Game._round_active and not Game.round_frozen, 15.0), "the round starts")
	_ok(_start_on() or ran_out, "it was not stopped before the start")
	await _until(func() -> bool: return not _start_on(), 10.0)
	var gone := Game._round_timer
	for i in 3: # `finished` arrives a frame after `playing` turns false
		await get_tree().process_frame
	if ran_out and gone < Game.TENSION_START_LEN:
		print("  the track was over by itself at %.2f s: the game clock ran behind" % gone)
		await _until(func() -> bool: return Game._round_timer >= Game.TENSION_START_LEN, 10.0)
		Game.play_tension(false)
		await get_tree().process_frame
		_ok(_start_on(), "a second play, after second 5")
		var from := Game._round_timer
		await _until(func() -> bool: return not _start_on(), 10.0)
		gone = Game.TENSION_START_LEN + Game._round_timer - from
	_ok(gone >= Game.TENSION_START_LEN and gone <= Game.TENSION_START_LEN + Game.TENSION_FADE + 0.5, "it is gone after second 5 and one fade (%.2f s)" % gone)
	print("ROUND MUSIC CHECK ", "OK" if fails == 0 else "FAILED")
	finish()


func _on_track_end() -> void:
	if Game._tension.stream == Game._tension_start_stream and Game._tension.volume_db > -1.0:
		ran_out = true


func _start_on() -> bool:
	return Game._tension.playing and Game._tension.stream == Game._tension_start_stream


## Waits in game seconds. False when it did not happen.
func _until(cond: Callable, seconds: float) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return false
