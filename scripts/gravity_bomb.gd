class_name GravityBomb
extends Node3D
## Gravity Bomb (#620): the streak key throws it where you look. On the first floor it touches it pulls
## enemies in for PULL_TIME and then goes off. The server flies the real one; a client flies a copy from
## the same throw and hears where it lands and when it ends.
## The pull is a small extra step on top of the pawn's own movement, taken by the machine that moves the
## pawn. It never touches the velocity, so running, a dive or the grapple count in full against it.

enum Phase { FLY, PULL, DONE }

const PULL_R := 7.0
const PULL_TIME := 2.0
const PULL_EDGE := 5.0 # m/s at the edge: walking out (7.6) works there
const PULL_CORE := 15.0 # m/s in the middle: more than a sprint (11.4) within about 2.5 m
const PULL_STOP := 0.5 # m: no further in than this
const RAMP := 0.25 # s until it pulls at full strength
const RADIUS := 6.5
const DAMAGE := 190.0 # the RC-XD does 220 over 8 m
const POWER := 9.0
const BLAST_Y := 0.6 # m above the floor
const BODY_R := 0.2
const BOUNCE := 0.4
const FLOOR_Y := 0.6 # a floor, not a wall or a surf ramp
const FLY_MAX := 6.0 # s: still no floor, then it is gone
const ROOM_MS := 600 # ms a pulled player's claims keep their extra room after the last pull: the trip over the net
const ROOM_SLACK := 1.5 # m past the edge that still counts for that room

static var _live := {} # id -> GravityBomb
static var _seq := 0
static var _room := {} # peer -> [ms until, m/s]

var net_id := 0
var owner_peer := 0
var owner_team := 0
var velocity := Vector3.ZERO
var phase := Phase.FLY
var left := PULL_TIME # s of pulling to go
var _t := 0.0 # s in the air
var _rest := false # a client's copy that is down and waits for the server's word
var _fx: GravityBombFx


## Every bomb out there on this machine.
static func live() -> Array:
	return _live.values()


## Authority. `dir`: where to throw (bots); zero follows the player's look.
static func launch(p: Player, dir := Vector3.ZERO) -> bool:
	if p == null or p.is_dead or Game.play_locked() or not Game._is_match_authority():
		return false
	if dir == Vector3.ZERO:
		dir = Vector3.FORWARD.rotated(Vector3.RIGHT, p.head.rotation.x).rotated(Vector3.UP, p.rotation.y)
	var eye := p.head.global_position
	var from := Throwables.release_point(p, eye, eye + dir * 0.6)
	var id := p.peer_id if p.peer_id != 0 else p._owner_peer()
	_seq += 1
	begin(_seq, id, p.team_id, from, Grenade.initial_velocity(dir))
	if Game.is_networked():
		Game.sync_gravity_spawn.rpc(_seq, id, p.team_id, from, Grenade.initial_velocity(dir))
	return true


## Every machine: it leaves the hand.
static func begin(id: int, by: int, team: int, from: Vector3, vel: Vector3) -> GravityBomb:
	var scene := (Engine.get_main_loop() as SceneTree).current_scene
	if scene == null or _live.has(id):
		return null
	var b := GravityBomb.new()
	b.net_id = id
	b.owner_peer = by
	b.owner_team = team
	b.velocity = vel
	_live[id] = b
	scene.add_child(b)
	b.global_position = from
	if not Game.is_dedicated:
		b._fx = GravityBombFx.new()
		b.add_child(b._fx)
		var p := Game.player_for_peer(by)
		if p:
			p.play_throw_anim()
	return b


func _physics_process(delta: float) -> void:
	var boss := Game._is_match_authority()
	match phase:
		Phase.FLY:
			_t += delta
			if not _rest:
				_fly(delta)
			if phase == Phase.FLY and (_t >= FLY_MAX or global_position.y < Maps.kill_y(Game.map_id)):
				if boss:
					_end(false)
				elif _t > FLY_MAX + 1.0:
					queue_free() # the server's word never came
		Phase.PULL:
			left -= delta
			if left > 0.0:
				_give_room()
			elif boss:
				_end(true)
			elif left < -3.0:
				queue_free()


## In steps along a ray, like the grenade. A wall sends it back, the first floor holds it.
func _fly(delta: float) -> void:
	velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity")) * delta
	var motion := velocity * delta
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + motion + motion.normalized() * BODY_R)
	q.collision_mask = 1
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position += motion
	elif hit.normal.y >= FLOOR_Y:
		global_position = hit.position
		if Game._is_match_authority():
			land(hit.position, PULL_TIME)
			if Game.is_networked():
				Game.sync_gravity_land.rpc(net_id, owner_peer, owner_team, hit.position, PULL_TIME)
		else:
			_rest = true
	else:
		global_position = hit.position + hit.normal * BODY_R
		velocity = velocity.bounce(hit.normal) * BOUNCE


## Every machine: down, and the pull begins.
func land(at: Vector3, seconds: float) -> void:
	global_position = at
	phase = Phase.PULL
	left = seconds
	if _fx:
		_fx.pull(seconds)


## Client (sync_gravity_land). Carries everything, so a late joiner can start from it.
static func on_land(id: int, by: int, team: int, at: Vector3, seconds: float) -> void:
	var b: GravityBomb = _live.get(id)
	if b == null:
		b = begin(id, by, team, at, Vector3.ZERO)
	if b:
		b.land(at, seconds)


## Authority: over. `hit` false: it fell out of the map or was called off.
func _end(hit: bool) -> void:
	_drop() # the kills can end the round, which aborts what is still live
	var pos := global_position + Vector3.UP * BLAST_Y
	if Game.is_networked() and multiplayer.is_server():
		Game.sync_gravity_end.rpc(net_id, global_position, hit)
	if not hit:
		return
	if not Game.is_dedicated:
		Grenade.play_boom(pos, true)
	StreakBlast.hit(owner_peer, owner_team, pos, RADIUS, DAMAGE, &"gravity")
	Knockback.blast(pos, RADIUS, POWER, owner_peer, owner_team)


## Client (sync_gravity_end).
static func on_end(id: int, at: Vector3, hit: bool) -> void:
	var b: GravityBomb = _live.get(id)
	if b:
		b._drop()
	if hit and not Game.is_dedicated:
		Grenade.play_boom(at + Vector3.UP * BLAST_Y, true)


func _drop() -> void:
	phase = Phase.DONE
	_live.erase(net_id)
	queue_free()


## The machine that moves `p`, after its own movement tick: one step toward every bomb that has hold of it.
static func drag(p: Player, delta: float) -> void:
	if _live.is_empty() or p.is_dead or Meteor.riding(p):
		return
	for b: GravityBomb in _live.values():
		var speed := b.pull_at(p.global_position) if b.pulls(p) else 0.0
		if speed <= 0.0 or not StreakBlast.reaches(b.global_position + Vector3.UP * BLAST_Y, p):
			continue
		var to := b.global_position - p.global_position
		to.y = 0.0
		var step := to.normalized() * minf(speed * delta, maxf(to.length() - PULL_STOP, 0.0))
		var col := p.move_and_collide(step)
		if col: # along the wall or up the slope
			p.move_and_collide(col.get_remainder().slide(col.get_normal()))


## An enemy of the thrower. Never the thrower or a teammate.
func pulls(p: Player) -> bool:
	var id := p.peer_id if p.peer_id != 0 else p._owner_peer()
	return phase == Phase.PULL and left > 0.0 and id != owner_peer and (Game.is_ffa() or p.team_id != owner_team)


## m/s at this spot; 0 out of reach.
func pull_at(at: Vector3) -> float:
	var d := at.distance_to(global_position)
	if d >= PULL_R:
		return 0.0
	return lerpf(PULL_CORE, PULL_EDGE, d / PULL_R) * clampf((PULL_TIME - left) / RAMP, 0.0, 1.0)


## A pulled player moves faster than their own legs, so their claims get exactly that much room: only near
## the bomb, only as much as it pulls there, and only until the last pulled step can have arrived.
func _give_room() -> void:
	for p in Game.players():
		if p.is_bot or p.is_dead or not pulls(p):
			continue
		var d := maxf(p.global_position.distance_to(global_position) - ROOM_SLACK, 0.0)
		if d < PULL_R:
			_room[p.peer_id] = [Time.get_ticks_msec() + ROOM_MS, lerpf(PULL_CORE, PULL_EDGE, d / PULL_R)]


## m/s on top of the speed cap the server judges `p` by.
static func claim_extra(p: Player) -> float:
	var r: Array = _room.get(p.peer_id, [])
	if r.is_empty():
		return 0.0
	if Time.get_ticks_msec() < int(r[0]):
		return float(r[1])
	_room.erase(p.peer_id)
	return 0.0


## Server: what is out there now, for a late joiner.
static func send_to(peer_id: int) -> void:
	for b: GravityBomb in _live.values():
		if b.phase == Phase.PULL:
			Game.sync_gravity_land.rpc_id(peer_id, b.net_id, b.owner_peer, b.owner_team, b.global_position, b.left)
		else:
			Game.sync_gravity_spawn.rpc_id(peer_id, b.net_id, b.owner_peer, b.owner_team, b.global_position, b.velocity)


## The thrower left. A death does not stop a bomb that is already out.
static func abort_for(peer: int) -> void:
	for b: GravityBomb in _live.values():
		if b.owner_peer == peer:
			if Game._is_match_authority():
				b._end(false)
			else:
				b._drop()


## Round end, round start, killcam, leaving.
static func abort_all() -> void:
	for b: GravityBomb in _live.values():
		b._drop()
	_room.clear()


func _exit_tree() -> void:
	if _live.get(net_id) == self:
		_live.erase(net_id)
