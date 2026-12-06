class_name RcXd
extends CharacterBody3D
## RC-XD killstreak. The server body is the one that drives, takes damage, and explodes.
## The driver's machine also runs a local copy so the wheel does not wait on ping.
## Other clients follow synced poses, smoothed. One car per player.
##
## Arcade handling: the mouse (and A/D) set where the driver wants to go (`_wish`), raw and
## instant, and the camera looks there. The car itself has inertia: throttle ramps, it brakes
## before it reverses, steers faster with speed, grips sideways but slides a little in a hard
## turn, keeps its speed off a kicker, bounces on landing and off walls. All of it is a plain
## integration on CharacterBody3D, the same on the server and in the driver's prediction.

# Engine
const SPEED := RcXdDrive.SPEED
const REVERSE := RcXdDrive.REVERSE
const ACCEL := RcXdDrive.ACCEL
const REVERSE_ACCEL := RcXdDrive.REVERSE_ACCEL
const BRAKE := RcXdDrive.BRAKE
const COAST := RcXdDrive.COAST
# Steering: heading chases _wish
const TURN_STAND := RcXdDrive.TURN_STAND
const TURN_MAX := RcXdDrive.TURN_MAX
const TURN_FULL_SPEED := RcXdDrive.TURN_FULL_SPEED
const TURN_HIGH_LOSS := RcXdDrive.TURN_HIGH_LOSS
const TURN_GAIN := RcXdDrive.TURN_GAIN
const TURN_ACCEL := RcXdDrive.TURN_ACCEL
const TURN_RATE := RcXdDrive.TURN_RATE
# Grip
const GRIP := RcXdDrive.GRIP
const DRIFT := RcXdDrive.DRIFT
# Air, landing, walls
const SLOPE_PULL := RcXdDrive.SLOPE_PULL
const LAND_BOUNCE := RcXdDrive.LAND_BOUNCE
const LAND_MIN := RcXdDrive.LAND_MIN
const WALL_BOUNCE := RcXdDrive.WALL_BOUNCE
const WALL_KEEP := RcXdDrive.WALL_KEEP
const WALL_MIN := RcXdDrive.WALL_MIN
# Body (visual only: the hitbox stays upright)
const TILT_PITCH := 0.010 # rad of nose up per m/s² of forward accel
const TILT_ROLL := 0.012 # rad of roll per m/s² of sideways accel
const TILT_MAX := 0.16
const SPRING := 140.0
const DAMP := 13.0
const SMOOTH := 18.0 # 1/s: how fast other clients' copies chase the synced pose
const CORRECT_M := 0.6 # driver copy: blend toward the server above this
const LIFE := 25.0
const MAX_HP := 48.0 # two rifle hits (34)
const BLAST_RADIUS := 8.0
const BLAST_DAMAGE := 220.0 # 100 HP out to about 4.4 m at the chest. 140 / 4.5 m only killed at their feet.
const VIEW_HOLD := 1.0 # the driver's camera stays on the blast this long
const SNAP_M := 2.0
const SEND_DT := 0.05
const WIDTH := 0.7
const HEIGHT := 0.45
const LENGTH := 1.1
const PITCH_MIN := -0.45
const PITCH_MAX := 0.40
const BODY_SCENE := preload("res://assets/gadgets/RCExplody.glb")
const DRIVE_SFX := preload("res://assets/sounds/rcxd_drive.wav")
const INPUT_STALE := 0.25 # s without a packet: the remote car coasts to a stop
# Gear whine. Pitch follows speed; a bit of throttle revs it before the car rolls.
const MOTOR_IDLE_PITCH := RcXdMotor.IDLE_PITCH
const MOTOR_FULL_PITCH := RcXdMotor.FULL_PITCH
const MOTOR_IDLE_DB := RcXdMotor.IDLE_DB
const MOTOR_FULL_DB := RcXdMotor.FULL_DB
const MOTOR_DRIVER_DB := RcXdMotor.DRIVER_DB # the camera sits inside unit_size, so the driver needs a little extra

var owner_peer := 0
var owner_team := 0
var net_id := 0
var hp := MAX_HP
var life := LIFE
var yaw := 0.0 # heading of the car (what is synced)
var _wish := 0.0 # driver's aim: mouse + A/D. The camera looks here; the car turns toward it.
var _turn := 0.0 # current yaw rate, rad/s
var _drive := RcXdDrive.new() # #317: the driving step lives in scripts/rc_xd_drive.gd
var _tilt := Vector2.ZERO # pitch, roll (body only)
var _tilt_v := Vector2.ZERO
var _bob := 0.0 # body height offset after a landing
var _bob_v := 0.0
var _prev_vel := Vector3.ZERO
var _was_floor := true
var _net_pos := Vector3.ZERO
var _net_vel := Vector3.ZERO
var _has_net := false
var _tilt_node: Node3D
var _pivot: Node3D
var _kick_t := 0.0 # s left in which a blast push counts as airborne even on the floor
var _prev_body_vel := Vector3.ZERO
var _floor_up := Vector3.UP
var authority_sim := false # server (or offline) body: damage and the blast happen here
var predict := false # driver's client copy, when they are not the server
var _pitch := 0.0
var _throttle := 0.0
var _net_yaw := 0.0
var _net_throttle := 0.0
var _input_age := 0.0
var _send_t := 0.0
var _ended := false
var _lingering := false # camera is held on a blast; the body is already gone
var _detonating := false # click is in: stop driving while the server blast catches up
var _cam: Camera3D
var _motor := RcXdMotor.new()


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
	car.global_position = _drop_point(driver)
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
	car.predict = peer == _local_peer()
	car.name = "rc_%d" % net_id
	scene.add_child(car)
	car.global_position = pos
	car.rotation.y = yaw_in


static func for_owner(peer: int) -> RcXd:
	for n in _cars():
		var c := n as RcXd
		if c and c.authority_sim and not c._ended and c.owner_peer == peer:
			return c
	return null


static func by_id(id: int) -> RcXd:
	for n in _cars():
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
	for n in _cars():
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
	var hud := _hud()
	if hud:
		hud.set_rc_drive(false, 0.0, 0.0)
	var local := _local_player()
	if local:
		local.make_active_camera()
	for n in _cars():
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


static func _cars() -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return []
	return tree.get_nodes_in_group("rc_xd")


static func _drop_point(driver: Player) -> Vector3:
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
		return driver.global_position + Vector3(0.0, HEIGHT * 0.5, 0.0)
	return hit.position + Vector3(0.0, HEIGHT * 0.5 + 0.02, 0.0)


func _ready() -> void:
	add_to_group("rc_xd")
	collision_layer = 4 # SHOT_MASK already includes this, so guns and knives hit the car
	collision_mask = 1 if authority_sim or predict else 0
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WIDTH, HEIGHT, LENGTH)
	shape.shape = box
	add_child(shape)
	_build_body()
	_add_motor()
	if _local_driver():
		_add_camera()
	rotation.y = yaw
	_wish = yaw
	_net_pos = global_position


func _exit_tree() -> void:
	# Freed without shutdown (scene leave): give the pawn its camera back. shutdown already cleared it.
	if _cam and _cam.current and _local_driver():
		_drop_camera()


func apply_remote_input(yaw_in: float, throttle_in: float) -> void:
	_net_yaw = yaw_in
	_net_throttle = clampf(throttle_in, -1.0, 1.0)
	_input_age = 0.0


func apply_net_pose(pos: Vector3, yaw_in: float, life_in: float, vel_in := Vector3.ZERO) -> void:
	if _ended:
		return
	if predict:
		life = life_in
		var off := global_position.distance_to(pos)
		if off > SNAP_M:
			global_position = pos
			yaw = yaw_in
			rotation.y = yaw
			velocity = vel_in
			_turn = 0.0
		elif off > CORRECT_M:
			# Drifted apart (a wall, a bump): pull back gently so it does not snap.
			global_position = global_position.lerp(pos, 0.25)
			velocity = velocity.lerp(vel_in, 0.25)
		return
	if not _has_net:
		global_position = pos
		rotation.y = yaw_in
	_has_net = true
	_net_pos = pos
	_net_vel = vel_in
	yaw = yaw_in


func apply_hp(value: float) -> void:
	hp = clampf(value, 0.0, MAX_HP)
	_show_hud()


## Shots and knives. Destroying it does not splash, so shooting the car is safe.
func damage(amount: float) -> void:
	if not authority_sim or _ended or amount <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	_push_hp()
	if hp <= 0.0:
		shutdown(false)


func dismiss_visual() -> void:
	if _ended:
		return
	_ended = true
	_stop_motor()
	_drop_camera()
	queue_free()


## `splash` is the detonator and the 25s timer. A shot, a death, or a round end passes false.
func shutdown(splash: bool) -> void:
	if _ended:
		return
	_ended = true
	_stop_motor()
	var pos := global_position
	if authority_sim and splash:
		_blast(pos)
		if not Game.is_dedicated:
			Grenade.play_boom(pos, true)
	if authority_sim and _rpc_live():
		Game.mark_rc_done(net_id)
		Game.sync_rc_end.rpc(net_id, pos, splash)
	_close(splash)


func client_end(exploded: bool, pos: Vector3) -> void:
	if _ended:
		return
	_ended = true
	_stop_motor()
	if exploded and not Game.is_dedicated:
		Grenade.play_boom(pos, true)
	_close(exploded)


## Free the car. A blast keeps the driver's camera for VIEW_HOLD so the kill is visible.
func _close(exploded: bool) -> void:
	collision_layer = 0
	collision_mask = 0
	if _tilt_node:
		_tilt_node.visible = false
	if exploded and _cam and _local_driver() and not Game.is_dedicated:
		_lingering = true
		var hud := _hud()
		if hud:
			hud.set_rc_drive(false, 0.0, 0.0)
		get_tree().create_timer(VIEW_HOLD).timeout.connect(_end_linger)
		return
	_drop_camera()
	queue_free()


func _end_linger() -> void:
	if not _lingering or not is_inside_tree():
		return
	_lingering = false
	# Death or a round change may already have given the view back.
	if Game.rc_view:
		_drop_camera()
	elif _cam:
		_cam.current = false
	queue_free()


## Gear whine (#317): the sound itself lives in `scripts/rc_xd_motor.gd`; these are the wrappers the
## car's own lifecycle already calls.
func _add_motor() -> void:
	_motor.start(self)


func _stop_motor() -> void:
	_motor.stop()


## Speed spins the gears; throttle revs them before the car actually moves.
func _tick_motor(delta: float) -> void:
	_motor.tick(self, delta)


## Round end, killcam, leave: the held camera does not outlive the match.
func cut_view() -> void:
	if not _lingering:
		return
	_lingering = false
	_drop_camera()
	queue_free()


func _physics_process(delta: float) -> void:
	if _ended:
		return
	if authority_sim:
		_input_age += delta
		life -= delta
		if life <= 0.0:
			shutdown(true)
			return
		_step(delta)
		_publish_pose(delta)
	elif predict:
		_step(delta)
		_send_input(delta)
	else:
		_follow(delta)
	_animate_body(delta)
	_tick_motor(delta)
	if _local_driver():
		_show_hud()


func _process(_delta: float) -> void:
	if _cam and not _ended:
		_aim_camera()


func _input(event: InputEvent) -> void:
	if not _local_driver() or _ended or event.is_echo():
		return
	if Game.pause_open or Game.play_locked() or Game.chat_open:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var look_y := motion.relative.y
		if Game.invert_y:
			look_y = -look_y
		var sens := Player.MOUSE_SENS * Game.mouse_sens
		_wish -= motion.relative.x * sens
		_pitch = clampf(_pitch - look_y * sens, PITCH_MIN, PITCH_MAX)
		_aim_camera()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("fire"):
		_detonate()
		get_viewport().set_input_as_handled()


## Blast push (Knockback). Lifts the car off the floor for a moment so the upward part is kept.
func add_kick(imp: Vector3) -> void:
	if _ended:
		return
	velocity += imp
	_kick_t = 0.25
	_tilt_v += Vector2(-imp.y * 0.3, imp.x * 0.05)


## Driving (#317): the step, the wall bounce, the slope stick and the controls live in
## `scripts/rc_xd_drive.gd`; these are the wrappers the car's own tick already calls.
func _step(delta: float) -> void:
	_drive.step(self, delta)


func _bump(before: Vector3) -> bool:
	return _drive.bump(self, before)


func _keep_slope_speed(wish: Vector3, heading: Vector3, before: Vector3) -> void:
	_drive.keep_slope_speed(self, wish, heading, before)


func _read_controls(delta: float) -> void:
	_drive.read_controls(self, delta)


## Other clients: chase the synced pose (and run ahead on its velocity) instead of hopping 20×/s.
func _follow(delta: float) -> void:
	if not _has_net:
		return
	_net_pos += _net_vel * delta
	var k := 1.0 - exp(-SMOOTH * delta)
	var prev := global_position
	global_position = global_position.lerp(_net_pos, k)
	rotation.y = lerp_angle(rotation.y, yaw, k)
	velocity = (global_position - prev) / maxf(delta, 0.0001)


## Pitch on throttle and brake, roll in a turn, a bob after landing. Body only.
func _animate_body(delta: float) -> void:
	if _tilt_node == null or delta <= 0.0:
		return
	var accel := (velocity - _prev_body_vel) / delta
	_prev_body_vel = velocity
	var basis_now := Basis(Vector3.UP, rotation.y)
	var fwd := -basis_now.z
	var right := basis_now.x
	var a_long := clampf(accel.dot(fwd), -40.0, 40.0)
	var a_side := clampf(accel.dot(right), -40.0, 40.0)
	var target := Vector2(
		clampf(a_long * TILT_PITCH, -TILT_MAX, TILT_MAX),
		clampf(a_side * TILT_ROLL, -TILT_MAX, TILT_MAX))
	_tilt_v += ((target - _tilt) * SPRING - _tilt_v * DAMP) * delta
	_tilt += _tilt_v * delta
	_bob_v += (-_bob * SPRING - _bob_v * DAMP) * delta
	_bob = clampf(_bob + _bob_v * delta, -0.12, 0.12)
	# Lie on the floor under the car (ramps), in the car's own yaw frame.
	var up := Vector3.UP
	if authority_sim or predict:
		if is_on_floor():
			up = get_floor_normal()
	else:
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * (HEIGHT * 0.5 + 0.35))
		q.collision_mask = 1
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			up = hit.normal
	var local_up := basis_now.inverse() * up
	_floor_up = _floor_up.lerp(local_up, 1.0 - exp(-12.0 * delta)).normalized()
	var align := Basis(Quaternion(Vector3.UP, _floor_up))
	_tilt_node.basis = align * Basis.from_euler(Vector3(_tilt.x, 0.0, _tilt.y))
	_tilt_node.position.y = _bob


func _send_input(delta: float) -> void:
	if not Game.is_networked():
		return
	_send_t -= delta
	if _send_t > 0.0:
		return
	_send_t = SEND_DT
	Game.rc_drive.rpc_id(1, net_id, _wish, _throttle)


func _publish_pose(delta: float) -> void:
	if not Game.is_networked():
		return
	_send_t -= delta
	if _send_t > 0.0:
		return
	_send_t = SEND_DT
	Game.sync_rc_pose.rpc(net_id, global_position, yaw, life, velocity)


func _detonate() -> void:
	if _ended or _detonating or Game.pause_open or Game.play_locked():
		return
	_detonating = true
	_throttle = 0.0
	if authority_sim:
		shutdown(true)
	elif predict and Game.is_networked():
		Game.rc_drive.rpc_id(1, net_id, _wish, 0.0)
		Game.rc_detonate.rpc_id(1, net_id)


## Same rules as the grenade: no teammates, the driver can still hurt their own pawn.
func _blast(pos: Vector3) -> void:
	for n in get_tree().get_nodes_in_group("player"):
		var p := n as Player
		if p == null or p.is_dead:
			continue
		if p.peer_id != owner_peer and p.team_id == owner_team and not Game.is_ffa():
			continue
		var dist := pos.distance_to(p.global_position + Vector3(0.0, 1.0, 0.0))
		if dist > BLAST_RADIUS or not _blast_reaches(pos, p):
			continue
		var dmg := BLAST_DAMAGE * (1.0 - dist / BLAST_RADIUS)
		p.apply_hit(p.global_position + Vector3(0, 1, 0), Vector3.UP, dmg, false, owner_peer, &"rcxd", 1.0, pos)
	Knockback.blast(pos, BLAST_RADIUS, Knockback.RCXD_POWER, owner_peer, owner_team, self)


func _blast_reaches(pos: Vector3, p: Player) -> bool:
	var space := get_world_3d().direct_space_state
	for h in [1.0, 1.6, 0.3]:
		var query := PhysicsRayQueryParameters3D.create(pos, p.global_position + Vector3(0.0, h, 0.0))
		query.collision_mask = 1
		if space.intersect_ray(query).is_empty():
			return true
	return false


func _push_hp() -> void:
	if _local_driver():
		_show_hud()
	elif Game.is_networked() and authority_sim and owner_peer > 0:
		Game.sync_rc_hp.rpc_id(owner_peer, net_id, hp)


func _add_camera() -> void:
	# The camera swings on a pivot that follows the wish (raw mouse); the car turns under it.
	_pivot = Node3D.new()
	_pivot.name = "RcCamPivot"
	add_child(_pivot)
	_cam = Camera3D.new()
	_cam.name = "RcCam"
	_cam.fov = 80.0
	# Behind the low RCExplody body. The old spot sat over the roof and showed only the fenders.
	_cam.position = Vector3(0.0, 0.55, 0.85)
	_pivot.add_child(_cam)
	_cam.current = true
	Game.rc_view = true
	_show_hud()


func _aim_camera() -> void:
	if _pivot:
		_pivot.rotation.y = wrapf(_wish - rotation.y, -PI, PI)
	if _cam:
		_cam.rotation.x = _pitch


func _drop_camera() -> void:
	if _cam:
		_cam.current = false
	# Only the car this machine is driving may steal the view back. Aborting someone else's car must not.
	if not _local_driver():
		return
	Game.rc_view = false
	var hud := _hud()
	if hud:
		hud.set_rc_drive(false, 0.0, 0.0)
	var local := _local_player()
	if local and is_instance_valid(local):
		local.make_active_camera()


func _show_hud() -> void:
	var hud := _hud()
	if hud and _local_driver():
		hud.set_rc_drive(true, hp, life)


## RCExplody faces +Z. The car and its camera look down -Z, so the mesh is turned around.
## Scaled onto the existing hitbox: shots still use WIDTH / HEIGHT / LENGTH.
func _build_body() -> void:
	_tilt_node = Node3D.new()
	_tilt_node.name = "Tilt"
	add_child(_tilt_node)
	var model := BODY_SCENE.instantiate() as Node3D
	model.name = "Body"
	model.rotation.y = PI
	_tilt_node.add_child(model)
	var bounds := _mesh_bounds(model)
	var span := maxf(bounds.size.z, 0.05)
	model.scale = Vector3.ONE * (LENGTH / span)
	bounds = _mesh_bounds(model)
	var mid := bounds.get_center()
	model.position -= Vector3(mid.x, bounds.position.y + HEIGHT * 0.5, mid.z)
	_add_team_mark(-HEIGHT * 0.5 + bounds.size.y)


func _mesh_bounds(model: Node3D) -> AABB:
	var acc := AABB()
	var has := false
	var stack: Array = [[model, model.transform]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is MeshInstance3D and (node as MeshInstance3D).mesh:
			var box: AABB = xf * (node as MeshInstance3D).mesh.get_aabb()
			acc = box if not has else acc.merge(box)
			has = true
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, xf * (child as Node3D).transform])
			else:
				stack.append([child, xf])
	return acc if has else AABB(Vector3.ZERO, Vector3.ONE)


## The GLB uses one paint for both teams. The roof bar is how you tell them apart.
func _add_team_mark(top_y: float) -> void:
	var mark := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.02, 0.36)
	mark.mesh = box
	var paint := Player.team_color(owner_team)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = paint
	mat.emission_enabled = true
	mat.emission = paint
	mat.emission_energy_multiplier = 0.8
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mark.material_override = mat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.position = Vector3(0.0, top_y - 0.005, 0.0)
	_tilt_node.add_child(mark)


func _local_driver() -> bool:
	var p := Game.player_for_peer(owner_peer)
	return p != null and p.is_local()


func _rpc_live() -> bool:
	if not Game.is_networked():
		return false
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer)


static func _local_peer() -> int:
	if not Game.is_networked():
		return 1
	return Game.multiplayer.get_unique_id()


static func _hud() -> Hud:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.get_first_node_in_group("hud") as Hud


static func _local_player() -> Player:
	for n in _cars_players():
		var p := n as Player
		if p and p.is_local():
			return p
	return null


static func _cars_players() -> Array:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return []
	return tree.get_nodes_in_group("player")
