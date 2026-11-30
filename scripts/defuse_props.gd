class_name DefuseProps
extends Node3D
## #161: the Defuse world on every machine. A glowing ring on the floor of each bomb site with its letter
## floating over it (seen through walls, like an objective icon), the bomb - on its carrier's back, on
## the ground where it fell, or planted with a light and a beep that speed up as the fuse runs out -
## and the blast when it goes off. Pure visuals from Game.defuse and Game.defuse_event. Child of Game,
## made by DefuseProps.ensure() like CtfFlags. It also owns the dead player's spectator camera.

const SITE_COLOR := Color(1.0, 0.72, 0.22) # the maps' hazard amber
const BOMB_COLOR := Color(0.18, 0.2, 0.24) # dark smoke crystal
const LETTER_LIFT := 3.4 # m over the site's floor
const LETTER_HIDE := 7.0 # m: closer than this the ring is enough and the letter would fill the screen
const CARRY_OFFSET := Vector3(0, 1.0, 0) # on the carrier's back: up from the origin ...
const CARRY_BACK := 0.28 # ... and behind the chest
const BEEP_SLOW := 1.0 # s between beeps with the whole fuse left
const BEEP_FAST := 0.11 # ... and at the end
const BEEP := preload("res://assets/sounds/combo_ding.wav")

var _sites_for: StringName = &""
var _sites: Array[Node3D] = []
var _bomb: Node3D
var _seam_mat: StandardMaterial3D
var _light: OmniLight3D
var _beep: AudioStreamPlayer3D
var _beep_t := 0.0
var _blink := 0.0
var spectate: DefuseSpectate


## Make the node under Game if Defuse runs and it is missing; drop it otherwise.
static func ensure(g: Node) -> void:
	var n := g.get_node_or_null("DefuseProps")
	if g.is_defuse() and n == null:
		var f := DefuseProps.new()
		f.name = "DefuseProps"
		g.add_child(f)
	elif not g.is_defuse() and n != null:
		n.queue_free()


## Seconds between two beeps of a planted bomb with `fuse_left` of Defuse.FUSE_TIME to go.
static func beep_interval(fuse_left: float) -> float:
	var t := clampf(fuse_left / Defuse.FUSE_TIME, 0.0, 1.0)
	return lerpf(BEEP_FAST, BEEP_SLOW, t * t)


func _ready() -> void:
	_bomb = Node3D.new()
	_bomb.name = "Bomb"
	var body := MeshInstance3D.new()
	body.mesh = CrystalMesh.part(&"bomb")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BOMB_COLOR
	mat.roughness = 0.3
	mat.metallic = 0.25
	body.material_override = mat
	_bomb.add_child(body)
	var seam := MeshInstance3D.new()
	seam.mesh = CrystalMesh.part(&"bomb_seam")
	_seam_mat = CrystalMesh.glow_material(CrystalUi.DANGER)
	seam.material_override = _seam_mat
	_bomb.add_child(seam)
	_light = OmniLight3D.new()
	_light.light_color = CrystalUi.DANGER
	_light.omni_range = 4.0
	_light.light_energy = 0.0
	_light.position = Vector3(0, 0.4, 0)
	_bomb.add_child(_light)
	add_child(_bomb)
	_beep = AudioStreamPlayer3D.new()
	_beep.stream = BEEP
	_beep.bus = "SFX"
	_beep.pitch_scale = 1.9
	_beep.unit_size = 9.0
	_beep.max_distance = 70.0
	_bomb.add_child(_beep)
	spectate = DefuseSpectate.new()
	spectate.name = "Spectate"
	add_child(spectate)
	Game.defuse_event.connect(_on_event)


func _build_sites() -> void:
	for n in _sites:
		n.queue_free()
	_sites.clear()
	_sites_for = Game.map_id
	for s in Maps.bomb_sites(Game.map_id):
		var root := Node3D.new()
		var ring := MeshInstance3D.new()
		var r := float(s.radius)
		ring.mesh = CrystalMesh.ring_mesh(r - 0.16, r, 48)
		ring.material_override = CrystalMesh.glow_material(SITE_COLOR)
		ring.position.y = 0.04
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
		var letter := Label3D.new()
		letter.text = str(s.name)
		letter.font_size = 64
		letter.pixel_size = 0.0011
		letter.fixed_size = true # the same size on screen at any distance, like an objective icon
		letter.visibility_range_begin = LETTER_HIDE
		letter.visibility_range_begin_margin = 2.0
		letter.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		letter.outline_size = 14
		letter.modulate = SITE_COLOR
		letter.outline_modulate = Color(0, 0, 0, 0.75)
		letter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		letter.no_depth_test = true
		letter.position.y = LETTER_LIFT
		root.add_child(letter)
		add_child(root)
		root.global_position = s.pos
		_sites.append(root)


func _process(delta: float) -> void:
	if not Game.is_defuse() or Game.defuse.is_empty():
		visible = false
		return
	visible = true
	if _sites_for != Game.map_id:
		_build_sites()
	_place_bomb(delta)


func _place_bomb(delta: float) -> void:
	var d: Dictionary = Game.defuse
	var state := int(d.bomb)
	_bomb.visible = state == Defuse.CARRIED or state == Defuse.DROPPED or state == Defuse.PLANTED or state == Defuse.DEFUSED
	if not _bomb.visible:
		_light.light_energy = 0.0
		return
	if state == Defuse.CARRIED:
		var c: Player = Game.player_for_peer(int(d.carrier))
		if c == null or (c.is_local() and not Game.killcam_active):
			_bomb.visible = c == null # your own back is behind the camera
			return
		_bomb.global_position = c.global_position + CARRY_OFFSET + c.global_transform.basis.z * CARRY_BACK
		_bomb.rotation = Vector3(0.0, c.rotation.y, 0.0)
	else:
		_bomb.global_position = d.pos
		if state == Defuse.DROPPED:
			_bomb.rotation.y += delta * 1.2
	_tick_light(delta, state, float(d.fuse))


## Planted: the band and the light blink with the beep, faster as the fuse runs out. Defused: dark.
func _tick_light(delta: float, state: int, fuse: float) -> void:
	if state != Defuse.PLANTED:
		_light.light_energy = 0.0
		_seam_mat.emission_energy_multiplier = 0.6 if state != Defuse.DEFUSED else 0.0
		return
	_blink = maxf(_blink - delta * 6.0, 0.0)
	_beep_t -= delta
	if _beep_t <= 0.0:
		_beep_t = beep_interval(fuse)
		_blink = 1.0
		if not Game.is_dedicated:
			_beep.play()
	_light.light_energy = 2.5 * _blink
	_seam_mat.emission_energy_multiplier = 0.4 + 3.0 * _blink


func _on_event(kind: String, _team: int, _peer: int) -> void:
	if Game.is_dedicated:
		return
	var at: Vector3 = Game.defuse.get("pos", Vector3.ZERO)
	match kind:
		"exploded":
			Grenade.play_boom(at + Vector3(0, 0.4, 0), true)
			var scene := get_tree().current_scene
			if scene:
				Grenade.spawn_shock_ring(scene, at + Vector3(0, 0.1, 0), Defuse.BLAST_RADIUS)
				big_blast(scene, at)
		"planted":
			_beep_t = 0.0 # the first beep right away


## The bomb is not a grenade (playtest): a fireball that grows to the lethal radius, a flash that
## lights the whole site and a shake for everyone who is close. Visual only; Defuse.explode does
## the damage.
const BLAST_TIME := 1.1 # s the fireball takes to grow and fade


func big_blast(scene: Node, at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 30.0
	light.omni_range = Defuse.BLAST_RADIUS * 1.6
	light.shadow_enabled = false
	scene.add_child(light)
	light.global_position = at + Vector3(0, 3.0, 0)
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	ball.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.62, 0.22, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.4, 0.08)
	mat.emission_energy_multiplier = 6.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ball.material_override = mat
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(ball)
	ball.global_position = at + Vector3(0, 1.0, 0)
	ball.scale = Vector3.ONE * 0.5
	var tw := ball.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * Defuse.LETHAL_RADIUS, BLAST_TIME * 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_property(mat, "albedo_color:a", 0.0, BLAST_TIME).set_ease(Tween.EASE_IN)
	tw.tween_property(light, "light_energy", 0.0, BLAST_TIME * 1.4).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ball.queue_free)
	tw.chain().tween_callback(light.queue_free)
	var me := Game.player_for_peer(Game.multiplayer.get_unique_id())
	if me and me.is_local() and me.camera:
		var near := clampf(1.0 - me.global_position.distance_to(at) / (Defuse.BLAST_RADIUS * 2.5), 0.0, 1.0)
		if near > 0.0:
			me.camera.add_shake(4.0 * near, randf_range(-2.0, 2.0) * near, 10.0 * near)
