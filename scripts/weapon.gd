class_name Weapon
extends Node3D
## Hitscan guns. FX are local; damage is server-side.
## `LOADOUT` is the whole armory (killcam and bots index it). `slots` is what this pawn carries:
## a human's class (primary + secondary, keys 1/2), or the full armory for bots.

const HURT_MASK := 1 | 2 | 4
const LOADOUT: Array[WeaponDef] = [
	preload("res://data/weapons/rifle.tres"),
	preload("res://data/weapons/pistol.tres"),
	preload("res://data/weapons/shotgun.tres"),
	preload("res://data/weapons/sniper.tres"),
	preload("res://data/weapons/smg.tres"), # v0.2.18: append only, killcam frames store the index
	preload("res://data/weapons/revolver.tres"),
	preload("res://data/weapons/lmg.tres"), # v0.3.9
	preload("res://data/weapons/slug.tres"),
	preload("res://data/weapons/shank.tres"), # #145: append only, killcam frames store the index
]

@export var def: WeaponDef

## The gun scenes come from WeaponKit (assets/weapons/<id>/, docs/art/wapens.md): loaded once and
## kept, not per pawn (every spawn re-reading the GLBs was ~0.4 s a pawn; ten at match start stalled
## the host long enough for ENet to drop clients). Game warms them at boot like the old preloads did.
static func model_scene(id: StringName) -> PackedScene:
	return WeaponKit.scene(id)


## Throwing knife: in hand for the F throw, and the flying/stuck projectile. The knife kit.
static func knife_scene() -> PackedScene:
	return WeaponKit.scene(&"knife")


@onready var camera: CameraFeel = get_parent() as CameraFeel
@onready var gun_body: MeshInstance3D = $GunBody
@onready var barrel: MeshInstance3D = $Barrel
@onready var mag: MeshInstance3D = $Mag
@onready var muzzle: Marker3D = $Muzzle
@onready var muzzle_flash: MeshInstance3D = $Muzzle/Flash
@onready var muzzle_light: OmniLight3D = $Muzzle/FlashLight
@onready var fire_sfx: AudioStreamPlayer3D = $FireSfx
@onready var far_sfx: AudioStreamPlayer3D = $FarSfx
@onready var hit_sfx: AudioStreamPlayer = $HitSfx
@onready var head_sfx: AudioStreamPlayer = $HeadSfx
@onready var kill_sfx: AudioStreamPlayer = $KillSfx
## #207: two extra layers so a hit has weight and a combo climbs. The same two samples, pitched -
## no new assets until #135 settles licensing.
@onready var thud_sfx: AudioStreamPlayer = $ThudSfx
@onready var tick_sfx: AudioStreamPlayer = $TickSfx
@onready var empty_sfx: AudioStreamPlayer = $EmptySfx
@onready var reload_sfx: AudioStreamPlayer3D = $ReloadSfx

var speed_factor := 0.0
var ammo: int = 30
var _cooldown := 0.0
var _click_left := 0.0 # buffered semi-auto click (see _wants_fire)
var _reload_left := 0.0
var _reload_dip := Vector3.ZERO
## #252: the style's own gun rotation while reloading, and the loose parts it moves. Props are built in
## `_setup_reload_rig`, not in the scene; the left hand is the pawn's own CrystalHands.
var _reload_rot := Vector3.ZERO
var _reload_shells := 1
## #252: a remote pawn's reload, driven by Game.sync_reload: how long it lasts and which style the
## shooter's gun plays, so the body matches without being sent the whole weapon def again.
## The index on the wire is an ARMORY index (`reload_wire_index`), not a slot index: a human's `slots`
## holds only the two guns of their class, so `LOADOUT[slot_index]` is a different gun.
var _remote_reload_t := 0.0
var _remote_reload_time := 0.0
var _remote_reload_style: StringName = &"mag"
var _reload_mag: MeshInstance3D
var _reload_shell: MeshInstance3D
var _reload_cover: MeshInstance3D
var _flash_left := 0.0
var _kick_offset := Vector3.ZERO
## #528: muzzle rise of the gun node per shot (rad), on top of the push back. The model is untouched.
var _kick_pitch := 0.0
## Gun rise per degree of camera kick, so a revolver or slug climbs more than an SMG; a third in ADS.
const VIEW_RISE := 3.0
const VIEW_RISE_ADS := 0.35
const VIEW_RISE_MAX := 0.157 # 9 degrees
var _bob_t := 0.0
var _rest_pos: Vector3
var _view_rest: Vector3
var _hud: Hud
var _weapon_state: Dictionary = {}
var _active_index := 0 # index into `slots`
var slots: Array[WeaponDef] = []
var _view_models: Dictionary = {} # StringName → Node3D
var _ads := false
var _ads_drop := -0.092 # WeaponRoot y while aiming (iron sights), set per gun in _apply_view_for_def
var _ads_sight: Variant = null # the sight point in gun space from the kit (#362), null when it has none
## Held-trigger counter for automatic guns: +1 on every new press (humans) or new burst (bots).
## Only for the SPRAY TRANSFER trick; the server also ends a burst after Style.BURST_GAP.
var burst_seq := 0
var _trigger_held := false
var _melee_left := 0.0 # animation time left
var _melee_cd := 0.0 # local cooldown (the server keeps its own)
var _melee_swing_sfx: AudioStreamPlayer3D
var _melee_hit_sfx: AudioStreamPlayer3D
const CLICK_BUFFER := 0.12
const MELEE_ANIM := 0.36 # seconds: thrust out, hold, pull back
const MELEE_SWING := preload("res://assets/sounds/melee_swing.wav")
const MELEE_HIT := preload("res://assets/sounds/melee_hit.wav")
## Shot volume (#370): FireSfx in player.tscn starts at FIRE_DB; PawnSetup.tick_audio_bus adds the boost
## for every gun that is not the local player's.
const FIRE_DB := -6.0
const OTHER_FIRE_BOOST_DB := 5.0
const ADS_SIGHT_GAP := 0.004 # front sight tip this far under the eye line while aiming
const ADS_SIGHT_Z := 0.34 # m in front of the eye where the sight sits while aiming
const THROW_ANIM := 0.34 # knife in hand: wind up, release, gun comes back
## Per weapon id: +1 on every fresh magazine (reload done, spawn refill). Sent with each shot so the
## server can tell "one magazine" apart for HOSE and SIX SHOOTER.
var mag_seq: Dictionary = {}
## Time.get_ticks_msec() of the last real switch to the held gun (QUICKDRAW). Spawn/class set: no draw.
var drawn_ms := -100000
var _ads_k := 0.0
var _throw_left := 0.0
var _knife_view: Node3D
var _knife_root := Vector3.ZERO
## The weapon scene's own reload and dry sounds, for guns whose kit has none.
var _default_reload_sound: AudioStream
var _default_dry_sound: AudioStream
var _draw_sfx: AudioStreamPlayer3D


func _ready() -> void:
	if def == null:
		def = LOADOUT[0]
	_rest_pos = position
	_view_rest = position
	_default_reload_sound = reload_sfx.stream
	_default_dry_sound = empty_sfx.stream
	muzzle_flash.visible = false
	muzzle_light.visible = false
	WeaponView.hide_blockout(self)
	WeaponView.setup_models(self)
	_setup_reload_rig()
	if slots.is_empty():
		slots = LOADOUT.duplicate()
	_equip_def(def, false)
	_melee_swing_sfx = WeaponMoves.make_player(self, MELEE_SWING, -4.0)
	_melee_hit_sfx = WeaponMoves.make_player(self, MELEE_HIT, -2.0)
	call_deferred("_hook_hit_fx")


func _hook_hit_fx() -> void:
	if _is_local() and not Game.hit_confirmed.is_connected(_on_confirmed_hit):
		Game.hit_confirmed.connect(_on_confirmed_hit)


## Weapon switch is allowed during reload and cancels it (sidearm ready immediately).
func _process(delta: float) -> void:
	var owner_player := owner as Player
	var bot_auth := owner_player != null and owner_player.is_bot and (Game.is_offline or multiplayer.is_server())
	_melee_cd = maxf(_melee_cd - delta, 0.0)
	# #252: a remote pawn's reload runs here too: this weapon only draws it on the body.
	_remote_reload_t = maxf(_remote_reload_t - delta, 0.0)
	if not _is_local():
		WeaponMoves.tick_melee_pose(self, delta, Vector3.ZERO)
	if not _is_local() and not bot_auth:
		return
	# May go below 0: _fire carries the leftover so the rate does not depend on the frame rate.
	_cooldown = maxf(_cooldown - delta, -1.0)
	_click_left = maxf(_click_left - delta, 0.0)
	_flash_left = maxf(_flash_left - delta, 0.0)
	if _flash_left <= 0.0:
		muzzle_flash.visible = false
		muzzle_light.visible = false
	elif def.flash_time > 0.0:
		muzzle_light.light_energy = flash_light_energy(def, _flash_left) # #528: fades instead of a hard cut
	WeaponView.update_ads(self)
	if bot_auth:
		if _reload_left > 0.0:
			_reload_left = maxf(_reload_left - delta, 0.0)
			if _reload_left <= 0.0:
				ammo = def.mag_size
				_new_mag(def.id)
				WeaponSlots.save_state(self)
		return

	var trigger := Input.is_action_pressed("fire")
	if trigger and not _trigger_held:
		burst_seq += 1
	_trigger_held = trigger
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _owner_alive() and not trigger_locked():
		var shank := def != null and def.melee
		if Input.is_action_just_pressed("melee") or (shank and Input.is_action_just_pressed("fire")):
			if shank:
				Game.melee.swing_shank(owner_player)
			else:
				Game.melee.swing(owner_player)
		elif Input.is_action_just_pressed("switch_weapon"):
			WeaponSlots.cycle(self)
		elif Input.is_action_just_pressed("weapon_1"):
			_equip(0)
		elif Input.is_action_just_pressed("weapon_2"):
			_equip(1)
		elif Input.is_action_just_pressed("weapon_3"):
			_equip(2)
		elif Input.is_action_just_pressed("weapon_4"):
			_equip(3)
		elif _reload_left > 0.0 or _melee_left > 0.0 or (def != null and def.melee):
			pass
		elif Input.is_action_just_pressed("reload") and ammo < def.mag_size and def.mag_size > 0:
			_start_reload()
		elif _wants_fire():
			_try_fire()
	if _reload_left > 0.0:
		_reload_left = maxf(_reload_left - delta, 0.0)
		var t := 1.0 - (_reload_left / def.reload_time)
		# Procedural reload (#252): each gun plays its own style (mag, shells, cylinder, bolt) sampled
		# from ReloadAnims on this reload's own progress, so a shotgun and a rifle read differently.
		_apply_reload_pose(t)
		if _reload_left <= 0.0:
			ammo = def.mag_size
			_new_mag(def.id)
			WeaponSlots.save_state(self)
			_reset_reload_pose()
			WeaponView.refresh_hud(self)

	_kick_offset = _kick_offset.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * delta))
	_kick_pitch = lerpf(_kick_pitch, 0.0, 1.0 - exp(-12.0 * delta))
	_bob_t += delta * (8.0 + speed_factor * 6.0)
	var bob := Vector3.ZERO
	if speed_factor > 0.08:
		bob.x = sin(_bob_t) * 0.012 * speed_factor
		bob.y = absf(sin(_bob_t * 2.0)) * 0.01 * speed_factor
	_ads_k = move_toward(_ads_k, 1.0 if (_ads and not def.ads_hides_model) else 0.0, delta / maxf(def.ads_time, 0.01))
	var rest := _view_rest.lerp(WeaponView.ads_pose(self), smoothstep(0.0, 1.0, _ads_k))
	var sway := _tick_sway(delta)
	position = rest + _kick_offset + bob * (1.0 - _ads_k * 0.7) + sway + _reload_dip
	rotation.x = _reload_rot.x + _kick_pitch
	rotation.y = _sway.rot.y + _reload_rot.y
	rotation.z = _sway.rot.z + _reload_rot.z
	WeaponMoves.tick_melee_pose(self, delta, _kick_offset + bob + sway)
	WeaponMoves.tick_throw_pose(self, delta)


# Viewmodel sway: the gun lags behind mouse turns and dips on landing. A spring, visual only:
# the camera and mouse look are untouched. The math and its state live in `scripts/weapon_sway.gd`
# (#317); the names here are the wrappers the callers and `check_sway` already use.
const SWAY_LOOK := WeaponSway.LOOK # m of lag per rad/s of look speed
const SWAY_MAX := WeaponSway.MAX # m, per axis
const SWAY_ROLL := WeaponSway.ROLL # rad of tilt per m of sideways lag
const SWAY_SPRING := WeaponSway.SPRING
const SWAY_DAMP := WeaponSway.DAMP
const SWAY_STEP := WeaponSway.STEP
const LAND_MIN_SPEED := WeaponSway.LAND_MIN_SPEED
const LAND_DIP := WeaponSway.LAND_DIP
const SWAY_ADS := WeaponSway.ADS

var _sway := WeaponSway.new()
var _ui_limiter_done := false


func _tick_sway(delta: float) -> Vector3:
	return _sway.tick(self, delta)


## Same semi-implicit step as before, repeated so no step is longer than SWAY_STEP.
func _integrate_sway(target: Vector3, delta: float) -> void:
	_sway.integrate(target, delta)


func melee_ready() -> bool:
	return _melee_cd <= 0.0


## The melee and knife-throw animations live in `scripts/weapon_moves.gd`, the hit confirm and shot FX
## in `scripts/weapon_fx.gd`, the slots in `scripts/weapon_slots.gd` and the model, ADS and HUD panel in
## `scripts/weapon_view.gd` (#317: pure moves). These wrappers keep the names other scripts and the
## checks use.
func play_melee() -> void:
	WeaponMoves.play_melee(self)


func play_melee_hit() -> void:
	WeaponMoves.play_melee_hit(self)


func play_hit_feedback(killed: bool, headshot: bool) -> void:
	WeaponFx.play_hit(self, killed, headshot)


func _play_hit_fx(killed: bool, headshot: bool) -> void:
	WeaponFx.play_hit(self, killed, headshot)


func _hit_ladder() -> float:
	return WeaponFx.hit_ladder(self)


func play_throw() -> void:
	WeaponMoves.play_throw(self)


func is_throwing() -> bool:
	return _throw_left > 0.0


## Semi-auto (pistol, shotgun, sniper): one shot per click. Holding does nothing more.
## A click just before the gun is ready is kept for CLICK_BUFFER, so fast tapping is not eaten.
func _wants_fire() -> bool:
	if def.automatic:
		return Input.is_action_pressed("fire")
	if Input.is_action_just_pressed("fire"):
		_click_left = CLICK_BUFFER
	if _click_left > 0.0 and _cooldown <= 0.0:
		_click_left = 0.0
		return true
	return false


func _owner_sliding() -> bool:
	var p := owner as Player
	return p != null and p.is_sliding()


func is_ads() -> bool:
	return _ads


## #381: how far this gun is aiming down the sights, 0..1, for other screens and the killcam. A scoped
## gun hides its model while aiming, so its _ads_k never rises: the scope counts as fully aimed.
func ads_amt() -> float:
	if _ads and def != null and def.is_scope():
		return 1.0
	return _ads_k


static func ads_pose_for(fit: Dictionary, rest_pos: Vector3) -> Vector3:
	return WeaponView.ads_pose_for(fit, rest_pos)


## Chat, pause, a freeze, the killcam, the RC-XD and LOS all keep the gun from firing.
## Mouse capture is checked separately: a click that only releases the cursor is not a shot.
func trigger_locked() -> bool:
	return Game.chat_open or Game.pause_open or Game.play_locked() or Game.rc_view or Game.los_view


## Mouse sensitivity factor while aiming: the sniper scope uses the player's ADS setting,
## iron sights just follow the zoom (72/90) so the feel stays the same.
func ads_sens_mult() -> float:
	if def == null or not _ads:
		return 1.0
	if def.is_scope():
		return Game.ads_sens
	return clampf(def.ads_fov / 90.0, 0.2, 1.0)


## Bots: armory index (they carry everything and never switch).
func equip_loadout(index: int) -> void:
	WeaponSlots.equip_def(self, LOADOUT[clampi(index, 0, LOADOUT.size() - 1)], false)


## Slot of the held gun in `slots`.
func active_index() -> int:
	return _active_index


## Armory index of the held gun (killcam frames use it; stable across classes). Never negative, so it
## always indexes `LOADOUT`; a gun outside the armory reports 0 (the rifle).
func armory_index() -> int:
	return maxi(WeaponSlots.armory_index(def), 0)


## #252: the index a reload travels over the wire with. The ARMORY index, and `-1` when the held gun is
## not in `LOADOUT` (a bot's gun, or one added after this build), so the receiver falls back to the gun
## the pawn actually holds instead of playing the rifle's style on it. Keep this the single source for
## the number Game.notify_reload gets sent.
func reload_wire_index() -> int:
	return WeaponSlots.armory_index(def)


func has_weapon(id: StringName) -> bool:
	return WeaponSlots.has_weapon(self, id)


func set_slots(ids: Array) -> void:
	WeaponSlots.set_slots(self, ids)


func equip_remote(id: StringName) -> void:
	WeaponSlots.equip_remote(self, id)


func _equip(index: int, save_current: bool = true) -> void:
	WeaponSlots.equip(self, index, save_current)


func _equip_def(weapon_def: WeaponDef, save_current: bool = true) -> void:
	WeaponSlots.equip_def(self, weapon_def, save_current)


func model_shown() -> bool:
	return WeaponView.model_shown(self)


## Server copy following a client's switch, or the shooter itself: seconds since the held gun was drawn.
func since_draw() -> float:
	return float(Time.get_ticks_msec() - drawn_ms) / 1000.0


func _new_mag(id: StringName) -> void:
	mag_seq[id] = int(mag_seq.get(id, 0)) + 1


func mag_of(id: StringName) -> int:
	return int(mag_seq.get(id, 0))


func _cancel_reload() -> void:
	WeaponSlots.cancel_reload(self)


## #252: the loose parts a reload moves and the poses that drive them live in
## `scripts/weapon_reload_rig.gd` (#317: pure moves, no behaviour change). These wrappers keep the
## names this file and the checks use.
func _setup_reload_rig() -> void:
	WeaponReloadRig.setup(self)


## Samples the gun's reload style at progress `t` and puts the viewmodel and the props there.
func _apply_reload_pose(t: float) -> void:
	WeaponReloadRig.apply_pose(self, t)


## Puts the loose parts where the style wants them and pulls the first-person left hand off the gun
## toward the mag / port / cylinder. A scoped gun hides its model while aiming, so the props hide with
## it; the hands already follow `model_shown()` themselves.
func _place_reload_props(s: Dictionary, own_clip := false) -> void:
	WeaponReloadRig.place_props(self, s, own_clip)


## The pawn's first-person crystal hands, if it has them (a local human with arms enabled).
func view_hands() -> CrystalHands:
	var cam := get_parent()
	if cam == null:
		return null
	return cam.get_node_or_null("ViewHands") as CrystalHands


func _reset_reload_pose() -> void:
	_reload_rot = Vector3.ZERO
	_reload_dip = Vector3.ZERO
	for m in [_reload_mag, _reload_shell, _reload_cover]:
		if m != null:
			(m as MeshInstance3D).visible = false
	var hands := view_hands()
	if hands != null:
		hands.reach[0] = [Vector3.ZERO, 0.0]


func rebuild_view_models() -> void:
	WeaponView.rebuild_models(self)


static func no_shadows(n: Node) -> void:
	WeaponModel.no_shadows(n)


func _apply_view_for_def() -> void:
	WeaponView.apply_for_def(self)


static func fit_model(model: Node3D, id: StringName, rest_pos: Vector3) -> Dictionary:
	return WeaponModel.fit_model(model, id, rest_pos)


static func prepare_muzzle(model: Node) -> void:
	WeaponModel.prepare_muzzle(model)


static func play_model_shot(model: Node3D, playback_speed: float = 1.0, fire_rate: float = 0.0, flash_time: float = 0.045) -> bool:
	return WeaponModel.play_model_shot(model, playback_speed, fire_rate, flash_time)


## The scene of the gun in hand, or null (no model, or a remote pawn's hidden copy is fine too).
func _current_model() -> Node3D:
	if def == null or not _view_models.has(def.id):
		return null
	return _view_models[def.id]


## True when the gun in hand brings its own reload clip (the kit's AnimationPlayer).
func _own_reload() -> bool:
	return WeaponModel.has_clip(_current_model(), &"reload")


## True when the gun's own muzzle flash has a light, so the shared one stays off.
## Muzzle light energy with `left` seconds of the flash to go: full at the shot, down to 0 at the end.
static func flash_light_energy(d: WeaponDef, left: float) -> float:
	if d == null or d.flash_time <= 0.0:
		return 0.0
	return d.flash_energy * clampf(left / d.flash_time, 0.0, 1.0)


func _own_light() -> bool:
	return WeaponModel.has_own_light(_current_model())


func _try_fire() -> void:
	if _cooldown > 0.0 or _reload_left > 0.0:
		return
	if ammo <= 0:
		_start_reload()
		if empty_sfx.stream:
			empty_sfx.play()
		return
	_fire()


func play_fire_sfx() -> bool:
	return WeaponFx.play_fire_sfx(self)


## True while this gun is in its own reload. Remote pawns use the synced timer, not this.
func is_reloading() -> bool:
	return _reload_left > 0.0


func bot_try_fire() -> bool:
	if def != null and def.melee:
		return Game.melee != null and Game.melee.swing_shank(owner as Player)
	if _cooldown > 0.0 or _reload_left > 0.0:
		return false
	if ammo <= 0:
		_start_reload()
		return false
	_fire()
	return true


## Muzzle FX always. Clients ask the server to resolve hits; host/bots fire locally.
func _fire() -> void:
	ammo -= 1
	WeaponSlots.save_state(self)
	# Carry at most one frame of overshoot, so a held trigger fires at the real rate at any fps.
	var frame := maxf(get_process_delta_time(), get_physics_process_delta_time())
	_cooldown = maxf(_cooldown, -frame) + 1.0 / def.fire_rate
	var kick_z := def.view_kick_z
	_kick_offset += Vector3(0.0, 0.0, kick_z)
	_kick_offset.y += randf_range(-0.008, 0.004)
	var rise := deg_to_rad(def.kick_pitch_deg * VIEW_RISE) * lerpf(1.0, VIEW_RISE_ADS, _ads_k)
	_kick_pitch = minf(_kick_pitch + rise, VIEW_RISE_MAX)
	_flash_left = def.flash_time
	var model_flash := play_fire_sfx()
	muzzle_flash.visible = not model_flash
	muzzle_light.visible = not _own_light() # a kit flash with its own light replaces the shared one
	muzzle_light.light_energy = def.flash_energy
	muzzle_light.omni_range = def.flash_range

	var shooter := owner as Player
	Game.killcam.note_fire(shooter.peer_id if shooter else 0, def.id)
	if shooter == null or not shooter.is_bot:
		var yaw_kick := randf_range(-def.kick_yaw_deg, def.kick_yaw_deg)
		camera.add_kick(def.kick_pitch_deg, yaw_kick, def.kick_fov)
		var hud := _hud_node()
		if hud:
			hud.punch_crosshair(_crosshair_punch())
		WeaponView.refresh_hud(self)

	var origin := camera.global_position
	var look_dir := -camera.global_transform.basis.z
	var spread_mult := _spread_multiplier()
	if shooter and shooter.is_bot:
		spread_mult *= def.bot_spread_mult
	# One seed for the tracers here and the hit rays on the server, so they line up.
	var shot_seed := Game.rng().randi() | 1 # #250: the seeded match stream
	var tracer_to := WeaponFx.simulate_pellets(self, origin, look_dir, spread_mult, shot_seed)
	if Game.is_networked() and multiplayer.is_server() and shooter:
		Game.broadcast_shot_fx(muzzle.global_position, tracer_to, shooter.peer_id)

	# NOSCOPE trick; the sniper scope never changes damage or spread (SMG iron sights do, via spread_mult).
	var scoped := is_ads()
	var burst := burst_seq if def.automatic else 0 # SPRAY TRANSFER only
	var mag_id := mag_of(def.id) # HOSE / SIX SHOOTER only
	if Game.is_networked() and not multiplayer.is_server():
		Game.request_weapon_fire.rpc_id(
			1, origin, look_dir, def.id, muzzle.global_position, spread_mult, shot_seed, scoped, burst, mag_id,
			LagComp.view_ms(Game)
		)
	elif shooter:
		var best: Dictionary = Game.fire_weapon_locally(
			shooter, origin, look_dir, def, spread_mult, shot_seed, scoped, burst, mag_id
		)
		if best.get("hit", false) and not shooter.is_bot:
			Game.hit_confirmed.emit(best.killed, best.headshot)
			WeaponFx.play_hit(self, best.killed, best.headshot)

	if ammo <= 0:
		_start_reload()


func _on_confirmed_hit(killed: bool, headshot: bool) -> void:
	if Game.is_offline or multiplayer.is_server():
		return
	WeaponFx.play_hit(self, killed, headshot)


func _spread_multiplier() -> float:
	var p := owner as Player
	if p == null or def.spread_deg <= 0.0:
		return 1.0
	return _current_spread() / def.spread_deg


func _current_spread() -> float:
	var spread := def.spread_deg
	var p := owner as Player
	if p:
		spread *= def.spread_mult_for(p.spread_multiplier(), is_ads())
	return spread


func _crosshair_punch() -> float:
	var p := owner as Player
	if p and p.is_sprinting:
		return 1.6 if def.move_spread_scale >= 1.0 else 1.2
	return def.crosshair_punch


## 0..1 through the current reload, 0 when not reloading: the body's reload pose reads this (#164).
func reload_anim() -> float:
	if _remote_reload_t > 0.0:
		return clampf(1.0 - _remote_reload_t / maxf(_remote_reload_time, 0.01), 0.0, 1.0)
	if _reload_left <= 0.0 or def == null or def.reload_time <= 0.0:
		return 0.0
	return clampf(1.0 - _reload_left / def.reload_time, 0.0, 1.0)


## #252: the style the body should play. A remote pawn plays the style of the gun the shooter reloaded
## (the index from sync_reload), so the body matches even if sync_weapon is still on its way.
func reload_style_now() -> StringName:
	if _remote_reload_t > 0.0:
		return _remote_reload_style
	return def.reload_style if def != null else &"mag"


## #252: someone else started a reload (`Game.sync_reload`). This weapon draws no viewmodel, so it only
## keeps the timer the body reads; `reload_anim` reports the same progress the shooter sees. A time of 0
## means the reload ended early (death, weapon switch, melee, a knife throw): stop instead of playing it
## out.
func play_remote_reload(wire_index: int, reload_time: float) -> void:
	if reload_time <= 0.0:
		_remote_reload_t = 0.0
		return
	_remote_reload_time = maxf(reload_time, 0.01)
	_remote_reload_t = _remote_reload_time
	# An index outside the armory (-1 from a gun this build does not know, or an old peer) falls back to
	# the gun this pawn holds.
	var style := style_for_reload_index(wire_index)
	_remote_reload_style = style if style != &"" else (def.reload_style if def != null else &"mag")


## #252: the armory index a reload arrived with, turned back into a style. "" when the index is not a
## gun this build knows, so the caller can fall back to the gun the pawn is holding.
static func style_for_reload_index(wire_index: int) -> StringName:
	if wire_index < 0 or wire_index >= LOADOUT.size():
		return &""
	return LOADOUT[wire_index].reload_style


## #252: death and anything else that ends a reload without finishing it. Stops the local animation and
## tells the other clients (a time of 0 on `sync_reload`), so their body drops the reload immediately
## instead of playing it out on a corpse or the new gun.
func cancel_reload() -> void:
	_cancel_reload()
	_remote_reload_t = 0.0


func refill() -> void:
	WeaponSlots.refill(self)


## #164 B1: other people's guns sit lower and closer to the chest, so the floating crystal hands hug
## the torso instead of hanging out at eye height. The own viewmodel keeps its place. Visual only.
const THIRD_PERSON_PULL := Vector3(-0.06, -0.12, 0.14)


func third_person_pull() -> Vector3:
	return Vector3.ZERO if _is_local() else THIRD_PERSON_PULL


## Re-place the model (after the pawn learns whether it is local).
func refit_view() -> void:
	if def != null and muzzle != null:
		WeaponView.apply_for_def(self)


func _is_local() -> bool:
	var p := owner as Player
	return p == null or p.is_local()


func _owner_alive() -> bool:
	var p := owner as Player
	return p == null or not p.is_dead


func _start_reload() -> void:
	if _reload_left > 0.0 or ammo == def.mag_size:
		return
	_reload_left = def.reload_time
	# #252: the shells style plays one insert loop per round the tube is missing.
	_reload_shells = maxi(def.mag_size - ammo, 1)
	# #252: tell the other clients, so they play this gun's style on this pawn's body.
	Game.notify_reload(owner as Player, reload_wire_index(), def.reload_time)
	WeaponSlots.save_state(self)
	_play_reload_sfx()
	WeaponModel.play_clip(_current_model(), &"reload", def.reload_time)
	WeaponView.refresh_hud(self)


func _play_reload_sfx() -> void:
	if reload_sfx == null or reload_sfx.stream == null:
		return
	var src_len := reload_sfx.stream.get_length()
	if src_len > 0.05 and def.reload_time > 0.05:
		reload_sfx.pitch_scale = clampf(src_len / def.reload_time, 0.85, 1.75)
	else:
		reload_sfx.pitch_scale = 1.0
	reload_sfx.play()


func _hud_node() -> Hud:
	if _hud == null or not is_instance_valid(_hud):
		_hud = get_tree().get_first_node_in_group("hud") as Hud
	return _hud
