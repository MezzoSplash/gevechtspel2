extends Node
## #617-#620: pictures of the new streaks in a real local match (needs a display, e.g. xvfb-run), from
## the player and from an opponent, plus the choice menu. `-- out=/dir [only=shield|blackout|meteor|gravity|menu]`
## With `film` it only plays the scene, for a video: godot --write-movie x.avi --fixed-fps 30 ... -- film only=meteor
const MENU_SIZES := [Vector2i(1920, 1080), Vector2i(1024, 600)]

var _out := "/home/gianni/OpenBot/Shared/gevechtspel2-streaks617"
var _only := ""
var _film := false
var _rider: Player # a stand-in opponent whose Meteor this tool drives (its brain is off)
var _main: Node
var _me: Player
var _foe: Player


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			_out = a.substr(4)
		elif a.begins_with("only="):
			_only = a.substr(5)
		elif a == "film":
			_film = true
	DirAccess.make_dir_recursive_absolute(_out)
	if not _film:
		get_window().size = Vector2i(1280, 720)
	Game.set_msaa(0) # the software renderer is slow enough
	Game.set_render_scale(1.0 if _film else 0.6)
	Game.set_shadow_quality(0)
	Game.set_gfx_quality(0)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(_main)
	await get_tree().create_timer(1.4).timeout
	if _only in ["", "menu"]:
		await _menu()
		get_window().size = Vector2i(1280, 720)
	if _only != "menu":
		await _start()
		if _only in ["", "shield"]:
			await _shield()
		if _only in ["", "blackout"]:
			await _blackout()
		if _only in ["", "meteor"]:
			await _meteor()
		if _only in ["", "gravity"]:
			await _gravity()
	get_tree().quit()


func _menu() -> void:
	var menu = _main.get_node("CanvasLayer/Menu")
	menu.show_screen("streaks")
	var ed: StreakEditor = menu.streak_editor
	StreakSelect.set_local(Game, ["uav", "rcxd", "los"])
	for loc in ["en", "nl"]:
		TranslationServer.set_locale(loc)
		for size: Vector2i in MENU_SIZES:
			get_window().size = size
			await get_tree().create_timer(0.3).timeout
			for id in [&"shield", &"blackout", &"meteor", &"gravity"]:
				ed.refresh()
				ed.focus_index(ed.index_of(id))
				await _grab("menu_%s_%s_%d" % [loc, id, size.x])
	TranslationServer.set_locale("en")


## One bot that stands still, FFA on Quay, and me looking at it.
func _start() -> void:
	var menu = _main.get_node("CanvasLayer/Menu")
	Game.bot_count = 2
	menu.set_match_choice(&"quay", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	for _i in 300:
		await get_tree().create_timer(0.05).timeout
		_me = Game.player_for_peer(1)
		if _main.class_select != null and _main.class_select.is_open():
			_main.class_select.close_silently()
		if _me != null and Game._round_active and not Game.play_locked():
			break
	for p in Game.players():
		if p.is_bot:
			p._bot_brain = null
			p.set_physics_process(false)
			_foe = p
	Game.pause_open = false
	_foe.global_position = _me.global_position - _me.global_transform.basis.z * 3.2
	_foe.look_at(Vector3(_me.global_position.x, _foe.global_position.y, _me.global_position.z))
	await get_tree().create_timer(1.0).timeout


func _shield() -> void:
	CrystalShield.launch(_me)
	await get_tree().create_timer(0.5).timeout
	await _grab("shield_player")
	_me.set_armour(_me.armour - 25.0)
	await get_tree().create_timer(0.12).timeout
	await _grab("shield_player_hit")
	CrystalShield.launch(_foe)
	await get_tree().create_timer(0.5).timeout
	await _grab("shield_opponent")
	_foe.set_armour(_foe.armour - 25.0)
	await get_tree().create_timer(0.12).timeout
	await _grab("shield_opponent_hit")
	await get_tree().create_timer(1.0).timeout
	await _grab("shield_opponent_worn")
	_foe.set_armour(0.0)
	await get_tree().create_timer(0.12).timeout
	await _grab("shield_opponent_break")
	Game.clear_radar()


func _blackout() -> void:
	Streaks.grant_radar(Game, 1)
	await get_tree().create_timer(1.5).timeout
	await _grab("blackout_0_uav")
	Blackout.grant(Game, _foe.peer_id)
	await get_tree().create_timer(0.8).timeout
	await _grab("blackout_1_affected")
	Game.clear_radar()
	await get_tree().create_timer(0.5).timeout
	Blackout.grant(Game, 1)
	await get_tree().create_timer(0.6).timeout
	await _grab("blackout_2_owner")


## Mine first, from start to landing; then the same thing done to me.
func _meteor() -> void:
	_me.global_position = Vector3(0.0, 0.05, 24.0)
	_look(Vector3(0.0, 1.5, 0.0))
	_foe.global_position = Vector3(1.5, 0.05, 8.0)
	_me._spawn_protect = 0.0
	await get_tree().create_timer(1.0).timeout
	Meteor.launch(_me)
	await get_tree().create_timer(0.25).timeout
	await _grab("meteor_player_0_up")
	var t := 0.0
	var from := Vector2(_me._yaw, _me._pitch)
	while t < 0.7:
		t += get_process_delta_time()
		_look(Vector3(0.0, 0.0, 8.5), from, smoothstep(0.0, 0.7, t))
		await get_tree().process_frame
	await _grab("meteor_player_1_aim")
	Input.action_press("fire")
	await get_tree().create_timer(0.1).timeout
	Input.action_release("fire")
	await get_tree().create_timer(0.2).timeout
	await _grab("meteor_player_2_fall")
	while Meteor.for_owner(1) != null:
		await get_tree().physics_frame
	await get_tree().create_timer(0.12).timeout
	await _grab("meteor_player_3_impact")
	await get_tree().create_timer(1.5).timeout

	_rider = Game.players().filter(func(p: Player) -> bool: return p != _me and not p.is_dead)[0]
	_rider.global_position = Vector3(5.0, 0.05, -2.0)
	_me.global_position = Vector3(0.0, 0.05, 24.0)
	_look(Vector3(3.0, 5.5, 0.0))
	Game.set_hp(_me, Player.MAX_HP)
	await get_tree().create_timer(1.0).timeout
	var space := _me.get_world_3d().direct_space_state
	Meteor.begin(_rider.peer_id, _rider.global_position, _rider.global_position + Vector3.UP * MeteorAim.rise(space, _rider.global_position, Meteor.HEIGHT))
	await get_tree().create_timer(0.2).timeout
	await _grab("meteor_opponent_0_up")
	await get_tree().create_timer(0.8).timeout
	var m := Meteor.for_owner(_rider.peer_id)
	m._strike(_rider, Vector3(1.0, 0.0, 14.0))
	await get_tree().create_timer(0.28).timeout
	await _grab("meteor_opponent_1_fall")
	while Meteor.for_owner(_rider.peer_id) != null:
		await get_tree().physics_frame
	await get_tree().create_timer(0.12).timeout
	await _grab("meteor_opponent_2_impact")
	await get_tree().create_timer(1.5).timeout


## Mine first: thrown at an opponent, who is pulled in. Then one of theirs, with me in it.
func _gravity() -> void:
	_me.global_position = Vector3(-18.0, 0.05, 28.0)
	_look(Vector3(-7.0, 1.5, 28.0))
	_foe.global_position = Vector3(-2.0, 0.05, 27.0)
	_foe._spawn_protect = 0.0
	_foe.set_physics_process(true) # its brain is off: only the pull moves it
	Game.set_hp(_foe, Player.MAX_HP)
	await get_tree().create_timer(1.0).timeout
	GravityBomb.launch(_me)
	await get_tree().create_timer(0.3).timeout
	await _grab("gravity_player_0_throw")
	await _bomb_down()
	await get_tree().create_timer(0.5).timeout
	await _grab("gravity_player_1_pull")
	await get_tree().create_timer(1.1).timeout
	await _grab("gravity_player_2_hot")
	while not GravityBomb._live.is_empty():
		await get_tree().physics_frame
	await get_tree().create_timer(0.1).timeout
	await _grab("gravity_player_3_blast")
	await get_tree().create_timer(1.5).timeout

	var them: Player = Game.players().filter(func(p: Player) -> bool: return p != _me and not p.is_dead)[0]
	them.global_position = Vector3(-18.0, 0.05, 28.0)
	_me.global_position = Vector3(2.5, 0.05, 28.0)
	them.look_at(Vector3(_me.global_position.x, them.global_position.y, _me.global_position.z))
	_me._spawn_protect = 0.0
	Game.set_hp(_me, Player.MAX_HP)
	_look(Vector3(-5.0, 0.6, 28.0))
	await get_tree().create_timer(1.0).timeout
	GravityBomb.launch(them, Vector3(1.0, 0.05, 0.0).normalized())
	await get_tree().create_timer(0.35).timeout
	await _grab("gravity_opponent_0_coming")
	await _bomb_down()
	await get_tree().create_timer(0.4).timeout
	await _grab("gravity_opponent_1_pulled")
	_look(Vector3(30.0, 1.6, 28.0)) # turn round and run
	Input.action_press("move_forward")
	Input.action_press("sprint")
	while not GravityBomb._live.is_empty():
		await get_tree().physics_frame
	_look(Vector3(-3.0, 1.0, 28.0))
	await _grab("gravity_opponent_2_away")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await get_tree().create_timer(1.0).timeout


func _bomb_down() -> void:
	while not GravityBomb._live.is_empty() and GravityBomb._live.values()[0].phase == GravityBomb.Phase.FLY:
		await get_tree().physics_frame


func _physics_process(delta: float) -> void:
	if _rider != null and is_instance_valid(_rider):
		Meteor.drive(_rider, delta)


func _look(at: Vector3, from := Vector2.INF, share := 1.0) -> void:
	var d := at - (_me.global_position + Vector3.UP * 1.6)
	var to := Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	if from.is_finite():
		to = Vector2(lerp_angle(from.x, to.x, share), lerpf(from.y, to.y, share))
	_me._yaw = to.x
	_me._pitch = to.y
	_me.rotation.y = to.x
	_me.head.rotation.x = to.y


func _grab(what: String) -> void:
	if _film:
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, what])
	print("saved ", what)
