extends Node3D
## #631: the round shadow under a pawn. It lies on the first floor below, shrinks and fades with the
## height, and is gone when the body is hidden or the camera has no clear line to it - so it never
## tells that somebody is behind a wall or up on a roof.

var fail := 0
var cam: Camera3D
var ghost: Node3D
var body: Node3D
var blob: BlobShadow


func _ready() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 60)) # floor, top at 0
	_box(Vector3(20, 4.9, 0), Vector3(8, 0.2, 8)) # a roof, top at 5
	_box(Vector3(-20, 2, 0), Vector3(8, 4, 0.4)) # a wall
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	var tmpl := (load("res://scenes/player.tscn") as PackedScene).instantiate()
	ghost = Node3D.new()
	add_child(ghost)
	body = (tmpl.get_node("BodyMesh") as Node3D).duplicate() as Node3D
	tmpl.free()
	ghost.add_child(body)
	Player.pose_body(body, 0.0) # the way a killcam ghost gets its crystal body
	blob = ghost.get_node_or_null("BlobShadow") as BlobShadow
	_ok(blob != null, "a posed body has a blob shadow")
	if blob == null:
		_done()
		return
	Player.pose_body(body, 0.0)
	_ok(ghost.find_children("BlobShadow*", "", false, false).size() == 1, "and only one")
	_ok(blob.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "it casts no shadow itself")
	_ok(not blob.SHADER.contains("depth_test_disabled"), "it is depth-tested")
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _cases()
	_done()


func _cases() -> void:
	await _at(Vector3.ZERO, Vector3(0, 1.6, 8))
	_ok(blob.visible and absf(blob.global_position.y - BlobShadow.LIFT) < 0.01, "standing: on the floor at the feet")
	var wide := blob.global_basis.x.length()
	var dark := float(blob._mat.get_shader_parameter(&"dark"))
	await _at(Vector3(0, 6, 0), Vector3(0, 1.6, 12))
	_ok(blob.visible and absf(blob.global_position.y - BlobShadow.LIFT) < 0.01, "6 m up: still on the floor")
	_ok(blob.global_basis.x.length() < wide and float(blob._mat.get_shader_parameter(&"dark")) < dark, "6 m up: smaller and lighter")
	await _at(Vector3(0, BlobShadow.DROP + 1.0, 0), Vector3(0, 1.6, 12))
	_ok(not blob.visible, "too high: none")
	await _at(Vector3(20, 7, 0), Vector3(20, 8, 12))
	_ok(blob.visible and absf(blob.global_position.y - 5.0 - BlobShadow.LIFT) < 0.01, "above a roof: on the roof, not through it")
	await _at(Vector3(20, 5, 0), Vector3(20, 1.6, 6))
	_ok(not blob.visible, "on the roof, camera in the street below: none")
	await _at(Vector3(-20, 0, -2), Vector3(-20, 1.6, 6))
	_ok(not blob.visible, "behind a wall: none")
	await _at(Vector3(-20, 1.8, -2), Vector3(-20, 1.6, 12))
	_ok(not blob.visible, "jumping but still behind the wall: none")
	await _at(Vector3(-20, 3.2, -2), Vector3(-20, 1.6, 12))
	_ok(blob.visible, "head over the wall: it is there, behind the wall")
	await _at(Vector3(0, 0, 0), Vector3(0, 1.6, BlobShadow.FAR + 5.0))
	_ok(not blob.visible, "far away: none")
	body.visible = false # the killer's ghost, a dead pawn, your own body
	await _at(Vector3.ZERO, Vector3(0, 1.6, 8))
	_ok(not blob.visible, "body hidden: none")
	body.visible = true
	ghost.visible = false # Killcam hides the live world this way
	await _at(Vector3.ZERO, Vector3(0, 1.6, 8))
	_ok(not blob.is_visible_in_tree(), "pawn hidden: none")
	ghost.visible = true


func _at(pos: Vector3, eye: Vector3) -> void:
	ghost.global_position = pos
	cam.look_at_from_position(eye, pos + Vector3.UP)
	await get_tree().physics_frame
	blob._look = 0.0
	blob._process(0.0)


func _box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	b.add_child(shape)
	add_child(b)
	b.global_position = at


func _ok(c: bool, what: String) -> void:
	print("  ok  " if c else "FAIL ", what)
	if not c:
		fail += 1


func _done() -> void:
	print("BLOB SHADOW CHECK: %s" % ("OK" if fail == 0 else "FAIL %d" % fail))
	get_tree().quit(1 if fail > 0 else 0)
