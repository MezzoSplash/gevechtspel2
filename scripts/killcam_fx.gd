class_name KillcamFx
extends RefCounted
## #624: the streaks around the bodies in the killcam: Meteor, Gravity Bomb, Crystal Shield, Overdrive
## and the UAV. Next to KillcamStreaks, which does the hands, the cars and the camera. In slot 4 of a
## snapshot, again only while there is something:
##   {"met": {peer: [phase, landing spot or INF]}, "grav": {id: [pos, owner, pulling, s left]},
##    "shield": {peer: left}, "od": {peer: true}, "uav": {id: [transform, team, centre]}, "lock": true}
## The kill that ends a round also calls off every streak, a moment before the replay's own ending. "lock"
## marks the frames after that: what a living body wore then stays on until the clip ends.

const VIEW_COS := 0.82 # the bomb counts as in the killer's view within about 35 degrees of the middle
const VIEW_M := 18.0 # and this close
const SPOT_OUT := 8.0 # m: where the camera stands that watches a bomb the killer did not look at
const SPOT_UP := 4.0
const SPOT_MIN := 3.0
const EYE_LIFT := 0.8 # m over the bomb's floor: what a look at the bomb looks at

var _killer := 0
var _stage: Node3D
var _worn := {} # slot 4 of the last frame before the lock
var _worn_t := 0.0
var _meteors := {} # peer -> MeteorFx
var _bombs := {} # id -> {root, fx, pull}
var _shields := {} # peer -> {ring, left, flash}
var _drives := {} # peer -> {glow, trail, sfx}
var _drones := {} # id -> Node3D
var _t := INF # clip time of the last tick


# --- Recording ---

static func record(tree: SceneTree, out: Dictionary) -> void:
	for p in Game.players():
		var m := Meteor.for_owner(p.peer_id)
		if m != null and m.phase != Meteor.Phase.DOWN:
			_put(out, "met", p.peer_id, [int(m.phase), _landing(m, p)])
		if CrystalShield.for_owner(p.peer_id) != null:
			_put(out, "shield", p.peer_id, CrystalShield.left_of(p))
		if Overdrive.for_owner(p.peer_id) != null:
			_put(out, "od", p.peer_id, true)
	for b: GravityBomb in GravityBomb.live():
		_put(out, "grav", b.net_id, [b.global_position, b.owner_peer, b.phase == GravityBomb.Phase.PULL, b.left])
	for n in tree.get_nodes_in_group("uav_drone"):
		var d := n as UavDrone
		if d != null and not d.is_queued_for_deletion():
			_put(out, "uav", d.net_id, [d.global_transform, d.team, d.centre])
	if Game.killcam_active:
		out["lock"] = true


static func _put(out: Dictionary, kind: String, id: int, what: Variant) -> void:
	(out.get_or_add(kind, {}) as Dictionary)[id] = what


## Where the rider is going to come down. Only the rider's own machine knows it while they still aim;
## elsewhere it follows from the look that came over the net.
static func _landing(m: Meteor, p: Player) -> Vector3:
	if m.phase == Meteor.Phase.RISE:
		return Vector3.INF
	if m.phase == Meteor.Phase.FALL:
		return m.target
	return m._spot(p, p._yaw, p._pitch) if p.is_local() else m._spot(p, p.rotation.y, p.head.rotation.x)


# --- Reading a clip ---

## The killer is up in the air or has a bomb out: worth watching, also while the body stands still.
static func busy(frame: Array, killer: int) -> bool:
	return KillcamStreaks.slot(frame, "met").has(killer) or not _bomb_of(frame, killer).is_empty()


static func _bomb_of(frame: Array, killer: int) -> Array:
	var bombs := KillcamStreaks.slot(frame, "grav")
	for id in bombs:
		if int(bombs[id][1]) == killer:
			return bombs[id]
	return []


## Where the bomb that made this kill went off, INF for any other kill.
static func blast(clip: Dictionary, killer: int) -> Vector3:
	var at := Vector3.INF
	if str(clip.info.get("w", "")) == "gravity":
		for f in clip.frames:
			var b := _bomb_of(f, killer)
			if not b.is_empty() and bool(b[2]) and float(f[0]) <= float(clip.t_kill) + KillcamStreaks.KILL_GAP:
				at = b[0]
	return at


## The bomb kills on its own: the thrower may be far away, behind a wall or dead by then. Then a camera
## near the bomb takes over from its landing on. {} when the killer had it in view.
static func bomb_run(k: Killcam, killer: int) -> Dictionary:
	var at := blast(k._clip, killer)
	if not at.is_finite():
		return {}
	var t0 := INF
	var pose: Array = []
	for f in k._clip.frames:
		if float(f[0]) > float(k._clip.t_kill):
			break
		var b := _bomb_of(f, killer)
		if t0 == INF and not b.is_empty() and bool(b[2]) and (b[0] as Vector3).distance_to(at) < 0.1:
			t0 = float(f[0])
		pose = (f[1] as Dictionary).get(killer, pose)
	var space := k.get_viewport().find_world_3d().direct_space_state
	var mid := at + Vector3.UP * EYE_LIFT
	var side := Vector3.BACK
	if not pose.is_empty():
		var eye := (pose[0] as Vector3) + Vector3.UP * Player.STAND_EYE
		if bool(pose[5]) and _sees(space, eye, float(pose[1]), float(pose[2]), mid):
			return {}
		if Vector2(eye.x - mid.x, eye.z - mid.z).length() > 0.5:
			side = Vector3(eye.x - mid.x, 0.0, eye.z - mid.z).normalized()
	var spot := _spot_by(space, mid, side)
	if t0 == INF or spot.distance_to(mid) < SPOT_MIN:
		return {}
	var view := Transform3D(Basis.looking_at(mid - spot, Vector3.UP), spot)
	return {"key": "grav", "t0": t0, "t1": float(k._clip.t_kill), "till": INF, "kill": true, "last": [at], "view": view}


static func _sees(space: PhysicsDirectSpaceState3D, eye: Vector3, yaw: float, pitch: float, at: Vector3) -> bool:
	var look := Vector3.FORWARD.rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	return eye.distance_to(at) <= VIEW_M and look.dot((at - eye).normalized()) >= VIEW_COS \
			and space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at, 1)).is_empty()


## The place around `mid` with the most room, tried from the thrower's side round to the back.
static func _spot_by(space: PhysicsDirectSpaceState3D, mid: Vector3, side: Vector3) -> Vector3:
	var best := mid
	for i in 8:
		var turn := (float(i + 1) / 2.0 if i % 2 == 1 else -float(i) / 2.0) * PI / 4.0
		var to := side.rotated(Vector3.UP, turn) * SPOT_OUT + Vector3.UP * SPOT_UP
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(mid, mid + to, 1))
		var room := to if hit.is_empty() else to.limit_length(maxf(mid.distance_to(hit.position) - 0.4, 0.0))
		if room.length() > best.distance_to(mid) + 0.5:
			best = mid + room
	return best


# --- Playback ---

func _init(k: Killcam, killer: int, stage: Node3D) -> void:
	_killer = killer
	_stage = stage
	for f in k._clip.frames:
		if KillcamStreaks.locked(f):
			break
		_worn = f[KillcamStreaks.SLOT] if (f as Array).size() > KillcamStreaks.SLOT and f[KillcamStreaks.SLOT] is Dictionary else {}
		_worn_t = float(f[0])


## A frame's slot, with what was still worn at the lock in the frames after it.
func _slot(frame: Array, kind: String) -> Dictionary:
	if not KillcamStreaks.locked(frame):
		return KillcamStreaks.slot(frame, kind)
	var d: Variant = _worn.get(kind)
	return d if d is Dictionary else {}


## `in_eyes`: the camera is in the killer's own eyes, where the own shield and rock look different.
func apply(k: Killcam, a: Array, b: Array, w: float, t: float, in_eyes: bool) -> void:
	var near := a if w < 0.5 else b
	var dt := clampf(t - _t, 0.0, 0.25) if _t != INF else 0.0
	var fresh := _t == INF or t < _t # the first tick, or a step back: nothing starts or breaks now
	_t = t
	_pose_meteors(k, a, b, w, dt, fresh)
	_pose_bombs(a, b, w, dt)
	_pose_shields(k, _slot(near, "shield"), dt, fresh, in_eyes)
	_pose_drives(k, _slot(near, "od"), t, fresh)
	_pose_drones(a, b, w, t)


## The body itself is in the snapshots, the way up and down included. This adds the crystal around
## anyone but the killer, and the ring on the floor: the killer's from the aiming on, like they saw it.
func _pose_meteors(k: Killcam, a: Array, b: Array, w: float, dt: float, fresh: bool) -> void:
	var ma := KillcamStreaks.slot(a, "met")
	var mb := KillcamStreaks.slot(b, "met")
	var now := ma if w < 0.5 else mb
	for id in now:
		if not k._ghosts.has(id):
			continue
		var g: Dictionary = k._ghosts[id]
		var root: Node3D = g.root
		var pa: Variant = (a[1] as Dictionary).get(id)
		var pb: Variant = (b[1] as Dictionary).get(id)
		if ma.has(id) and mb.has(id) and pa != null and pb != null:
			root.global_position = (pa[0] as Vector3).lerp(pb[0], w) # it can fall faster than a jump cut
		var own := int(id) == _killer
		if own and is_instance_valid(g.model):
			(g.model as Node3D).visible = false # no gun up there, like live
		var phase := int(now[id][0])
		var spot: Vector3 = now[id][1]
		if not _meteors.has(id):
			var made := MeteorFx.new()
			made.set_process(false)
			_stage.add_child(made)
			made.launch(root, own, phase == Meteor.Phase.RISE and not fresh)
			_meteors[id] = made
		var fx: MeteorFx = _meteors[id]
		if spot.is_finite() and phase == Meteor.Phase.FALL and not fx.falling:
			fx.fall(spot)
		elif spot.is_finite() and (own or phase == Meteor.Phase.FALL):
			fx.mark(spot)
		fx.tick(dt, k._speed_at(_t))
	for id in _meteors.keys():
		if not now.has(id):
			(_meteors[id] as Node).queue_free() # down: the blast is an event of its own
			_meteors.erase(id)


func _pose_bombs(a: Array, b: Array, w: float, dt: float) -> void:
	var ga := KillcamStreaks.slot(a, "grav")
	var gb := KillcamStreaks.slot(b, "grav")
	var now := ga if w < 0.5 else gb
	for id in now:
		var s: Array = now[id]
		if _bombs.has(id) and _bombs[id].pull and not bool(s[2]): # a step back to before the landing
			_drop_bomb(id)
		if not _bombs.has(id):
			var root := Node3D.new()
			_stage.add_child(root)
			var made := GravityBombFx.new()
			made.set_process(false)
			root.add_child(made)
			_bombs[id] = {"root": root, "fx": made, "pull": false}
		var c: Dictionary = _bombs[id]
		var fx: GravityBombFx = c.fx
		var at: Vector3 = s[0]
		var left := float(s[3])
		if ga.has(id) and gb.has(id):
			if (ga[id][0] as Vector3).distance_to(gb[id][0]) < Killcam.SNAP_JUMP:
				at = (ga[id][0] as Vector3).lerp(gb[id][0], w)
			left = lerpf(float(ga[id][3]), float(gb[id][3]), w)
		(c.root as Node3D).global_position = at
		if bool(s[2]) and not c.pull:
			c.pull = true
			fx.pull(GravityBomb.PULL_TIME)
		if c.pull:
			fx._t = GravityBomb.PULL_TIME - left - dt # the pull runs on the recorded clock
		fx.tick(dt)
	for id in _bombs.keys():
		if not now.has(id):
			_drop_bomb(id)


func _drop_bomb(id: int) -> void:
	(_bombs[id].root as Node).queue_free()
	_bombs.erase(id)


func _pose_shields(k: Killcam, now: Dictionary, dt: float, fresh: bool, in_eyes: bool) -> void:
	for id in k._ghosts:
		var g: Dictionary = k._ghosts[id]
		var root: Node3D = g.root
		var on: bool = now.has(id) and not g.get("gone", false) and not g.get("broken", false)
		if not on and not _shields.has(id):
			continue
		if not _shields.has(id):
			_shields[id] = {"ring": CrystalShield.make_ring(), "left": 0.0, "flash": 0.0}
			root.add_child(_shields[id].ring)
		var c: Dictionary = _shields[id]
		var ring: Node3D = c.ring
		var was := float(c.left)
		c.left = float(now[id]) if on else 0.0
		var keep := CrystalShield.shards_of(c.left)
		if fresh:
			c.flash = 0.0
		elif c.left < was: # every machine hears it wear down, so does the replay
			c.flash = CrystalShield.FLASH
			if keep < CrystalShield.shards_of(was):
				CrystalShield.fling_from(ring, keep, Vector3.ZERO, true)
				CrystalShield.say(root, CrystalShield.SFX_CRACK if keep > 0 else CrystalShield.SFX_BREAK, -6.0 if keep > 0 else 0.0)
		elif c.left > was:
			CrystalShield.say(root, CrystalShield.SFX_UP, -4.0)
		c.flash = maxf(float(c.flash) - dt, 0.0)
		CrystalShield.show_shards(ring, keep)
		CrystalShield.pose_ring(ring, dt, (g.head as Node3D).position.y, int(id) == _killer and in_eyes, float(c.flash))


func _pose_drives(k: Killcam, now: Dictionary, t: float, fresh: bool) -> void:
	for id in now:
		if _drives.has(id) or not k._ghosts.has(id):
			continue
		var root: Node3D = k._ghosts[id].root
		var made := {"glow": Overdrive.make_glow(), "trail": Overdrive.make_trail(), "sfx": Overdrive.make_sfx()}
		for part in made.values():
			root.add_child(part)
		_drives[id] = made
		if not fresh:
			(made.sfx as AudioStreamPlayer3D).play()
	for id in _drives:
		var glow: Node3D = _drives[id].glow
		var trail: CPUParticles3D = _drives[id].trail
		glow.visible = now.has(id)
		glow.scale = Vector3.ONE * Overdrive.glow_size(t)
		trail.visible = now.has(id)
		trail.speed_scale = k._speed_at(t)


func _pose_drones(a: Array, b: Array, w: float, t: float) -> void:
	var ua := _slot(a, "uav")
	var ub := _slot(b, "uav")
	var now := ua if w < 0.5 else ub
	for id in now:
		if not _drones.has(id):
			var made := Node3D.new()
			_stage.add_child(made)
			UavDrone.add_visual(made, Player.team_color(int(now[id][1])))
			_drones[id] = made
		var at: Transform3D = now[id][0]
		if ua.has(id) and ub.has(id):
			at = (ua[id][0] as Transform3D).interpolate_with(ub[id][0], w)
		if t > _worn_t and KillcamStreaks.locked(b): # flies on along its circle
			var mid: Vector3 = now[id][2]
			var turn := Transform3D(Basis(Vector3.UP, -TAU * (t - _worn_t) / UavDrone.LAP_TIME), Vector3.ZERO)
			at = turn.translated(mid).translated_local(-mid) * at
		(_drones[id] as Node3D).global_transform = at
	for id in _drones:
		(_drones[id] as Node3D).visible = now.has(id)
