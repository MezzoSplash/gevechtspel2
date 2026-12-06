class_name RcXdEnd
extends RefCounted
## #317: how an RC-XD ends — a shot, the 25 s timer, the driver's own click, a death or a round
## change. Split out of `scripts/rc_xd.gd` as a pure move: the bodies are the old RcXd methods with
## the car passed in, `rc_xd.gd` keeps the same names as thin wrappers, and `VIEW_HOLD` stays there
## as the alias the camera release reads.


func dismiss_visual(car: RcXd) -> void:
	if car._ended:
		return
	car._ended = true
	car._stop_motor()
	car._drop_camera()
	car.queue_free()


## `splash` is the detonator and the 25s timer. A shot, a death, or a round end passes false.
func shutdown(car: RcXd, splash: bool) -> void:
	if car._ended:
		return
	car._ended = true
	car._stop_motor()
	var pos := car.global_position
	if car.authority_sim and splash:
		car._blast(pos)
		if not Game.is_dedicated:
			Grenade.play_boom(pos, true)
	if car.authority_sim and car._rpc_live():
		Game.mark_rc_done(car.net_id)
		Game.sync_rc_end.rpc(car.net_id, pos, splash)
	close(car, splash)


func client_end(car: RcXd, exploded: bool, pos: Vector3) -> void:
	if car._ended:
		return
	car._ended = true
	car._stop_motor()
	if exploded and not Game.is_dedicated:
		Grenade.play_boom(pos, true)
	close(car, exploded)


## Free the car. A blast keeps the driver's camera for VIEW_HOLD so the kill is visible.
func close(car: RcXd, exploded: bool) -> void:
	car.collision_layer = 0
	car.collision_mask = 0
	if car._tilt_node:
		car._tilt_node.visible = false
	if exploded and car._cam and car._local_driver() and not Game.is_dedicated:
		car._lingering = true
		var hud := RcXd._hud()
		if hud:
			hud.set_rc_drive(false, 0.0, 0.0)
		car.get_tree().create_timer(RcXd.VIEW_HOLD).timeout.connect(car._end_linger)
		return
	car._drop_camera()
	car.queue_free()


func end_linger(car: RcXd) -> void:
	if not car._lingering or not car.is_inside_tree():
		return
	car._lingering = false
	# Death or a round change may already have given the view back.
	if Game.rc_view:
		car._drop_camera()
	elif car._cam:
		car._cam.current = false
	car.queue_free()


## Round end, killcam, leave: the held camera does not outlive the match.
func cut_view(car: RcXd) -> void:
	if not car._lingering:
		return
	car._lingering = false
	car._drop_camera()
	car.queue_free()
