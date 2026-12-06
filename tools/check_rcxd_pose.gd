extends Node3D
## Body and camera pose probe (#317). `check_rcxd` only records the car's own motion, so a move
## that touches the body or the camera can look identical there. This probe writes what the player
## actually sees per physics tick: the car's transform, the body node on top of it (lean, roll, bob)
## and the driver camera (pivot heading, pitch, world origin).
##   godot --headless --fixed-fps 60 --path . res://tools/check_rcxd_pose.tscn -- out=/tmp/rcxd_pose.csv
## Its output is meant to be diffed between two checkouts (`tools/rcxd_pose.sh A B`): equal files
## mean the split changed nothing visible.

var out := "/tmp/rcxd_pose.csv"
var rows: PackedStringArray = []
var _holder: Node3D
var _car: RcXd
var _run := 0
var _t := 0.0
var _dt := 1.0 / 60.0
var _pivot_moved := 0.0 # largest pivot heading seen: 0 means the camera never turned
var _pitch_min := 10.0 # the camera never looking up or down would leave these at their seeds
var _pitch_max := -10.0
var _cam_moved := 0.0
var _cam_start := Vector3.ZERO


## Runs after the car in tree order, so it reads the pose the car just produced.
class Rec extends Node:
	var probe: Node

	func _physics_process(_delta: float) -> void:
		probe._record()


func _ready() -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	# The cars live in their own holder, so the recorder added after it always ticks after them.
	_holder = Node3D.new()
	_holder.name = "Cars"
	add_child(_holder)
	var rec := Rec.new()
	rec.name = "Rec"
	rec.probe = self
	add_child(rec)
	_run_all.call_deferred()


func _box(pos: Vector3, size: Vector3, rot_x := 0.0) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var s := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	s.shape = shape
	b.add_child(s)
	add_child(b)
	b.global_transform = Transform3D(Basis(Vector3.RIGHT, rot_x), pos)


func _run_all() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(400, 1, 400))   # floor, top at y 0
	_box(Vector3(0, 1.5, -60), Vector3(20, 3, 1))     # wall 60 m ahead of run 2
	_box(Vector3(40, 0.0, -10.0), Vector3(4, 0.4, 3.4), deg_to_rad(18.0)) # kicker for run 3
	for i in 4:
		await get_tree().physics_frame
	await _drive(1, Vector3(0, 0.3, 0), [[1.0, PI * 0.5, 1.0], [1.5, PI * 0.5, 0.4]])
	await _drive(2, Vector3(0, 0.3, -40), [[2.0, 0.0, 1.0]])
	await _drive(3, Vector3(40, 0.3, 8), [[2.0, 0.0, 1.0]])
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_line("t,run,car_x,car_y,car_z,yaw,body_x,body_y,body_z,body_rx,body_ry,body_rz,pivot_y,pitch,cam_x,cam_y,cam_z")
	for r in rows:
		f.store_line(r)
	f.close()
	var why := ""
	if rows.size() < 300:
		why = "only %d rows" % rows.size()
	elif _pivot_moved < 0.5:
		why = "camera pivot never turned"
	elif _pitch_max - _pitch_min < 0.2:
		why = "camera never looked up or down"
	elif _cam_moved < 2.0:
		why = "camera never moved with the car"
	print("RCXD POSE CHECK %s (%d rows) -> %s" % ["OK" if why == "" else "FAILED: " + why, rows.size(), out])
	get_tree().quit(0 if why == "" else 1)


func _drive(run: int, start: Vector3, plan: Array) -> void:
	_run = run
	_t = 0.0
	_car = RcXd.new()
	_car.authority_sim = true
	_car.owner_peer = -99
	_car.net_id = 9000 + run
	_holder.add_child(_car)
	_car.global_position = start
	_car.life = 999.0
	# A real driver camera, so the pivot and the pitch are part of the recorded pose.
	_car._add_camera()
	var base_wish := _car.yaw
	for step in plan:
		var left: float = step[0]
		while left > 0.0:
			# The mouse: raw yaw and pitch, jittery on purpose so a lean or a camera bug shows up.
			base_wish += sin(_t * 3.1) * 0.004
			_car._wish = base_wish
			_car._pitch = sin(_t * 2.3) * 0.3
			_car.apply_remote_input(step[1], step[2])
			await get_tree().physics_frame
			if not is_instance_valid(_car):
				print("  run %d: car freed" % run)
				return
			_t += _dt
			left -= _dt
	_car.shutdown(false)
	_car = null
	for i in 3:
		await get_tree().physics_frame


func _record() -> void:
	var c := _car
	if c == null or not is_instance_valid(c) or c._ended:
		return
	var p := c.global_position
	var b := c._tilt_node.global_transform if c._tilt_node else Transform3D()
	var bp := b.origin
	var br := b.basis.get_euler()
	var pivot := c._pivot.rotation.y if c._pivot else 0.0
	var cam := c._cam.global_position if c._cam else Vector3.ZERO
	_pivot_moved = maxf(_pivot_moved, absf(pivot))
	_pitch_min = minf(_pitch_min, c._pitch)
	_pitch_max = maxf(_pitch_max, c._pitch)
	if _cam_start == Vector3.ZERO:
		_cam_start = cam
	_cam_moved = maxf(_cam_moved, _cam_start.distance_to(cam))
	rows.append("%.3f,%d,%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f" % [
		_t, _run, p.x, p.y, p.z, c.rotation.y,
		bp.x, bp.y, bp.z, br.x, br.y, br.z,
		pivot, c._pitch, cam.x, cam.y, cam.z,
	])
