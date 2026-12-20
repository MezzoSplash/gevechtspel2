extends Node
## #528 point 2: a local shot on a pawn throws crystal chips and an ice flash (gold and bigger on the
## head) instead of the orange wall spark, and leaves no wall mark; a shot on a wall still gets the
## spark and the mark. The pool never grows past its size and a flash is gone within its life.
##   godot --headless --path . res://tools/check_hit_chips.tscn   → "HIT CHIPS CHECK OK"
var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _pawn(pos: Vector3, id: int) -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = id
	p.position = pos
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.weapon.set_process(false)
	return p


func _ready() -> void:
	var shooter := _pawn(Vector3(0, 0, 0), 1)
	var target := _pawn(Vector3(0, 0, -6), 2)
	target.rotation.y = PI
	target.team_id = 1 # a teammate is left out of the ray (Combat.shot_exclude)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 4, 0.5)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(6, 1.5, -6)
	add_child(wall)
	for i in 4:
		await get_tree().physics_frame
	var chips := Game.hit_chips
	_ok(chips != null and chips.is_inside_tree(), "Game.hit_chips lives under Game")
	var w := shooter.weapon
	var eye := Vector3(0, 1.3, 0)
	var marks_before := Game.impacts._live
	var sparks_before := _sparks()
	# Body: straight at the target's chest.
	WeaponFx.simulate_pellets(w, eye, (target.global_position + Vector3(0, 1.1, 0) - eye), 0.0, 7)
	var burst := chips._next - 1
	_ok(burst >= 0 and chips.flash_visible(burst), "a body hit shows the ice flash")
	_ok(burst >= 0 and chips._chips[burst].emitting, "a body hit throws crystal chips")
	_ok(burst >= 0 and chips._flash_mats[burst].albedo_color.is_equal_approx(CrystalStyle.ICE), "a body flash is ice")
	_ok(Game.impacts._live == marks_before, "a body hit leaves no wall mark")
	_ok(_sparks() == sparks_before, "a body hit has no orange wall spark")
	# Head: gold and bigger.
	var head := PawnVitals.point_hits_head(target, target.global_position + Vector3(0, target.HEAD_STAND_Y, 0))
	chips.add(target.global_position + Vector3(0, target.HEAD_STAND_Y, 0), Vector3.BACK, target)
	var hb := chips._next - 1
	_ok(head and chips._flash_mats[hb].albedo_color.is_equal_approx(HitChips.HEAD_FLASH), "a head hit flashes gold")
	_ok(chips._flashes[hb].scale.x > HitChips.FLASH_SIZE * 1.2, "a head flash is bigger than a body flash")
	# Wall: the old spark and a mark.
	WeaponFx.simulate_pellets(w, eye, (wall.global_position - eye), 0.0, 7)
	_ok(Game.impacts._live == marks_before + 1, "a wall hit still leaves a mark")
	_ok(_sparks() == sparks_before + 1, "a wall hit still shows the spark")
	# The flash goes out.
	for i in 10:
		chips._process(1.0 / 60.0)
	_ok(not chips.flash_visible(hb), "the flash is gone after %.2f s" % HitChips.FLASH_LIFE)
	# Heavy fire reuses the pool.
	for i in 60:
		chips.add(target.global_position + Vector3(0, 1, 0), Vector3.BACK, target)
	_ok(chips.get_child_count() == HitChips.BURSTS * 2, "the pool stays at %d bursts" % HitChips.BURSTS)
	print("HIT CHIPS CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)


## The wall spark is an orange sphere straight under /root.
func _sparks() -> int:
	var n := 0
	for c in get_tree().root.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is SphereMesh:
			n += 1
	return n
