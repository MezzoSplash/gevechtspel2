class_name StreakIcon
extends Control
## #387 tegelraster: the icon on a killstreak tile, drawn in code so it needs no model render and stays
## crisp at any size. One drawing box, one line weight and one accent for all of them, so the tiles read
## as a set — the look is ours, not borrowed art.

const ACCENT := Color(1.0, 0.72, 0.22)
const LINE := Color(0.94, 0.95, 0.98)
const STROKE := 1.8 # base line width in the 64 px box, scaled with the control
const S := 21.0 # half the drawing box: every shape stays inside this

var streak_id: StringName = &""


func _init(id: StringName = &"") -> void:
	streak_id = id
	custom_minimum_size = Vector2(64, 64)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var k := minf(size.x, size.y) / 64.0 # everything below is drawn in a 64 px box
	match streak_id:
		&"uav":
			_draw_uav(c, k)
		&"rcxd":
			_draw_car(c, k)
		&"los":
			_draw_hand(c, k)
		&"overdrive":
			_draw_run(c, k)
		&"shield":
			_draw_shield(c, k)
		&"blackout":
			_draw_blackout(c, k)
		&"meteor":
			_draw_meteor(c, k)
		&"gravity":
			_draw_gravity(c, k)
		_:
			draw_circle(c, S * 0.2 * k, LINE)


## Quadcopter from above: four arms to four rotors, a body in the middle.
func _draw_uav(c: Vector2, k: float) -> void:
	for a in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var rotor: Vector2 = c + a * (S * 0.72) * k
		draw_line(c, rotor, LINE, STROKE * k, true)
		draw_arc(rotor, S * 0.3 * k, 0.0, TAU, 22, LINE, STROKE * k, true)
	draw_rect(Rect2(c - Vector2(S * 0.3, S * 0.24) * k, Vector2(S * 0.6, S * 0.48) * k), LINE, false, STROKE * k)
	draw_circle(c, S * 0.14 * k, ACCENT)


## RC car from the side: hull, cabin, two wheels.
func _draw_car(c: Vector2, k: float) -> void:
	var hull := PackedVector2Array([
		c + Vector2(-S, S * 0.34) * k, c + Vector2(S, S * 0.34) * k,
		c + Vector2(S * 0.82, -S * 0.2) * k, c + Vector2(-S * 0.82, -S * 0.2) * k,
	])
	draw_colored_polygon(hull, Color(LINE.r, LINE.g, LINE.b, 0.16))
	draw_polyline(hull + PackedVector2Array([hull[0]]), LINE, STROKE * k, true)
	draw_rect(Rect2(c + Vector2(-S * 0.42, -S * 0.68) * k, Vector2(S * 0.84, S * 0.48) * k), LINE, false, STROKE * k)
	for w in [Vector2(-S * 0.6, S * 0.5), Vector2(S * 0.6, S * 0.5)]:
		draw_circle(c + w * k, S * 0.28 * k, ACCENT)


## The hand that leaves the body: a palm, four fingers, a thumb — and nothing else. The earlier cluster
## of strokes under it read as a stray "≡" on the tile (#387 review).
func _draw_hand(c: Vector2, k: float) -> void:
	var palm := c + Vector2(0, S * 0.34) * k
	draw_rect(Rect2(palm - Vector2(S * 0.42, S * 0.3) * k, Vector2(S * 0.84, S * 0.7) * k), LINE, false, STROKE * k)
	for i in 4:
		var x := -S * 0.36 + float(i) * (S * 0.24)
		var top := -S * 0.92 + absf(float(i) - 1.5) * S * 0.14
		draw_line(palm + Vector2(x, -S * 0.3) * k, palm + Vector2(x, top) * k, LINE, STROKE * k, true)
	draw_line(palm + Vector2(-S * 0.42, 0) * k, palm + Vector2(-S * 0.8, -S * 0.28) * k, LINE, STROKE * k, true)


## Overdrive: a body in full stride with speed lines behind it. A glowing dot said nothing about what
## the streak does; this reads as "fast" at tile size (#387 review).
func _draw_run(c: Vector2, k: float) -> void:
	var hip := c + Vector2(S * 0.08, S * 0.14) * k
	var head := c + Vector2(S * 0.26, -S * 0.64) * k
	var shoulder := c + Vector2(S * 0.12, -S * 0.26) * k
	draw_circle(head, S * 0.19 * k, LINE)
	draw_line(shoulder, hip, LINE, STROKE * k, true)
	draw_line(hip, c + Vector2(-S * 0.34, S * 0.86) * k, LINE, STROKE * k, true)
	draw_line(hip, c + Vector2(S * 0.6, S * 0.72) * k, LINE, STROKE * k, true)
	draw_line(shoulder, c + Vector2(-S * 0.38, S * 0.04) * k, LINE * Color(1, 1, 1, 0.95), STROKE * k, true)
	draw_line(shoulder, c + Vector2(S * 0.64, -S * 0.12) * k, LINE, STROKE * k, true)
	for i in 3:
		var y := -S * 0.5 + float(i) * S * 0.45
		draw_line(c + Vector2(-S * 0.98, y) * k, c + Vector2(-S * 0.5, y) * k, ACCENT, STROKE * k, true)


## Crystal Shield: a cut stone with its facets, and the crack it will break along.
func _draw_shield(c: Vector2, k: float) -> void:
	var rim := PackedVector2Array([
		c + Vector2(-S * 0.5, -S * 0.86) * k, c + Vector2(S * 0.5, -S * 0.86) * k, c + Vector2(S * 0.84, -S * 0.3) * k,
		c + Vector2(0, S * 0.95) * k, c + Vector2(-S * 0.84, -S * 0.3) * k,
	])
	draw_colored_polygon(rim, Color(LINE.r, LINE.g, LINE.b, 0.16))
	draw_polyline(rim + PackedVector2Array([rim[0]]), LINE, STROKE * k, true)
	draw_line(rim[4], rim[2], LINE, STROKE * k, true)
	draw_polyline(PackedVector2Array([c + Vector2(S * 0.1, -S * 0.3) * k, c + Vector2(-S * 0.14, S * 0.02) * k,
		c + Vector2(S * 0.12, S * 0.22) * k, c + Vector2(0, S * 0.6) * k]), ACCENT, STROKE * k, true)


## Blackout: the minimap's radar ring struck through.
func _draw_blackout(c: Vector2, k: float) -> void:
	draw_arc(c, S * 0.84 * k, 0.0, TAU, 32, LINE, STROKE * k, true)
	draw_arc(c, S * 0.42 * k, 0.0, TAU, 24, LINE * Color(1, 1, 1, 0.6), STROKE * k, true)
	draw_circle(c, S * 0.1 * k, LINE)
	draw_line(c + Vector2(-S * 0.92, S * 0.92) * k, c + Vector2(S * 0.92, -S * 0.92) * k, ACCENT, STROKE * 1.5 * k, true)


## Meteor: a cut stone on its way down, with its tail and the floor it is about to hit.
func _draw_meteor(c: Vector2, k: float) -> void:
	var at := c + Vector2(-S * 0.18, S * 0.22) * k
	var rock := PackedVector2Array()
	for p in [Vector2(-0.46, 0.06), Vector2(-0.2, -0.4), Vector2(0.28, -0.36), Vector2(0.46, 0.08), Vector2(0.1, 0.44), Vector2(-0.3, 0.38)]:
		rock.append(at + p * S * k)
	draw_colored_polygon(rock, Color(LINE.r, LINE.g, LINE.b, 0.16))
	draw_polyline(rock + PackedVector2Array([rock[0]]), LINE, STROKE * k, true)
	draw_polyline(PackedVector2Array([rock[1], at + Vector2(0.06, 0.04) * S * k, rock[4]]), LINE, STROKE * k, true)
	for p in [Vector2(-0.06, -0.98), Vector2(0.42, -0.94), Vector2(0.86, -0.56)]:
		var from: Vector2 = c + p * S * k
		draw_line(from, from + Vector2(-0.28, 0.3) * S * k, ACCENT, STROKE * k, true)
	draw_line(c + Vector2(-S * 0.86, S * 0.92) * k, c + Vector2(S * 0.5, S * 0.92) * k, LINE, STROKE * k, true)


## Gravity Bomb: a cut stone with everything around it on the way in.
func _draw_gravity(c: Vector2, k: float) -> void:
	var gem := PackedVector2Array()
	for i in 6:
		gem.append(c + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * S * 0.34 * k)
	draw_colored_polygon(gem, Color(LINE.r, LINE.g, LINE.b, 0.16))
	draw_polyline(gem + PackedVector2Array([gem[0]]), LINE, STROKE * k, true)
	for i in 4:
		var out := Vector2.from_angle(TAU * i / 4.0 + PI / 4.0)
		var tip := c + out * S * 0.52 * k
		draw_line(c + out * S * 1.05 * k, tip, ACCENT, STROKE * k, true)
		for side in [-0.6, 0.6]:
			draw_line(tip, tip + out.rotated(side) * S * 0.24 * k, ACCENT, STROKE * k, true)
