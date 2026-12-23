class_name KillcamStreaks
extends RefCounted
## #624: the killstreaks in the killcam. `record` puts what is out there in slot 4 of a snapshot, only
## while there is something, so older clips and frames without a streak read the same as before:
##   {"los": {peer: [pos, yaw, pitch, kills, swing]},
##    "rc": {net_id: [pos, yaw, owner, team, tilt, bob, look yaw, look pitch]}}
## The streaks that stay around a body (and the bomb and the drone) are KillcamFx's part of that slot.
## Every machine writes down what it saw itself. In the replay this object (Killcam._streaks) owns the
## hands and the cars, and a camera of its own that takes over from the killer's eyes while they fly the
## hands or drive the car. `free_all` drops the lot.

const SLOT := 4
const KILL_GAP := 0.4 # s between the end of a streak and the kill that still belong together
const CLICK_M := 3.0 # the body came along when it stands this close to where the hands were
const BLAST_GAP := 0.3 # s, and m below: the blast that ended a car
const BLAST_M := 3.0
const BASH_OUT := 0.22 # m the hands punch forward
const BASH_LEAD := 0.06 # s the punch starts before the hit lands
const BODY_NEAR := 0.9 # m: closer than this the camera is inside the killer's own body
const SPEED_JUMP := 45.0 # m/s: faster is the cut from the body to the hands, not a flight

var _killer := 0
var _cam: Camera3D
var _body_cam: Camera3D # the killer's eyes
var _stage: Node3D # everything built here hangs under it
var _runs: Array[Dictionary] = [] # the killer's own flights and drives: key, t0, t1, last, till, kill
var _run: Dictionary = {} # the one the camera is on, empty in the body
var _bashes := {} # peer -> times (s) a bash landed
var _hands := {} # peer -> Node3D
var _cars := {} # net_id -> {root, tilt, motor, at}
var _nuts := {} # peer -> the coconut on that ghost
var _whoosh: AudioStreamPlayer
var _fx: KillcamFx
var _blast := Vector3.INF # where the Gravity Bomb went off that made this kill
var _started := false # a clip that opens in mid flight has no hands leaving


# --- Recording ---

static func record(tree: SceneTree) -> Dictionary:
	var out := {}
	var los := {}
	for n in tree.get_nodes_in_group(LosHands.GROUP):
		var h := n as LosHands
		if h == null or LosHands.for_owner(h.owner_peer) != h:
			continue
		var p := Game.player_for_peer(h.owner_peer)
		var swing := WeaponMoves.melee_amount(p.weapon) if p and p.weapon else 0.0
		los[h.owner_peer] = [h.global_position, h._yaw, h._pitch, h.kills, swing]
	if not los.is_empty():
		out["los"] = los
	var rc := {}
	for n in RcXdSpawn.cars():
		var c := n as RcXd
		if c == null or c._ended or c._tilt_node == null:
			continue
		# Where the driver looks is known to the driver and the server; elsewhere the car's nose has to do.
		var look := Vector2(c._wish if c.authority_sim or c.predict else c.rotation.y, c._pitch)
		rc[c.net_id] = [c.global_position, c.rotation.y, c.owner_peer, c.owner_team,
			c._tilt_node.quaternion, c._tilt_node.position.y, look.x, look.y]
	if not rc.is_empty():
		out["rc"] = rc
	KillcamFx.record(tree, out)
	return out


# --- Reading a clip ---

static func slot(frame: Array, kind: String) -> Dictionary:
	if frame.size() <= SLOT or typeof(frame[SLOT]) != TYPE_DICTIONARY:
		return {}
	var d: Variant = (frame[SLOT] as Dictionary).get(kind)
	return d if d is Dictionary else {}


## Recorded after the kill that ended the round, when every streak was called off.
static func locked(frame: Array) -> bool:
	return frame.size() > SLOT and frame[SLOT] is Dictionary and bool((frame[SLOT] as Dictionary).get("lock", false))


## What `killer` is flying or driving in this frame: [key, sample], [] when they are in their own body.
static func remote(frame: Array, killer: int) -> Array:
	var los: Variant = slot(frame, "los").get(killer)
	if los != null:
		return ["los", los]
	var rc := slot(frame, "rc")
	for id in rc:
		if int(rc[id][2]) == killer:
			return ["rc%d" % int(id), rc[id]]
	return []


## The director's question: how fast (m/s) are the killer's hands or car going in frame `i`?
static func speed(frames: Array, i: int, killer: int) -> float:
	if i <= 0 or i >= frames.size():
		return 0.0
	var a := remote(frames[i - 1], killer)
	var b := remote(frames[i], killer)
	var dt := float(frames[i][0]) - float(frames[i - 1][0])
	if a.is_empty() or b.is_empty() or a[0] != b[0] or dt <= 0.0001:
		return 0.0
	return minf((a[1][0] as Vector3).distance_to(b[1][0]) / dt, SPEED_JUMP)


## The name of the streak that made this kill, "" for any other kill.
static func kill_name(clip: Dictionary, info: Dictionary) -> String:
	var w := StringName(str(info.get("w", "")))
	if StreakDefs.has(w):
		return StreakDefs.name_of(w)
	if w == &"melee": # LOS bashes with the melee: were the killer's hands out?
		for f in clip.frames:
			if absf(float(f[0]) - float(clip.t_kill)) <= KILL_GAP and slot(f, "los").has(int(info.get("k", 0))):
				return StreakDefs.name_of(&"los")
	return ""


# --- Playback ---

func _init(k: Killcam, killer: int) -> void:
	_killer = killer
	_body_cam = k._cam
	_read_bashes(k._clip.frames)
	_read_runs(k)
	_blast = KillcamFx.blast(k._clip, killer)
	var bomb := KillcamFx.bomb_run(k, killer)
	if not bomb.is_empty():
		_runs.append(bomb)
	_stage = Node3D.new()
	_stage.name = "KillcamStreaks"
	k.get_tree().current_scene.add_child(_stage)
	_fx = KillcamFx.new(k, killer, _stage)
	if _runs.is_empty():
		return
	_cam = Camera3D.new()
	_cam.near = 0.03
	_stage.add_child(_cam)
	_whoosh = AudioStreamPlayer.new()
	_whoosh.stream = LosHands.WHOOSH
	_whoosh.bus = "SFX"
	_whoosh.volume_db = -2.0
	_stage.add_child(_whoosh)


func free_all() -> void:
	if is_instance_valid(_stage):
		_stage.queue_free()
	_run = {}


## A bash that lands is a kill, so the count tells when, also on a machine that heard no swing.
func _read_bashes(frames: Array) -> void:
	var had := {}
	for f in frames:
		var los := slot(f, "los")
		for id in los:
			if int(los[id][3]) > int(had.get(id, los[id][3])):
				(_bashes.get_or_add(id, []) as Array).append(float(f[0]))
			had[id] = int(los[id][3])


func _read_runs(k: Killcam) -> void:
	var frames: Array = k._clip.frames
	var now := {}
	for i in frames.size():
		var r := remote(frames[i], _killer)
		if not now.is_empty() and (r.is_empty() or r[0] != now.key):
			_close_run(k, now, i)
			now = {}
		if r.is_empty():
			continue
		if now.is_empty():
			now = {"key": r[0], "t0": float(frames[i][0]), "till": INF, "kill": false}
			_runs.append(now)
		now["t1"] = float(frames[i][0])
		now["last"] = r[1]


## How long the camera stays when the hands or the car are gone from frame `cut` on. At the kill it holds
## the last view: through the slow motion for LOS, then the body clicks to the hands; to the end for the
## car. The kill that ends a round also calls off every streak, so this is where such a clip ends.
func _close_run(k: Killcam, run: Dictionary, cut: int) -> void:
	var frames: Array = k._clip.frames
	var t_kill := float(k._clip.t_kill)
	var w := str(k._clip.info.get("w", ""))
	var los: bool = run.key == "los"
	var at_kill := absf(t_kill - float(run.t1)) <= KILL_GAP
	run["kill"] = at_kill and w == ("melee" if los else "rcxd")
	run["till"] = float(run.t1)
	if los:
		var after: Variant = (frames[cut][1] as Dictionary).get(_killer)
		var dead: bool = after == null or not bool(after[5])
		if run.kill:
			(_bashes.get_or_add(_killer, []) as Array).append(t_kill)
			run["reach"] = _reach(k, run)
			run["till"] = maxf(float(run.t1), t_kill) + Killcam.SLOW_TO if _body_came(frames, cut, run) else INF
		elif dead:
			run["till"] = INF
	elif run.kill:
		run["till"] = INF
	elif _blew_up(k._clip.events, run):
		run["till"] = float(run.t1) + RcXd.VIEW_HOLD


func _body_came(frames: Array, cut: int, run: Dictionary) -> bool:
	for i in range(cut, frames.size()):
		if float(frames[i][0]) > float(run.t1) + KILL_GAP:
			break
		var s: Variant = (frames[i][1] as Dictionary).get(_killer)
		if s != null and bool(s[5]) and (s[0] as Vector3).distance_to(run.last[0]) <= CLICK_M:
			return true
	return false


## The last bash pulls the hands to where they hit, but the round is over before a snapshot sees that:
## the same way is made up here, along the line to the victim.
func _reach(k: Killcam, run: Dictionary) -> Vector3:
	var victim := int(k._clip.info.get("v", 0))
	var at := Vector3.INF
	for f in k._clip.frames:
		if float(f[0]) > float(k._clip.t_kill) + 0.05:
			break
		var s: Variant = (f[1] as Dictionary).get(victim)
		if s != null and bool(s[5]):
			at = s[0]
	if not at.is_finite():
		return Vector3.ZERO
	var to := at + Vector3.UP - (run.last[0] as Vector3)
	return to.limit_length(clampf(to.length() - Melee.RANGE, 0.0, LosHands.LUNGE_M))


func _blew_up(events: Array, run: Dictionary) -> bool:
	for e in events:
		if e[1] == "boom" and absf(float(e[0]) - float(run.t1)) <= BLAST_GAP and (e[2] as Vector3).distance_to(run.last[0]) <= BLAST_M:
			return true
	return false


## Between snapshots `a` and `b` (weight `w`), at clip time `t`. After the ghosts were posed.
func apply(k: Killcam, a: Array, b: Array, w: float, t: float) -> void:
	_pick_run(t)
	_pose_hands(k, slot(a, "los"), slot(b, "los"), w, t)
	_pose_cars(k, slot(a, "rc"), slot(b, "rc"), w)
	_fx.apply(k, a, b, w, t, _run.is_empty())
	if _run.is_empty():
		if leaves_body() and k._ghosts.has(_killer):
			(k._ghosts[_killer].body as Node3D).visible = false # first person again
		return
	_aim(t, _mix(remote(a, _killer), remote(b, _killer), w))
	k._scope = false
	var g: Dictionary = k._ghosts.get(_killer, {})
	if g.is_empty():
		return
	var to_body := (g.root as Node3D).global_position + Vector3.UP - _cam.global_position
	(g.body as Node3D).visible = Vector2(to_body.x, to_body.z).length() > BODY_NEAR or absf(to_body.y) > 1.5
	if _run.key == "los" and is_instance_valid(g.model):
		(g.model as Node3D).visible = false # the gun is gone while the hands are out, like live


func _pick_run(t: float) -> void:
	var now := {}
	for r in _runs:
		if t >= float(r.t0) and t <= float(r.till):
			now = r
	if now == _run:
		_started = true
		return
	var was := _run
	_run = now
	if now.is_empty():
		if is_instance_valid(_body_cam):
			_body_cam.current = true
	else:
		_cam.current = true
		_cam.fov = RcXdView.FOV if str(now.key).begins_with("rc") else Game.fov
	if _started and was.get("key", now.get("key")) == "los": # out of the body, or back in it
		_whoosh.pitch_scale = 1.15 if was.is_empty() else 0.7
		_whoosh.play()
	_started = true


## The sample between two frames of the same hands or car; one of them when the other has none.
func _mix(ra: Array, rb: Array, w: float) -> Array:
	var on_a: bool = not ra.is_empty() and ra[0] == _run.key
	var on_b: bool = not rb.is_empty() and rb[0] == _run.key
	if on_a and on_b:
		return _blend(ra[1], rb[1], w)
	return ra[1] if on_a else (rb[1] if on_b else _run.last)


static func _blend(a: Array, b: Array, w: float) -> Array:
	var s: Array = (b if w >= 0.5 else a).duplicate()
	if (a[0] as Vector3).distance_to(b[0]) >= Killcam.SNAP_JUMP:
		return s
	s[0] = (a[0] as Vector3).lerp(b[0], w)
	s[1] = lerp_angle(float(a[1]), float(b[1]), w)
	if s.size() > 6: # a car
		s[4] = (a[4] as Quaternion).slerp(b[4], w)
		s[5] = lerpf(float(a[5]), float(b[5]), w)
		s[6] = lerp_angle(float(a[6]), float(b[6]), w)
		s[7] = lerpf(float(a[7]), float(b[7]), w)
	else:
		s[2] = lerpf(float(a[2]), float(b[2]), w)
		s[4] = lerpf(float(a[4]), float(b[4]), w)
	return s


func _aim(t: float, s: Array) -> void:
	if _run.has("view"):
		_cam.global_transform = _run.view # beside the bomb
	elif _run.key == "los":
		_cam.global_position = _hand_pos(t, s)
		_cam.rotation = Vector3(float(s[2]), float(s[1]), 0.0)
	else:
		var turn := Basis(Vector3.UP, float(s[6]))
		_cam.global_position = (s[0] as Vector3) + turn * RcXdView.OFFSET
		_cam.rotation = Vector3(float(s[7]), float(s[6]), 0.0)


## The killer's hands: where they were, plus the last reach to the victim.
func _hand_pos(t: float, s: Array) -> Vector3:
	var at: Vector3 = s[0]
	if _run.has("reach") and t > float(_run.t1):
		at += (_run.reach as Vector3) * clampf((t - float(_run.t1)) / 0.08, 0.0, 1.0)
	return at


## 0..1: how far the punch is out. From the swing that was seen, or from the hit.
func _bash(peer: int, t: float, seen: float) -> float:
	for hit in _bashes.get(peer, []):
		var x := (t - float(hit) + BASH_LEAD) / Weapon.MELEE_ANIM
		if x > 0.0 and x < 1.0:
			seen = maxf(seen, sin(minf(x / 0.3, 1.0) * PI * 0.5) if x < 0.45 else 1.0 - smoothstep(0.45, 1.0, x))
	return seen


func _pose_hands(k: Killcam, la: Dictionary, lb: Dictionary, w: float, t: float) -> void:
	var now := {}
	for id in (la if w < 0.5 else lb):
		now[id] = _blend(la[id], lb[id], w) if la.has(id) and lb.has(id) else (la if w < 0.5 else lb)[id]
	if _run.get("key") == "los" and not now.has(_killer):
		now[_killer] = _run.last # held while the camera stays
	for id in now:
		if not _hands.has(id):
			var made := Node3D.new()
			LosLook.add_hands(made)
			_stage.add_child(made)
			_hands[id] = made
		var s: Array = now[id]
		var h: Node3D = _hands[id]
		var at := _hand_pos(t, s) if int(id) == _killer and not _run.is_empty() else (s[0] as Vector3)
		var out := Basis.from_euler(Vector3(float(s[2]), float(s[1]), 0.0)) * Vector3.FORWARD
		h.global_position = at + out * BASH_OUT * _bash(int(id), t, float(s[4]))
		h.rotation.y = float(s[1])
	for id in _hands:
		(_hands[id] as Node3D).visible = now.has(id)
	_wear_coconuts(k, now)


## The body the hands left: in its coconut, without its own floating hands.
func _wear_coconuts(k: Killcam, now: Dictionary) -> void:
	for id in now:
		if _nuts.has(id) or not k._ghosts.has(id):
			continue
		_nuts[id] = LosLook.coconut()
		(k._ghosts[id].root as Node3D).add_child(_nuts[id])
	for id in _nuts:
		(_nuts[id] as Node3D).visible = now.has(id)
		var crystal := (k._ghosts[id].body as Node3D).get_node_or_null("Crystal") as CrystalBody
		if crystal and crystal.hands:
			crystal.hands.visible = not now.has(id)


func _pose_cars(k: Killcam, ra: Dictionary, rb: Dictionary, w: float) -> void:
	var near := ra if w < 0.5 else rb
	for id in near:
		var s: Array = _blend(ra[id], rb[id], w) if ra.has(id) and rb.has(id) else near[id]
		if not _cars.has(id):
			_cars[id] = _make_car(int(s[3]), s[0])
		var c: Dictionary = _cars[id]
		var root: Node3D = c.root
		root.global_position = s[0]
		root.rotation.y = float(s[1])
		(c.tilt as Node3D).quaternion = s[4]
		(c.tilt as Node3D).position.y = float(s[5])
	for id in _cars:
		var c: Dictionary = _cars[id]
		(c.root as Node3D).visible = near.has(id)
		_rev(k, c, near.has(id))


func _make_car(team: int, at: Vector3) -> Dictionary:
	var root := Node3D.new()
	_stage.add_child(root)
	var tilt := RcXdBody.make(team)
	root.add_child(tilt)
	var motor := RcXdMotor.make()
	root.add_child(motor)
	return {"root": root, "tilt": tilt, "motor": motor, "at": at, "t": INF}


## The whine follows the speed on the clip's clock, so it drops with the slow motion.
func _rev(k: Killcam, c: Dictionary, on: bool) -> void:
	var motor: AudioStreamPlayer3D = c.motor
	if on != motor.playing:
		motor.playing = on
	var at := (c.root as Node3D).global_position
	var dt := k._pt - float(c.t)
	if on and dt > 0.001:
		var x := clampf(at.distance_to(c.at) / dt / RcXd.SPEED, 0.0, 1.0)
		motor.pitch_scale = lerpf(motor.pitch_scale, lerpf(RcXdMotor.IDLE_PITCH, RcXdMotor.FULL_PITCH, x) * maxf(k._speed_at(k._pt), 0.5), 0.2)
		motor.volume_db = lerpf(RcXdMotor.IDLE_DB, RcXdMotor.FULL_DB, x)
	c["at"] = at
	c["t"] = k._pt


# --- What the rest of the killcam asks ---

## The camera is somewhere else than in the killer's eyes: "" or the run's key (los, rc<id>, grav).
func away() -> String:
	return str(_run.get("key", ""))


## Does the killer leave the body at any point in this clip? Then that ghost needs a pose too.
func leaves_body() -> bool:
	return not _runs.is_empty()


## Where the kill came from, for the way the victim breaks; INF when that is the killer's own body.
func source() -> Vector3:
	if _blast.is_finite():
		return _blast
	if _run.is_empty() or not _run.kill:
		return Vector3.INF
	return _cam.global_position if _run.key == "los" else (_run.last[0] as Vector3)
