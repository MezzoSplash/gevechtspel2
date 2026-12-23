class_name Meteor
extends Node
## Meteor (#619), the 5-kill streak: straight up, a moment to pick a spot, and down on it with a blast.
## One node per rider, on every machine, under the pawn. It moves the body itself along a fixed line
## (start, apex, landing), so nobody's position is taken from the client on the way: the claims are
## dropped until the landing and the usual check goes on from there. All a client sends is its look at
## the strike. The body can be shot the whole time, and dead in the air means no impact.

enum Phase { RISE, AIM, FALL, DOWN } # DOWN: a client's own landing, before the server's word

const HEIGHT := 18.0 # m, less under a roof
const MIN_RISE := 5.0 # m: lower than this there is nothing to aim from, and the charge is kept
const RISE_TIME := 0.45
const AIM_TIME := 1.2
const FALL_TIME := 0.55 # also how long everybody sees the landing spot
const GRACE := 0.4 # s the server waits longer for a remote rider's own strike (a round trip)
const RADIUS := 6.5
const DAMAGE := 200.0 # 100 HP out to about 3.2 m; the RC-XD does 220 over 8 m
const BLAST_Y := 0.5 # m over the floor
const GROUP := "meteor"

var owner_peer := 0
var phase := Phase.RISE
var apex := Vector3.ZERO
var target := Vector3.ZERO
var _home := Vector3.ZERO # the floor under the start
var _from := Vector3.ZERO # where this machine's body was when the phase began
var _t := 0.0 # s in this phase
var _early := Vector2.INF # server: a strike that came in during the rise
var _boomed := false
var _fx: MeteorFx

static var _live: Dictionary = {} # owner_peer -> Meteor


static func for_owner(peer: int) -> Meteor:
	return _live.get(peer, null)


static func riding(p: Player) -> bool:
	var m := for_owner(_peer_of(p))
	return m != null and m.phase != Phase.DOWN


## The player on this machine is up there: no weapons.
static func riding_here() -> bool:
	return not _live.is_empty() and _live.values().any(func(m: Meteor) -> bool:
		return m.phase != Phase.DOWN and (m.get_parent() as Player).is_local())


static func _peer_of(p: Player) -> int:
	return p.peer_id if p.peer_id != 0 else p._owner_peer()


## Match authority. False keeps the charge: a bot, a carrier, no floor below or no room above.
static func launch(p: Player) -> bool:
	if p == null or p.is_dead or p.is_bot or Game.play_locked() or not Game._is_match_authority():
		return false
	var id := _peer_of(p)
	if for_owner(id) != null or carrying(id):
		return false
	var space := p.get_world_3d().direct_space_state
	var home := MeteorAim.floor_under(space, p.global_position + Vector3.UP * 0.5)
	var up := MeteorAim.rise(space, p.global_position, HEIGHT)
	if not home.is_finite() or up < MIN_RISE:
		return false
	var top := p.global_position + Vector3.UP * up
	if Game.is_networked():
		Game.sync_meteor.rpc(id, home, top)
	begin(id, home, top)
	return true


## The flag or the bomb stays on the ground.
static func carrying(peer: int) -> bool:
	for f in Game.flags:
		if int(f.carrier) == peer:
			return true
	return int(Game.defuse.get("bomb", Defuse.NONE)) == Defuse.CARRIED and int(Game.defuse.get("carrier", 0)) == peer


## Every machine: `peer` goes up.
static func begin(peer: int, home: Vector3, top: Vector3) -> void:
	var p := Game.player_for_peer(peer)
	if p == null or p.is_dead or for_owner(peer) != null:
		return
	var m := Meteor.new()
	m.name = "Meteor%d" % peer
	m.owner_peer = peer
	m._home = home
	m.apex = top
	m._from = p.global_position
	m.add_to_group(GROUP)
	p.add_child(m)
	_live[peer] = m
	p._spawn_protect = 0.0
	p._pose_buf.clear()
	p._corr_left = 0.0
	if p.is_local():
		p._grapple.release()
		p._sliding = false
		p._diving = false
		p._mantle.left = 0.0
		p._lunge_left = 0.0
		p._carry_t = 0.0
		p.weapon.visible = false
	if not Game.is_dedicated:
		m._fx = MeteorFx.new()
		m.add_child(m._fx)
		m._fx.launch(p, p.is_local())
		if p.is_local():
			p.camera.add_shake(1.2, 0.0, 3.0)


## Player._physics_process, instead of its own movement. False when this body moves by itself.
static func drive(p: Player, delta: float) -> bool:
	if _live.is_empty() or not riding(p):
		return false
	for_owner(_peer_of(p))._tick(p, delta)
	return true


func _tick(p: Player, delta: float) -> void:
	_t += delta
	match phase:
		Phase.RISE:
			var x := minf(_t / RISE_TIME, 1.0)
			_place(p, _from.lerp(apex, 1.0 - (1.0 - x) * (1.0 - x)))
			if x >= 1.0:
				phase = Phase.AIM
				_t = 0.0
		Phase.AIM:
			_place(p, apex)
			_aim(p)
		Phase.FALL:
			var x := minf(_t / FALL_TIME, 1.0)
			_place(p, _from.lerp(target, x * x))
			if x >= 1.0 and Game._is_match_authority():
				_impact(p)
			elif x >= 1.0 and p.is_local():
				_touch_down(p)


func _place(p: Player, at: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO


func _aim(p: Player) -> void:
	if p.is_local():
		target = _spot(p, p._yaw, p._pitch)
		if _fx:
			_fx.mark(target)
		var fire := Input.is_action_just_pressed("fire") and not Game.chat_open and not Game.pause_open
		if fire or _t >= AIM_TIME:
			if Game._is_match_authority():
				_strike(p, target)
			else:
				Game.meteor_strike.rpc_id(1, p._yaw, p._pitch)
				_fall(p, target)
	elif Game._is_match_authority() and (_early.is_finite() or _t >= AIM_TIME + GRACE):
		var look := _early if _early.is_finite() else Vector2(p.rotation.y, p.head.rotation.x)
		_strike(p, _spot(p, look.x, look.y))


func _spot(p: Player, yaw: float, pitch: float) -> Vector3:
	return MeteorAim.landing(p.get_world_3d().direct_space_state, apex, yaw, pitch, _home)


## Server (meteor_strike): only a rider who has not struck yet.
static func server_strike(peer: int, yaw: float, pitch: float) -> void:
	var m := for_owner(peer)
	if m == null or m.phase > Phase.AIM or Game.play_locked():
		return
	m._early = Vector2(yaw, clampf(pitch, -PI * 0.5, PI * 0.5))


## Authority: the landing is decided, and everybody sees it coming.
func _strike(p: Player, spot: Vector3) -> void:
	if Game.is_networked():
		Game.sync_meteor_strike.rpc(owner_peer, spot)
	_fall(p, spot)


func _fall(p: Player, spot: Vector3) -> void:
	phase = Phase.FALL
	target = spot
	_from = p.global_position
	_t = 0.0
	if _fx:
		_fx.fall(spot)


## Client (sync_meteor_strike). The rider is already on the way down to the same spot, unless the server
## ran out of patience first.
static func on_strike(peer: int, spot: Vector3) -> void:
	var m := for_owner(peer)
	if m == null:
		return
	var p := m.get_parent() as Player
	if m.phase < Phase.FALL:
		m._fall(p, spot)
	elif m.target.distance_to(spot) > 0.1:
		m.target = spot
		if m.phase == Phase.DOWN:
			m._land(p, spot)


## Authority: down. The rider is not hurt or pushed by the own blast.
func _impact(p: Player) -> void:
	_live.erase(owner_peer) # the kills can end the round, which aborts what is still in the air
	_land(p, target)
	if Game.is_networked():
		Game.sync_meteor_end.rpc(owner_peer, target, true)
	_boom(p, target)
	var pos := target + Vector3.UP * BLAST_Y
	StreakBlast.hit(owner_peer, p.team_id, pos, RADIUS, DAMAGE, &"meteor", false)
	Knockback.blast(pos, RADIUS, Knockback.RCXD_POWER, owner_peer, p.team_id, null, false)
	queue_free()


## Client, own pawn: land and run on. What the server gets from here on fits its own copy, which lands
## one trip later, when these poses arrive.
func _touch_down(p: Player) -> void:
	phase = Phase.DOWN
	_land(p, target)
	_boom(p, target)


## Client (sync_meteor_end). `hit` false: called off, back on the ground without a blast.
static func on_end(peer: int, at: Vector3, hit: bool) -> void:
	var m := for_owner(peer)
	if m == null:
		if hit and not Game.is_dedicated:
			Grenade.play_boom(at + Vector3.UP * BLAST_Y, true) # joined halfway
		return
	_live.erase(peer)
	var p := m.get_parent() as Player
	if m.phase != Phase.DOWN or at.distance_to(m.target) > 0.1:
		m._land(p, at)
	if hit:
		m._boom(p, at)
	m.queue_free()


## Off the line and back to normal movement. Poses from the air may still be on their way; they are
## nearer to a point 2 m up the line than to the landing, so PawnNet._before_snap drops them.
func _land(p: Player, at: Vector3) -> void:
	if p.is_local():
		p.weapon.visible = true
	if p.is_dead:
		return # the body stays where it died
	p.apply_snap(at)
	p._snap_from = at + (apex - at).normalized() * 2.0


func _boom(p: Player, at: Vector3) -> void:
	if _boomed or Game.is_dedicated:
		return
	_boomed = true
	Grenade.play_boom(at + Vector3.UP * BLAST_Y, true)
	if p.is_local():
		p.camera.add_shake(2.2, randf_range(-0.6, 0.6), 4.0)


## Dead, gone, or the round is over: no impact.
static func abort_for(peer: int, tell_net := true) -> void:
	var m := for_owner(peer)
	if m == null:
		return
	_live.erase(peer)
	var p := m.get_parent() as Player
	if tell_net and Game.is_networked() and Game.multiplayer.is_server():
		Game.sync_meteor_end.rpc(peer, p.global_position if p.is_dead else m._home, false)
	if m.phase != Phase.DOWN:
		m._land(p, m._home)
	m.queue_free()


static func abort_all() -> void:
	for id in _live.keys():
		abort_for(int(id))


func _exit_tree() -> void:
	if _live.get(owner_peer) == self:
		_live.erase(owner_peer)
