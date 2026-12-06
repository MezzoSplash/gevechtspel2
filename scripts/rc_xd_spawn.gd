class_name RcXdSpawn
extends RefCounted
## #317: getting an RC-XD into the world and finding it again — the server launch, the client
## visual, the by-owner/by-id lookups, the aborts and the camera release. Split out of
## `scripts/rc_xd.gd` as a pure move: the bodies are the old RcXd statics, and `rc_xd.gd` keeps
## static wrappers with the same names, so no call site changes.


## Authority only. False if this player already has a car or there is no scene to put it in.
static func launch(driver: Player) -> bool:
	if driver == null or not driver.is_inside_tree() or driver.is_dead:
		return false
	if for_owner(driver.peer_id) != null:
		return false
	var scene := driver.get_tree().current_scene
	if scene == null:
		return false
	var car := RcXd.new()
	car.owner_peer = driver.peer_id
	car.owner_team = driver.team_id
	car.net_id = Game.next_rc_id()
	car.authority_sim = true
	car.yaw = driver.rotation.y
	car.name = "rc_%d" % car.net_id
	scene.add_child(car)
	car.global_position = drop_point(driver)
	car.rotation.y = car.yaw
	if Game.is_networked():
		Game.sync_rc_spawn.rpc(car.net_id, car.owner_peer, car.owner_team, car.global_position, car.yaw)
	Game.announce_rc(car.owner_peer, car.owner_team)
	return true


## Client visual. The driver predicts; everyone else snaps to poses.
static func spawn_visual(net_id: int, peer: int, team: int, pos: Vector3, yaw_in: float) -> void:
	if by_id(net_id) != null:
		return
	var scene := (Engine.get_main_loop() as SceneTree).current_scene
	if scene == null:
		return
	var car := RcXd.new()
	car.net_id = net_id
	car.owner_peer = peer
	car.owner_team = team
	car.yaw = yaw_in
	car.authority_sim = false
	car.predict = peer == RcXd._local_peer()
	car.name = "rc_%d" % net_id
	scene.add_child(car)
	car.global_position = pos
	car.rotation.y = yaw_in


static func for_owner(peer: int) -> RcXd:
	for n in cars():
		var c := n as RcXd
		if c and c.authority_sim and not c._ended and c.owner_peer == peer:
			return c
	return null


static func by_id(id: int) -> RcXd:
	for n in cars():
		var c := n as RcXd
		if c and not c._ended and c.net_id == id:
			return c
	return null


static func authority_by_id(id: int) -> RcXd:
	var c := by_id(id)
	if c and c.authority_sim:
		return c
	return null


## Death, round end, killcam, leave: the car is gone and does not explode.
static func abort_for(peer: int) -> void:
	var c := for_owner(peer)
	if c:
		c.shutdown(false)


static func abort_all() -> void:
	for n in cars():
		var c := n as RcXd
		if c == null:
			continue
		if c._lingering:
			c.cut_view()
			continue
		if c._ended:
			continue
		if c.authority_sim:
			c.shutdown(false)
		else:
			c.dismiss_visual()


## Local driver died or left the view: drop the camera. The server copy is freed by abort_for.
static func release_view() -> void:
	Game.rc_view = false
	var hud := RcXd._hud()
	if hud:
		hud.set_rc_drive(false, 0.0, 0.0)
	var local := RcXd._local_player()
	if local:
		local.make_active_camera()
	for n in cars():
		var c := n as RcXd
		if c == null:
			continue
		if c._lingering:
			# Death already took the view back. Drop the held camera without stealing it again.
			c._lingering = false
			if c._cam:
				c._cam.current = false
			c.queue_free()
		elif c.predict and not c.authority_sim and not c._ended:
			c.dismiss_visual()


static func cars() -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return []
	return tree.get_nodes_in_group("rc_xd")


static func drop_point(driver: Player) -> Vector3:
	var fwd := -driver.global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var chest := driver.global_position + Vector3(0.0, 0.6, 0.0)
	var ahead := chest + fwd * 1.5
	var space := driver.get_world_3d().direct_space_state
	var wall := PhysicsRayQueryParameters3D.create(chest, ahead)
	wall.collision_mask = 1
	if not space.intersect_ray(wall).is_empty():
		ahead = chest
	var drop := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * 1.2, ahead + Vector3.DOWN * 6.0)
	drop.collision_mask = 1
	var hit := space.intersect_ray(drop)
	if hit.is_empty():
		return driver.global_position + Vector3(0.0, RcXd.HEIGHT * 0.5, 0.0)
	return hit.position + Vector3(0.0, RcXd.HEIGHT * 0.5 + 0.02, 0.0)
