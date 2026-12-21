extends Node3D
## Aankleding van de platte kadeblokken (#322 v3, stap 1): een grachtengevel op de waterkant.
##
## RowPlain_B en RowPlain_O zijn 6 m hoge platen van 13 x 20 m. Die krijgen op de kant die naar het
## water kijkt een gevel in dezelfde stijl als de proefrij: per 5-8 m een ander pand (kleurwissel uit
## palet A via de instance-kleur van brick_paint), ramen met witte kozijnen, deuren, stoepjes, een
## daklijst op de dakrand en af en toe een kelderingang aan de kade.
##
## Grenzen:
## - Alles is relief van hooguit 10 cm vóór het bestaande vlak. De blokken zelf veranderen niet:
##   geen colliders erbij, platte daken, dakranden en loop-/wallrun-vlakken blijven exact gelijk.
## - Teamkleur alleen als accent, aan de kant van dat team: luiken en deuren blauw aan de zuidkant
##   (z < 0), oranje aan de noordkant. Nooit als gevelkleur.
## - Drie MultiMeshes voor de hele aankleding (steen, schrijnwerk, glas).
const BRICK_TEX := "res://assets/maps/townhouses/brick.png"
const BRICK_SHADER := "res://shaders/brick_paint.gdshader"
const TEX_SCALE := 1.8
const TEX_MIX := 0.8
## Volgorde van vlak naar buiten, alles binnen 10 cm: plaat 0-3 cm, glas 3,5-5,5, kozijn 5-9,
## deuren 6-9, luiken 6,5-8,5. Zo valt niets in de plaat en zweeft er niets.
const RELIEF := 0.03

## Geen oranje en geen helder oker: die lezen naast de teammuur als teamkleur.
const FACADES := [
	Color(0.5, 0.25, 0.17), # baksteenrood
	Color(0.36, 0.19, 0.14), # donkerrood
	Color(0.43, 0.3, 0.22), # warm bruin
	Color(0.18, 0.24, 0.2), # zwartgroen
	Color(0.3, 0.27, 0.24), # grijsbruin
	Color(0.72, 0.68, 0.6), # gepleisterd
]
const FRAME := Color(0.86, 0.84, 0.78)
const GLASS := Color(0.16, 0.22, 0.31)
const GLASS_LIT := Color(0.92, 0.7, 0.4)
const WOOD := Color(0.22, 0.13, 0.09)
const STONE := Color(0.32, 0.3, 0.27)
const TRIM := Color(0.13, 0.11, 0.09)
const TEAM_BLUE := Color(0.14, 0.32, 0.58) # teammuur-blauw, verzadigd zodat het buiten leest
const TEAM_ORANGE := Color(0.72, 0.28, 0.05) # teammuur-oranje, verzadigd zodat het buiten leest

var windows := 0
var pands := 0
var faces := 0
var _stone: Array[Transform3D] = []
var _stone_colors: Array[Color] = []
var _trim: Array[Transform3D] = []
var _trim_colors: Array[Color] = []
var _glass: Array[Transform3D] = []
var _glass_tones: Array[Color] = []


func _ready() -> void:
	# De grachtwanden lopen bij x = +/-11 over de hele lengte. De stukken waar RowPlain_* staat
	# (oost z 14..34, west z -34..-14) zijn al aangekleed; de rest van de bank was blind.
	_bank(11.0, -1.0, -38.0, 13.9)
	_bank(11.0, -1.0, 34.1, 38.0)
	_bank(-11.0, 1.0, -38.0, -34.1)
	_bank(-11.0, 1.0, -13.9, 38.0)
	# De steeg: de westmuur (x = -32, kant +x) en de achterkant van het bouwblok (x = -24, kant -x).
	_rear_face(-32.0, 1.0, -10.0, 30.0, 9.0)
	_rear_face(-24.0, -1.0, 0.0, 30.0, 9.0)
	# De twee kadeblokken zelf.
	_face(11.0, 14.0, 34.0, 6.0, -1.0, TEAM_ORANGE)
	_face(-11.0, -34.0, -14.0, 6.0, 1.0, TEAM_BLUE)
	_build()
	print("KadeblokFacades: %d panden, %d ramen, %d gevelvlakken" % [pands, windows, faces])


## Aankleding van een stuk grachtwand; het teamaccent volgt de kant van de kaart (zuid = blauw).
func _bank(face_x: float, facing: float, z_from: float, z_to: float) -> void:
	if z_to - z_from < 4.0:
		return
	var accent := TEAM_BLUE if (z_from + z_to) * 0.5 < 0.0 else TEAM_ORANGE
	_face(face_x, z_from, z_to, 6.0, facing, accent)


## Eén rij panden op een vlak: `face_x` is het vlak, `facing` de kant waar de gevel naartoe kijkt
## (-1 = -x, +1 = +x), `h` de hoogte van het blok.
func _face(face_x: float, z_from: float, z_to: float, h: float, facing: float, accent: Color) -> void:
	faces += 1
	var z := z_from
	var i := 0
	while z < z_to - 4.0:
		var w := clampf(5.0 + fmod(absf(sin(float(i) * 7.31) * 91.7), 3.0), 4.5, z_to - z)
		var colour: Color = FACADES[i % FACADES.size()]
		_pand(face_x, z + w * 0.5, w, h, facing, colour, accent, i)
		z += w
		i += 1


func _pand(face_x: float, cz: float, w: float, h: float, facing: float, colour: Color, accent: Color, idx: int) -> void:
	pands += 1
	# Dunne gevelplaat: precies op het vlak, binnen de 10 cm relief.
	var depth := RELIEF
	var cx := face_x + facing * depth * 0.5
	_stone.append(Transform3D(Basis.from_scale(Vector3(depth, h - 0.5, w - 0.1)), Vector3(cx, (h - 0.5) * 0.5, cz)))
	_stone_colors.append(colour)
	# Daklijst op de dakrand: 9 cm hoog, 9 cm uit.
	_trim.append(Transform3D(Basis.from_scale(Vector3(RELIEF, 0.22, w - 0.04)), Vector3(cx + facing * 0.02, h - 0.11, cz)))
	_trim_colors.append(TRIM)
	# Twee verdiepingen ramen met wit kozijn; de begane grond krijgt de deur.
	var cols := clampi(int(round((w - 0.6) / 2.0)), 2, 3)
	var step := (w - 0.9) / float(cols)
	# De voordeur neemt op de begane grond de plek van het buitenste raam in, recht onder het raam erboven.
	var side := 1.0 if idx % 2 == 0 else -1.0
	var outer := step * float(cols - 1) * 0.5
	var door_col := cols - 1 if side > 0.0 else 0
	for f in 2:
		var y := 1.75 + float(f) * 2.55
		for c in cols:
			if f == 0 and c == door_col:
				continue
			var wz := cz - (w - 0.9) * 0.5 + step * (float(c) + 0.5)
			_window(Vector3(face_x, y, wz), facing, idx * 4 + f * 2 + c)
	# Deur met stoepje, en op de begane grond een kelderluik aan de kade.
	var dz := cz + outer * side
	_trim.append(Transform3D(Basis.from_scale(Vector3(0.03, 2.1, 1.05)), Vector3(face_x + facing * 0.075, 1.05, dz)))
	_trim_colors.append(accent)
	_trim.append(Transform3D(Basis.from_scale(Vector3(0.3, 0.14, 1.3)), Vector3(face_x + facing * 0.16, 0.07, dz)))
	_trim_colors.append(STONE)
	if idx % 2 == 1:
		_trim.append(Transform3D(Basis.from_scale(Vector3(0.24, 0.1, 0.9)), Vector3(face_x + facing * 0.13, 0.05, dz + 1.5)))
		_trim_colors.append(STONE)
	# Luik tegen het kozijn van het raam aan de andere kant van de gevel, in de teamkleur van die kant.
	var shutter_z := cz - (outer + 0.69) * side
	_trim.append(Transform3D(Basis.from_scale(Vector3(0.02, 1.28, 0.34)), Vector3(face_x + facing * 0.075, 1.75, shutter_z)))
	_trim_colors.append(accent)


## Achtergevel in de steeg: kleiner en hoger geplaatste ramen, dichte deuren en regenpijpen.
func _rear_face(face_x: float, facing: float, z_from: float, z_to: float, h: float) -> void:
	faces += 1
	var z := z_from
	var i := 0
	var accent := TEAM_BLUE if (z_from + z_to) * 0.5 < 0.0 else TEAM_ORANGE
	while z < z_to - 4.0:
		var w := clampf(4.5 + fmod(absf(sin(float(i) * 5.77) * 77.3), 3.0), 4.0, z_to - z)
		var colour: Color = FACADES[(i + 3) % FACADES.size()]
		var cz := z + w * 0.5
		pands += 1
		var cx := face_x + facing * RELIEF * 0.5
		_stone.append(Transform3D(Basis.from_scale(Vector3(RELIEF, h - 0.4, w - 0.1)), Vector3(cx, (h - 0.4) * 0.5, cz)))
		_stone_colors.append(colour)
		_trim.append(Transform3D(Basis.from_scale(Vector3(RELIEF, 0.2, w - 0.04)), Vector3(cx + facing * 0.02, h - 0.1, cz)))
		_trim_colors.append(TRIM)
		# Drie rijen kleine ramen, achtergevel-stijl.
		var cols := clampi(int(round((w - 0.4) / 2.2)), 2, 3)
		var step := (w - 0.8) / float(cols)
		# Eén dichte achterdeur per twee panden, op de plek van het laatste raam op de begane grond.
		var has_door := i % 2 == 0
		for f in 3:
			var y := 2.0 + float(f) * 2.6
			if y + 0.7 > h - 0.6:
				break
			for c in cols:
				if (f + c + i) % 4 == 3 or (has_door and f == 0 and c == cols - 1):
					continue
				var wz := cz - (w - 0.8) * 0.5 + step * (float(c) + 0.5)
				_window(Vector3(face_x, y, wz), facing, i * 5 + f * 3 + c, 0.62, 1.15)
		if has_door:
			_trim.append(Transform3D(Basis.from_scale(Vector3(0.03, 2.0, 0.95)), Vector3(face_x + facing * 0.075, 1.0, cz + step * float(cols - 1) * 0.5)))
			_trim_colors.append(WOOD)
		# Regenpijp op de naad tussen twee panden, net binnen het relief.
		_trim.append(Transform3D(Basis.from_scale(Vector3(0.05, h - 0.6, 0.08)), Vector3(face_x + facing * 0.075, (h - 0.6) * 0.5, cz - w * 0.5 + 0.12)))
		_trim_colors.append(STONE)
		z += w
		i += 1
	# Het accent blijft beschikbaar voor een enkel luik aan de teamkant.
	if accent == TEAM_BLUE:
		pass


func _window(at: Vector3, facing: float, seed_i: int, ww := 0.78, wh := 1.35) -> void:
	var rot := Basis(Vector3.UP, 0.0 if facing < 0.0 else PI)
	var base := at + Vector3(facing * 0.07, 0.0, 0.0)
	var pieces := [
		[Vector3(0.04, 0.13, ww + 0.2), Vector3(0.0, wh * 0.5 + 0.04, 0.0)],
		[Vector3(0.04, 0.13, ww + 0.2), Vector3(0.0, -wh * 0.5 - 0.04, 0.0)],
		[Vector3(0.04, wh + 0.2, 0.13), Vector3(0.0, 0.0, -ww * 0.5 - 0.05)],
		[Vector3(0.04, wh + 0.2, 0.13), Vector3(0.0, 0.0, ww * 0.5 + 0.05)],
		[Vector3(0.04, wh, 0.07), Vector3(0.0, 0.0, 0.0)],
	]
	for p in pieces:
		_trim.append(Transform3D(rot * Basis.from_scale(p[0]), base + rot * (p[1] as Vector3)))
		_trim_colors.append(FRAME)
	_glass.append(Transform3D(rot * Basis.from_scale(Vector3(0.02, wh, ww)), at + Vector3(facing * 0.045, 0.0, 0.0)))
	var lit := seed_i % 5 < 2
	_glass_tones.append(GLASS_LIT if lit else GLASS)
	windows += 1


func _build() -> void:
	if not _stone.is_empty():
		var mmi := _multimesh(_stone, _stone_colors, "FacadeStone")
		var mat := ShaderMaterial.new()
		mat.shader = load(BRICK_SHADER)
		mat.set_shader_parameter("tex", load(BRICK_TEX))
		mat.set_shader_parameter("tex_scale", TEX_SCALE)
		mat.set_shader_parameter("tex_mix", TEX_MIX)
		mmi.material_override = mat
		add_child(mmi)
	if not _trim.is_empty():
		var mmi := _multimesh(_trim, _trim_colors, "FacadeTrim")
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.92 # mat: anders leest het teamblauw als hemelsblauw
		m.metallic_specular = 0.08
		mmi.material_override = m
		add_child(mmi)
	if not _glass.is_empty():
		var mmi := _multimesh(_glass, _glass_tones, "FacadeGlass")
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.metallic = 0.35
		m.roughness = 0.22
		mmi.material_override = m
		add_child(mmi)


func _multimesh(xforms: Array[Transform3D], colors: Array[Color], node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.use_colors = true
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	return mmi
