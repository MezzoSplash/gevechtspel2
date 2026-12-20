class_name WeaponFx
extends RefCounted
## #317: what a shot looks and sounds like on this screen — the fire sound and muzzle burst, the
## tracers and sparks of the FX rays, and the hit confirm (#207). Split out of `scripts/weapon.gd` as a
## pure move: the bodies are the old Weapon methods with the weapon passed in, the state stays on the
## weapon. Damage is never decided here; the server resolves hits (`Game.fire_weapon_locally`).


## Sound, and the viewmodel muzzle burst when this gun has one.
## True means the shared quad would double the SMG flash, so the caller leaves that quad off.
static func play_fire_sfx(w: Weapon) -> bool:
	var model_flash := false
	mark_shot(w)
	if w.def != null and w.def.id != &"revolver" and w.def.id != &"knife":
		PhysFx.eject(w, w.def.id, w.muzzle.position)
	if w.def != null and w._view_models.has(w.def.id):
		model_flash = Weapon.play_model_shot(w._view_models[w.def.id], 1.0, w.def.fire_rate, w.def.flash_time)
	if w.fire_sfx != null and w.def != null:
		w.fire_sfx.stream = WeaponKit.fire_sound(w.def) # a kit with several shots picks one per shot
	if w.fire_sfx == null or w.fire_sfx.stream == null:
		return model_flash
	# Small random pitch so a held trigger does not sound like one looped sample.
	w.fire_sfx.pitch_scale = randf_range(0.95, 1.05)
	w.fire_sfx.play()
	# #370: the far layer plays with every shot and carries further; the close shot masks it up close.
	# Not on your own gun: the muffled layer sat on top of your own shot, right at the camera.
	if w.far_sfx != null and w.far_sfx.stream != null and not w._is_local():
		w.far_sfx.pitch_scale = w.fire_sfx.pitch_scale
		w.far_sfx.play()
	return model_flash


## Every machine plays this for every shot it sees, so the minimap can flash the shooter and bots can
## hear them. Goes through `Player.mark_shot` so the server has one entry point for it too.
static func mark_shot(w: Weapon) -> void:
	var n: Node = w.get_parent()
	while n and not (n is Player):
		n = n.get_parent()
	if n:
		(n as Player).mark_shot()


## Same rays as Game._resolve_weapon_fire (same seed, spread, and excludes), but only FX.
static func simulate_pellets(w: Weapon, origin: Vector3, look_dir: Vector3, spread_mult: float, shot_seed: int) -> Vector3:
	var def := w.def
	look_dir = look_dir.normalized()
	var spread := def.spread_deg * spread_mult
	var space := w.camera.get_world_3d().direct_space_state
	var shooter := w.owner as Player
	var tracer_end := origin + look_dir * def.range_m
	var rng := RandomNumberGenerator.new()
	rng.seed = shot_seed
	for i in def.pellet_count:
		var dir := Game.spread_dir(look_dir, spread, rng)
		var to := origin + dir * def.range_m
		var query := PhysicsRayQueryParameters3D.create(origin, to)
		query.collision_mask = Weapon.HURT_MASK
		if shooter:
			query.exclude = Game.shot_exclude(shooter)
		var hit := space.intersect_ray(query)
		var end: Vector3 = to
		if hit:
			end = hit.position
			if hit.collider is Player:
				Game.hit_chips.add(hit.position, hit.normal, hit.collider as Player)
			else: # mark, debris and sound per surface (#528 point 3)
				Game.impacts.add(hit.position, hit.normal, hit.collider)
		spawn_tracer(w, w.muzzle.global_position, end)
		if i == 0:
			tracer_end = end
	return tracer_end


## Headshot tick plays on a kill too, under the kill sting.
## #207: body and headshot have to be distinguishable blind, a kill has to feel heavier than a hit,
## and the fifth hit of a combo has to sound like the fifth hit. The pitch ladder is the combo meter's
## own (PITCH_STEP per MULT_STEP), so the bar climbing and the sound climbing are one thing.
static func play_hit(w: Weapon, killed: bool, headshot: bool) -> void:
	if not w._ui_limiter_done:
		w._ui_limiter_done = true
		ensure_ui_limiter()
	var ladder := hit_ladder(w)
	if headshot and w.head_sfx.stream:
		# Sharp and high: the head sample pushed up, a short transient above it, and only a light thump
		# underneath so it still has weight.
		w.head_sfx.pitch_scale = minf(ladder * 1.35, 2.2)
		w.head_sfx.play()
		layer(w.tick_sfx, minf(ladder * 1.9, 2.8), -9.0)
		layer(w.thud_sfx, 0.7, -12.0)
	elif not headshot and w.hit_sfx.stream:
		# Low and round: the body sample with a small random offset (the same shot twice must not be the
		# same sample) over a pitched-down thump.
		w.hit_sfx.pitch_scale = minf(ladder * randf_range(0.94, 1.06), 2.0)
		w.hit_sfx.play()
		layer(w.thud_sfx, 0.58, -10.0)
	# The top of the ladder gets its own tick (#239): the combo meter has a "special" for the last
	# multiplier step, and the hit confirm should reach the same peak before it falls back.
	# Gate on the multiplier, not on the pitch: the ladder reaches 1.24 at MULT_MAX, so a PITCH_MAX
	# threshold would never fire.
	if combo_mult(w) >= Combo.MULT_MAX - 0.001:
		layer(w.tick_sfx, 2.35, -11.0)
	if killed:
		if w.kill_sfx.stream:
			w.kill_sfx.pitch_scale = minf(ladder, 1.3)
			w.kill_sfx.play()
		# Four or five layers at once (hit, thud, tick, sting, top tick): pull the thump back on a kill
		# so the mix does not close up. The limiter below is the second half of that guard.
		if w.thud_sfx:
			w.thud_sfx.volume_db = -15.0
		Game.hitstop()


## This shooter's combo multiplier: 1.0 when there is no combo.
static func combo_mult(w: Weapon) -> float:
	var p := w.owner as Player
	if p == null:
		return Combo.MULT_START
	return float(Game.combo_of(p.peer_id).get("mult", Combo.MULT_START))


## The combo meter's ladder: 1.0 flat, up to ComboMeter.PITCH_MAX.
static func hit_ladder(w: Weapon) -> float:
	var mult := combo_mult(w)
	return minf(1.0 + ComboMeter.PITCH_STEP * (mult - Combo.MULT_START) / Combo.MULT_STEP, ComboMeter.PITCH_MAX)


## A limiter on the UI bus, added once: a kill plays up to five layers at the same instant and the
## acceptance for #207 is "heavier, without the mix closing up".
static func ensure_ui_limiter() -> void:
	var idx := AudioServer.get_bus_index(&"UI")
	if idx < 0:
		return
	for i in AudioServer.get_bus_effect_count(idx):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectLimiter:
			return
	var lim := AudioEffectLimiter.new()
	lim.ceiling_db = -1.0
	lim.threshold_db = -1.0
	lim.soft_clip_db = 2.0
	lim.soft_clip_ratio = 4.0
	AudioServer.add_bus_effect(idx, lim)


static func layer(player: AudioStreamPlayer, pitch: float, db: float) -> void:
	if player == null or player.stream == null:
		return
	player.pitch_scale = pitch
	player.volume_db = db
	player.play()


static func spawn_tracer(w: Weapon, from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var def := w.def
	var shooter := w.owner as Player
	Game.killcam.note_tracer(shooter.peer_id if shooter else 0, from, to, def.id)
	make_tracer(w.get_tree().root, from, to, def)
	Game.near_miss.on_shot(from, to, shooter) # a bot's round past your head (#528 point 6)


## One tracer, the same for own shots, other players' shots and the killcam (#528 point 4): colour,
## glow, width and life come from the gun's WeaponDef, and it thins to TRACER_END of its width before
## it goes. `life` > 0 overrides the gun's (the killcam plays at its own speed). No def: rifle look.
const TRACER_END := 0.2

static func make_tracer(parent: Node, from: Vector3, to: Vector3, def: WeaponDef, life := -1.0) -> MeshInstance3D:
	var length := from.distance_to(to)
	var width := def.tracer_width if def else 0.022
	if length < 0.05 or width <= 0.0:
		return null
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, width, length)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = def.tracer_color if def else Color(1.0, 0.82, 0.28)
	mat.emission = def.tracer_glow if def else Color(1.0, 0.7, 0.15)
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 3.0
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh_inst)
	mesh_inst.global_position = (from + to) * 0.5
	mesh_inst.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.FORWARD)
	if life <= 0.0:
		life = def.tracer_life if def else 0.055
	var tw := mesh_inst.create_tween()
	tw.tween_property(mesh_inst, "scale", Vector3(TRACER_END, TRACER_END, 1.0), life).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(mesh_inst.queue_free)
	return mesh_inst

