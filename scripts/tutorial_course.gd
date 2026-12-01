extends Node3D
## #429: de oefenbaan van de movement-tutorial. Los van de maps gebouwd: een platform hoog boven
## Townhouses, zodat er niets aan bestaande map-collision verandert en de tutorial solo kan draaien
## zonder een eigen map-id in de spawn-tabellen.
##
## De baan loopt langs +Z: sprint, slide onder een balk, dive met een rol op de lagere vloer, wallrun
## langs de muur, walljump tussen twee wanden, surf over een schuine plaat, grapple over een put, en
## een finish. De y-waarden in data/trials/tutorial.json zijn absoluut: BASIS + de hoogte hieronder, met
## 0,2 m erbij zodat de vloerprobe van de runner de vloer vindt.
const BASIS := 60.0
const FLOOR := 0.0 # bovenkant van de begane vloer, in baancoördinaten
const LOW := -2.6 # de lagere vloer na de dive
## Ruim (playtest: "veel te krap"): de baan is 10 m breed, de rails staan op 6,5 m.
const HALF := 5.0
const RAIL_X := 6.5
const WALLRUN_X := 4.5 # de wallrun-muur rechts
const WALLJUMP_X := 3.5 # de walljump-wanden, 7 m uit elkaar
const SURF_TOP := 3.0 # het startplatform van de surf
const GROUND_THICK := 1.0
## De surf (playtest): je kunt niet springen vanaf een surf, dus de ramps liggen achter elkaar, niet
## naast elkaar. Eerst een ramp links (+x, met de baan mee), dan een tussenplatform, dan een ramp
## rechts (-x). Elke ramp loopt van x INNER (binnenrand, laag) naar OUTER (bovenrand) en stijgt daarover
## RISE: 57 graden, zoals de surfdaken. Naast elke ramp is het open.
const INNER := 0.5
const OUTER := 4.5
const RISE := 6.16
## [z_van, z_tot, binnenrand_hoogte_begin, binnenrand_hoogte_eind, kant]
const RAMP_L := [88.0, 108.0, -1.0, -7.0, 1.0]
const MID := -7.0 # tussenplatform z 108..113
const RAMP_R := [113.0, 133.0, -11.0, -17.0, -1.0]
const LOW2 := -17.5 # de vloer na de surf (grapple, Defuse en finish)
## Defuse-les (#429, deel 2): de bom ligt op BOMB_Z, de site is een amberkleurige ring op SITE_Z.
const BOMB_Z := 158.0
const SITE_Z := 166.0
const SITE_R := 2.5
const END_Z := 178.0

## Neutraal, geen teamkleur: de baan mag niet als team blauw of oranje lezen. Obstakels en doelen
## krijgen de hazard-amber van de maps (DefuseProps.SITE_COLOR), net als de sites in Defuse.
const MAT_FLOOR := Color(0.30, 0.32, 0.35)
const MAT_WALL := Color(0.40, 0.43, 0.47)
const MAT_GATE := Color(1.0, 0.72, 0.22) # hazard amber, geen rood: dat leest als vijand
const MAT_HINT := Color(0.42, 0.46, 0.50)

var _meshes := 0


func _ready() -> void:
	_build()


## Een blok met de bovenkant op `top`. Met `collide = false` is het alleen beeld.
func _block(from: Vector3, to: Vector3, top: float, mat: Material, collide := true) -> void:
	# Een plaat tussen twee punten in x en z, met een dikte omlaag vanaf `top`.
	var box := CSGBox3D.new()
	var size := Vector3(absf(to.x - from.x), GROUND_THICK, absf(to.z - from.z))
	box.size = size
	box.position = Vector3(
		(from.x + to.x) * 0.5,
		BASIS + top - size.y * 0.5,
		(from.z + to.z) * 0.5
	)
	box.material = mat
	box.use_collision = collide
	add_child(box)
	_meshes += 1


## Een verticale wand tussen twee x'en, van `bottom` tot `top`, over een z-bereik.
func _wall(x: float, z_from: float, z_to: float, bottom: float, top: float, mat: Material) -> void:
	var box := CSGBox3D.new()
	box.size = Vector3(0.4, top - bottom, z_to - z_from)
	box.position = Vector3(x, BASIS + (bottom + top) * 0.5, (z_from + z_to) * 0.5)
	box.material = mat
	box.use_collision = true
	add_child(box)
	_meshes += 1


## Een schuine plaat: van (z_from, y_from) naar (z_to, y_to), breed in x.
func _ramp(z_from: float, y_from: float, z_to: float, y_to: float, half_x: float, mat: Material) -> void:
	var span := Vector3(0, y_to - y_from, z_to - z_from)
	var length := span.length()
	var box := CSGBox3D.new()
	box.size = Vector3(half_x * 2.0, 0.6, length)
	var mid := Vector3(0, BASIS + (y_from + y_to) * 0.5, (z_from + z_to) * 0.5)
	box.position = mid
	box.rotation.x = -atan2(y_to - y_from, z_to - z_from)
	box.material = mat
	box.use_collision = true
	add_child(box)
	_meshes += 1


func _build() -> void:
	var floor_mat := _mat(MAT_FLOOR, 0.9, 0.0)
	var wall_mat := _mat(MAT_WALL, 0.85, 0.0)
	var rail_mat := _mat(MAT_HINT, 0.8, 0.0)
	var gate_mat := _mat(MAT_GATE, 0.55, 0.35)

	# 1-2. start en sprintbaan
	_block(Vector3(-HALF, 0, 0), Vector3(HALF, 0, 24), FLOOR, floor_mat)
	# 3. slide: een balk op 1,15 m met poten, zodat je er alleen onderdoor kunt
	_block(Vector3(-HALF, 0, 24), Vector3(HALF, 0, 34), FLOOR, floor_mat)
	var beam := CSGBox3D.new()
	beam.size = Vector3(HALF * 2.0, 1.4, 4.0)
	beam.position = Vector3(0, BASIS + FLOOR + 1.15 + 0.7, 30.0)
	beam.material = gate_mat
	beam.use_collision = true
	add_child(beam)
	_meshes += 1
	# 4. dive: de vloer stopt, eronder ligt een lagere vloer
	_block(Vector3(-HALF, 0, 34), Vector3(HALF, 0, 46), LOW, floor_mat)
	# 5. wallrun langs een lange muur rechts, dan de walljump tussen twee wanden
	_block(Vector3(-HALF, 0, 46), Vector3(HALF, 0, 72), LOW, floor_mat)
	_wall(WALLRUN_X, 47.0, 61.0, LOW, LOW + 4.2, wall_mat) # +x, zoals voorheen
	_wall(-WALLJUMP_X, 62.0, 72.0, LOW, LOW + 4.2, wall_mat)
	_wall(WALLJUMP_X, 62.0, 72.0, LOW, LOW + 4.2, wall_mat)
	# 6. omhoog naar de surfstart: een loopbare helling, dan een platform
	_ramp(72.0, LOW, 84.0, SURF_TOP, HALF, floor_mat)
	_block(Vector3(-HALF, 0, 84), Vector3(HALF, 0, RAMP_L[0]), SURF_TOP, floor_mat)
	# 7. surf links, een tussenplatform, 8. surf rechts
	_surf_ramp(RAMP_L, wall_mat)
	_block(Vector3(-HALF, 0, RAMP_L[1]), Vector3(HALF, 0, RAMP_R[0]), MID, floor_mat)
	_surf_ramp(RAMP_R, wall_mat)
	# 9. grapple: landen onderaan, een put met een blok erboven als anker, dan de finish
	_block(Vector3(-HALF, 0, RAMP_R[1]), Vector3(HALF, 0, 142), LOW2, floor_mat)
	var anchor := CSGBox3D.new()
	anchor.size = Vector3(8.0, 0.8, 8.0)
	anchor.position = Vector3(0, BASIS + LOW2 + 3.6, 146.0)
	anchor.material = gate_mat
	anchor.use_collision = true
	add_child(anchor)
	_meshes += 1
	_block(Vector3(-HALF, 0, 150), Vector3(HALF, 0, END_Z), LOW2, floor_mat)
	# Defuse: de site als vlakke amberkleurige ring op de vloer, zoals de sites in de maps
	var site := CSGTorus3D.new()
	site.inner_radius = SITE_R - 0.25
	site.outer_radius = SITE_R
	site.ring_sides = 4
	site.sides = 40
	site.position = Vector3(0, BASIS + LOW2 + 0.03, SITE_Z)
	site.scale = Vector3(1.0, 0.15, 1.0)
	site.material = _mat(MAT_GATE, 0.5, 0.8)
	add_child(site)
	_meshes += 1
	# buitenrails: je valt niet naast de baan. Na de surf zijn ze laag: na de finish spring je eroverheen
	# (of van het eind af) en land je vrij in Townhouses (TutorialRun.free_roam).
	for x in [-RAIL_X, RAIL_X]:
		_wall(x, 0.0, RAMP_L[0], LOW - 4.0, SURF_TOP + 4.0, rail_mat)
		_wall(x, RAMP_L[0], RAMP_R[1], LOW2 - 4.0, SURF_TOP + 4.0, rail_mat)
		_wall(x, RAMP_R[1], END_Z, LOW2 - 1.0, LOW2 + 1.1, rail_mat)
	# eindring, puur beeld
	var ring := CSGTorus3D.new()
	ring.inner_radius = 1.1
	ring.outer_radius = 1.35
	ring.position = Vector3(0, BASIS + LOW2 + 1.2, 175.0)
	ring.material = _mat(MAT_HINT, 0.4, 0.9)
	add_child(ring)
	_meshes += 1
	print("TUTORIAL COURSE: %d blokken, basis y=%.1f" % [_meshes, BASIS])


## Hoogte van het surfvlak van ramp `r` (RAMP_L of RAMP_R) op (x, z), in baancoordinaten.
static func surf_height(r: Array, x: float, z: float) -> float:
	var t := clampf((z - float(r[0])) / (float(r[1]) - float(r[0])), 0.0, 1.0)
	var hb := lerpf(float(r[2]), float(r[3]), t)
	return hb + (absf(x) - INNER) / (OUTER - INNER) * RISE


## Een surframp als massieve wig: dwarsdoorsnede een driehoek (binnenrand laag, buitenrand hoog), over
## de lengte van de ramp naar beneden geschoven. Collision als convexe vorm, beeld als eigen mesh met
## vlakke normalen (een schuine wig in twee richtingen is met een gedraaide doos niet te maken).
func _surf_ramp(r: Array, mat: Material) -> void:
	var side := float(r[4])
	var pts: Array[Vector3] = []
	for k in 2:
		var zz := float(r[k])
		var hb := float(r[2 + k])
		pts.append(Vector3(INNER * side, BASIS + hb, zz)) # binnenrand
		pts.append(Vector3(OUTER * side, BASIS + hb + RISE, zz)) # bovenrand
		pts.append(Vector3(OUTER * side, BASIS + hb, zz)) # buitenvoet
	var body := StaticBody3D.new()
	body.name = "SurfRamp%s" % ("Left" if side > 0.0 else "Right")
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array(pts)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	# 0 binnen z0, 1 boven z0, 2 voet z0, 3 binnen z1, 4 boven z1, 5 voet z1
	var faces := [[0, 1, 2], [3, 5, 4], [0, 3, 4, 1], [1, 4, 5, 2], [2, 5, 3, 0]]
	var centre := Vector3.ZERO
	for p in pts:
		centre += p
	centre /= float(pts.size())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		var tris := [[f[0], f[1], f[2]]]
		if f.size() == 4:
			tris.append([f[0], f[2], f[3]])
		for t in tris:
			var a: Vector3 = pts[t[0]]
			var b: Vector3 = pts[t[1]]
			var c: Vector3 = pts[t[2]]
			var n := (b - a).cross(c - a).normalized()
			if n.dot((a + b + c) / 3.0 - centre) < 0.0:
				n = -n
				var tmp := b
				b = c
				c = tmp
			for v in [a, c, b]: # Godot: met de klok mee is de voorkant
				st.set_normal(n)
				st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)
	_meshes += 1


func _mat(c: Color, rough: float, glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


## Alle checkpoints liggen in baancoördinaten; de runner telt er BASIS bij op via `world_offset`.
static func world_offset() -> Vector3:
	return Vector3(0.0, BASIS, 0.0)
