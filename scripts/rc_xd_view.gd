class_name RcXdView
extends RefCounted
## #317: the driver's view — the camera on a pivot that follows the raw mouse while the car turns
## under it, and the drive HUD line. Split out of `scripts/rc_xd.gd` as a pure move: the bodies are
## the old RcXd methods with the car passed in, and the camera nodes stay on the car, because the
## lifecycle (`cut_view`, `release_view`) frees them there.

const FOV := 80.0
## Behind the low RCExplody body. The old spot sat over the roof and showed only the fenders.
const OFFSET := Vector3(0.0, 0.55, 0.85)


## The camera swings on a pivot that follows the wish (raw mouse); the car turns under it.
func add_camera(car: RcXd) -> void:
	car._pivot = Node3D.new()
	car._pivot.name = "RcCamPivot"
	car.add_child(car._pivot)
	car._cam = Camera3D.new()
	car._cam.name = "RcCam"
	car._cam.fov = FOV
	car._cam.position = OFFSET
	car._pivot.add_child(car._cam)
	car._cam.current = true
	Game.rc_view = true
	show_hud(car)


func aim(car: RcXd) -> void:
	if car._pivot:
		car._pivot.rotation.y = wrapf(car._wish - car.rotation.y, -PI, PI)
	if car._cam:
		car._cam.rotation.x = car._pitch


func drop(car: RcXd) -> void:
	if car._cam:
		car._cam.current = false
	# Only the car this machine is driving may steal the view back. Aborting someone else's car must not.
	if not car._local_driver():
		return
	Game.rc_view = false
	var hud := RcXd._hud()
	if hud:
		hud.set_rc_drive(false, 0.0, 0.0)
	var local := RcXd._local_player()
	if local and is_instance_valid(local):
		local.make_active_camera()


func show_hud(car: RcXd) -> void:
	var hud := RcXd._hud()
	if hud and car._local_driver():
		hud.set_rc_drive(true, car.hp, car.life)
