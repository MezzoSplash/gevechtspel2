class_name CrystalShield
extends Node
## Crystal Shield (#617): 50 armour on top of what you wear, until it is broken or you die. Like
## Overdrive one node per owner on the pawn, on every machine.
##
## `Player.armour` stays the one number damage works with. This node only remembers how much of it is
## the shield (`left`): the outer layer, so every point of armour that goes comes off the shield first.
## Every machine works that out from the armour it already hears about (the hurt events), so only the
## start needs a message (Game.sync_shield; again for a late joiner).
##
## Everyone sees it: a ring of crystal around the body, one shard per SHARD_WORTH, that flies off as the
## shield wears down, and everyone hears it crack and break.

const SHIELD := 50.0
const MAX_ARMOUR := SHIELD + Pickups.ARMOUR
const SHARD_WORTH := 5.0
const SHARDS := int(SHIELD / SHARD_WORTH)
const RADIUS := 0.62
const LOW_Y := 0.62 # m above the feet: the two rows of shards
const HIGH_Y := 1.12
const OWN_DROP := 0.28 # m lower on your own screen: only the tips stand in view
const TURN := 0.7 # rad/s
const TINT := Color(0.66, 0.88, 1.0)
const FLASH := 0.25 # s the ring lights up after a hit
const SFX_UP := preload("res://assets/sounds/shield_up.wav")
const SFX_CRACK := preload("res://assets/sounds/shield_crack.wav")
const SFX_BREAK := preload("res://assets/sounds/shield_break.wav")

var owner_peer := 0
var left := SHIELD
var _ring: Node3D
var _mat: StandardMaterial3D
var _flash := 0.0

static var _live: Dictionary = {} # owner_peer -> CrystalShield


static func for_owner(peer: int) -> CrystalShield:
	return _live.get(peer, null)


## The part of this pawn's armour that is shield; 0 without one.
static func left_of(p: Player) -> float:
	var s := for_owner(p.peer_id)
	return s.left if s else 0.0


## Match authority: puts the shield on `p`, or a worn one back to full. False, and the charge stays,
## while it is still whole.
static func launch(p: Player) -> bool:
	if p == null or p.is_dead or not Game._is_match_authority():
		return false
	var had := left_of(p)
	if had >= SHIELD:
		return false
	_wear_new(p, SHIELD, p.armour - had + SHIELD)
	if Game.is_networked():
		Game.sync_shield.rpc(p.peer_id, SHIELD, p.armour)
	return true


## Client (sync_shield).
static func on_sync(peer: int, left_now: float, armour_now: float) -> void:
	var p := Game.player_for_peer(peer)
	if p != null and not p.is_dead and is_finite(left_now) and is_finite(armour_now):
		_wear_new(p, clampf(left_now, 0.0, SHIELD), armour_now)


static func send_to(g: GameState, peer_id: int, p: Player) -> void:
	if for_owner(p.peer_id) != null:
		g.sync_shield.rpc_id(peer_id, p.peer_id, left_of(p), p.armour)


static func _wear_new(p: Player, left_now: float, armour_now: float) -> void:
	var s := for_owner(p.peer_id)
	if s == null:
		s = CrystalShield.new()
		s.name = "CrystalShield%d" % p.peer_id
		s.owner_peer = p.peer_id
		s.left = 0.0
		p.add_child(s)
		_live[p.peer_id] = s
	var grew := left_now > s.left
	p.set_armour(armour_now)
	s.left = left_now
	s._draw_ring(p)
	if grew:
		s._say(p, SFX_UP, -4.0)


## Every machine, after any change of `p.armour` (Player.set_armour): a drop comes off the shield first.
static func on_armour(p: Player, before: float) -> void:
	var s := for_owner(p.peer_id)
	if s == null or p.armour >= before:
		return
	var shards := s.shards_left()
	s.left = maxf(s.left - (before - p.armour), 0.0)
	if s.left < 0.5: # armour is whole points everywhere else
		s._end(p, true)
		return
	s._flash = FLASH
	if s.shards_left() < shards:
		s._fling(p, s.shards_left())
		s._say(p, SFX_CRACK, -6.0)


## Dying breaks it with the body.
static func break_for(p: Player) -> void:
	var s := for_owner(p.peer_id)
	if s != null:
		s._end(p, true)


## Round start and end, killcam, leaving: gone without a sound, and its share of the armour with it.
static func abort_all() -> void:
	for peer in _live.keys():
		var s := _live[peer] as CrystalShield
		var p := s.get_parent() as Player
		var rest := p.armour - s.left
		s._end(p, false)
		p.set_armour(rest)


func shards_left() -> int:
	return ceili(left / SHARD_WORTH - 0.01)


func _end(p: Player, loud: bool) -> void:
	_live.erase(owner_peer)
	if loud:
		_fling(p, 0)
		_say(p, SFX_BREAK, 0.0)
	_free_ring()
	queue_free()


func _exit_tree() -> void:
	if _live.get(owner_peer) == self:
		_live.erase(owner_peer)
	_free_ring()


## The ring hangs on the pawn (this Node has no transform), so it is not freed with this node.
func _free_ring() -> void:
	if is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null


func _draw_ring(p: Player) -> void:
	if Game.is_dedicated:
		return
	if _ring == null:
		_ring = Node3D.new()
		_ring.name = "CrystalShieldRing"
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(TINT, 0.5)
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.roughness = 0.12
		_mat.metallic = 0.3
		_mat.emission_enabled = true
		_mat.emission = TINT
		_mat.emission_energy_multiplier = 0.5
		for i in SHARDS:
			var m := MeshInstance3D.new()
			m.mesh = CrystalMesh.part(&"shield_shard")
			m.material_override = _mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var a := TAU * i / SHARDS
			var high := i % 2 == 1
			m.position = Vector3(sin(a) * RADIUS, HIGH_Y if high else LOW_Y, cos(a) * RADIUS)
			m.rotation = Vector3(0.12 if high else -0.12, a, 0.16 if i % 4 < 2 else -0.16)
			_ring.add_child(m)
		p.add_child(_ring)
	for i in SHARDS:
		(_ring.get_child(_order(i)) as Node3D).visible = i < shards_left()


## Shard number i to go last: opposite sides in turn, so a worn shield stays a ring with gaps.
static func _order(i: int) -> int:
	return (i * 3) % SHARDS


## The shards from number `keep` on fly off.
func _fling(p: Player, keep: int) -> void:
	if _ring == null or not _ring.is_inside_tree():
		return
	var fx := CrystalShatter.get_fx()
	for i in range(keep, SHARDS):
		var m := _ring.get_child(_order(i)) as MeshInstance3D
		if not m.visible:
			continue
		m.visible = false
		if fx != null and _ring.is_visible_in_tree():
			var out := m.global_position - (p.global_position + Vector3.UP * m.position.y)
			fx.fling(m.mesh, _mat, m.global_transform, p.velocity * 0.6 + out.normalized() * randf_range(1.5, 3.5) + Vector3.UP * randf_range(1.0, 2.5))


func _process(delta: float) -> void:
	if _ring == null:
		return
	_ring.rotation.y += TURN * delta
	var p := get_parent() as Player
	_ring.scale.y = p.head.position.y / Player.STAND_EYE # it ducks along, also out of your own eyes
	_ring.position.y = -OWN_DROP * _ring.scale.y if p.is_local() else 0.0
	_flash = maxf(_flash - delta, 0.0)
	_mat.emission_energy_multiplier = 0.5 + 2.5 * _flash / FLASH


## A sound at the pawn that outlives this node: the last one is the shield breaking.
func _say(p: Player, stream: AudioStream, db: float) -> void:
	if Game.is_dedicated or not p.is_inside_tree():
		return
	var sfx := AudioStreamPlayer3D.new()
	sfx.stream = stream
	sfx.volume_db = db
	sfx.unit_size = 14.0
	sfx.max_distance = 70.0
	sfx.position = Vector3(0.0, 1.0, 0.0)
	sfx.finished.connect(sfx.queue_free)
	p.add_child(sfx)
	sfx.play()
