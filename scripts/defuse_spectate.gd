class_name DefuseSpectate
extends Node3D
## #161: a dead player in Defuse watches the round over a living teammate's shoulder until the next
## round respawns everyone. Fire or Jump steps to the next living teammate; with no teammate left it
## watches whoever is still standing. Local only: nothing goes over the network. The pawn's own camera
## comes back the moment this machine's pawn lives again (or the round leaves the spectating phases);
## a camera someone else made current (the killcam) is left alone.

const BACK := 3.4 # m behind the target's eye
const UP := 0.7
const LOOK_AHEAD := 6.0
const FOLLOW := 12.0 # 1/s position catch-up

var cam: Camera3D
var target: Player
var _taken := false # this camera was made current by us and has not been handed back yet


func _ready() -> void:
	cam = Camera3D.new()
	cam.name = "SpectateCam"
	cam.fov = Game.fov
	cam.far = 700.0
	add_child(cam)


## Who a dead `me` may watch: living teammates first; with none, any living pawn. Sorted by peer id
## so stepping through them is stable.
static func candidates(me: Player) -> Array[Player]:
	var mates: Array[Player] = []
	var rest: Array[Player] = []
	for p in Game.players():
		if p == me or p.is_dead:
			continue
		if me != null and p.team_id == me.team_id:
			mates.append(p)
		else:
			rest.append(p)
	var out := mates if not mates.is_empty() else rest
	out.sort_custom(func(a: Player, b: Player) -> bool: return a.peer_id < b.peer_id)
	return out


## This machine's pawn is dead in a running Defuse round (live or just decided).
static func wanted(me: Player) -> bool:
	if me == null or not me.is_dead or not Game.is_defuse() or Game.defuse.is_empty():
		return false
	if not Game._round_active or Game.killcam_active:
		return false
	var ph := int(Game.defuse.phase)
	return ph == Defuse.LIVE or ph == Defuse.POST


func _local() -> Player:
	for p in Game.players():
		if p.is_local():
			return p
	return null


func _process(delta: float) -> void:
	var me := _local()
	if not wanted(me):
		_release(me)
		return
	var list := candidates(me)
	if list.is_empty():
		_release(me)
		return
	if target == null or not is_instance_valid(target) or target.is_dead or not list.has(target):
		target = list[0]
	elif not Game.chat_open and not Game.pause_open and (Input.is_action_just_pressed("fire") or Input.is_action_just_pressed("jump")):
		target = list[(list.find(target) + 1) % list.size()]
	_follow(delta, not _taken)
	if not _taken:
		cam.current = true
		_taken = true


func _follow(delta: float, snap: bool) -> void:
	var spot := shoulder_spot(get_world_3d().direct_space_state, target)
	var want: Vector3 = spot[0]
	cam.global_position = want if snap else cam.global_position.lerp(want, clampf(FOLLOW * delta, 0.0, 1.0))
	var look: Vector3 = spot[1]
	if not look.is_equal_approx(cam.global_position):
		cam.look_at(look, Vector3.UP)


## Over-the-shoulder spot for `target`: [where the camera wants to be, where it looks]. Kept out of
## walls: it stops short of whatever is between the eye and the spot. Also the 3rd-person view of the
## spectator mode (#431).
static func shoulder_spot(space: PhysicsDirectSpaceState3D, target: Player) -> Array[Vector3]:
	var eye := target.global_position + Vector3(0, 1.55, 0)
	var basis := Basis(Vector3.UP, target.rotation.y)
	var pitch := target.head.rotation.x if target.head else 0.0
	var fwd := (basis * Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD).normalized()
	var want := eye - fwd * BACK + Vector3.UP * UP
	var q := PhysicsRayQueryParameters3D.create(eye, want)
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var cut := (hit.position as Vector3).distance_to(eye)
		want = (hit.position as Vector3).lerp(eye, 0.15)
		if cut < 2.0:
			want += Vector3.UP * (2.0 - cut) * 0.6 # a wall right behind: look over the head, not from inside it
	return [want, eye + fwd * LOOK_AHEAD]


## Hand the view back to the pawn, but only while this camera is the current one: the killcam may have
## taken it (and gives it back to whatever was current before it, which can be this camera after the
## match's last round, so this runs every frame, not once).
func _release(me: Player) -> void:
	_taken = false
	target = null
	if cam.current and me != null and is_instance_valid(me) and me.camera:
		me.camera.current = true


## `p` is the pawn this machine's spectator camera follows (its nametag would sit in the middle of the view).
static func is_watching(p: Player) -> bool:
	if not Game.is_defuse():
		return false
	var props := Game.get_node_or_null("DefuseProps") as DefuseProps
	return props != null and props.spectate != null and props.spectate._taken and props.spectate.target == p


## Name of who is being watched ("" when nobody), for the HUD.
func watching() -> String:
	return target.display_name if _taken and target != null and is_instance_valid(target) else ""
