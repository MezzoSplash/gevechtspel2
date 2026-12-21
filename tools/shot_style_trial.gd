extends Node
## Beeldbewijs voor #553: de style-trial-HUD in een echte Main (met minimap en de gewone HUD), tijdens een
## run met een open combo en op het eindscherm.
##   xvfb-run -a godot --path . --resolution 1280x720 res://tools/shot_style_trial.tscn -- --out DIR
var out := "/tmp"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out = args[i + 1]
	await get_tree().process_frame
	await _shots()
	print("SHOT STYLE TRIAL: done")
	get_tree().quit()


func _grab(name: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("  wrote %s/%s.png" % [out, name])


func _shots() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.0).timeout
	Game.show_minimap = true
	main._play_style(&"quay")
	var run: Node = null
	for i in 200:
		await get_tree().physics_frame
		if main.trials != null and main.trials.has_method("result_status"):
			run = main.trials
			break
	if run == null:
		push_error("geen style-trial")
		return
	if main.class_select.is_open():
		main.class_select._pick(0)
	var me: Player = Game.player_for_peer(main.multiplayer.get_unique_id())
	me.global_position = run._start + Vector3(3.0, 0.0, 0.0)
	for i in 4:
		await get_tree().physics_frame
	Game.combo_move(me.peer_id, Combo.WALLRUN)
	Game.combo_move(me.peer_id, Combo.WALLJUMP)
	var t0: Player = run.targets[0]
	t0.apply_hit(t0.global_position + Vector3.UP, Vector3.UP, 999.0, false, me.peer_id, &"rifle")
	for i in 4:
		await get_tree().physics_frame
	Game.combo_move(me.peer_id, Combo.SLIDE)
	Game.combo_move(me.peer_id, Combo.DIVE)
	await get_tree().create_timer(0.3).timeout
	await _grab("style_trial_run")
	run.time_left = 0.01
	for i in 4:
		await get_tree().physics_frame
	await get_tree().create_timer(0.3).timeout
	await _grab("style_trial_end")
