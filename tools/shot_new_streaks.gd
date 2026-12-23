extends Node
## #617-#620: pictures of the new streaks in a real local match (needs a display, e.g. xvfb-run), from
## the player and from an opponent, plus the choice menu. `-- out=/dir [only=shield|blackout|menu]`
const MENU_SIZES := [Vector2i(1920, 1080), Vector2i(1024, 600)]

var _out := "/home/gianni/OpenBot/Shared/gevechtspel2-streaks617"
var _only := ""
var _main: Node
var _me: Player
var _foe: Player


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			_out = a.substr(4)
		elif a.begins_with("only="):
			_only = a.substr(5)
	DirAccess.make_dir_recursive_absolute(_out)
	get_window().size = Vector2i(1280, 720)
	Game.set_msaa(0) # the software renderer is slow enough
	Game.set_render_scale(0.6)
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
			for id in [&"shield", &"blackout"]:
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


func _grab(what: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, what])
	print("saved ", what)
