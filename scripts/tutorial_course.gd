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
const HIGH := 1.8 # het platform na de surf
const WALL_X := 3.2 # binnenkant van de wanden in de wallrun-corridor
const RAIL_X := 4.6 # buitenrail over de hele baan
const GROUND_THICK := 1.0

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
	_block(Vector3(-4, 0, 0), Vector3(4, 0, 20), FLOOR, floor_mat)
	# 3. slide: een balk op 1,15 m met poten, zodat je er alleen onderdoor kunt
	_block(Vector3(-4, 0, 20), Vector3(4, 0, 28), FLOOR, floor_mat)
	var beam := CSGBox3D.new()
	beam.size = Vector3(8.0, 1.4, 4.0)
	beam.position = Vector3(0, BASIS + FLOOR + 1.15 + 0.7, 24.0)
	beam.material = gate_mat
	beam.use_collision = true
	add_child(beam)
	_meshes += 1
	# 4. dive: de vloer stopt, eronder ligt een lagere vloer
	_block(Vector3(-4, 0, 28), Vector3(4, 0, 38), LOW, floor_mat)
	# 5. wallrun-corridor en walljump-wanden
	_block(Vector3(-4, 0, 38), Vector3(4, 0, 57), LOW, floor_mat)
	_wall(WALL_X, 39.0, 49.0, LOW, LOW + 4.2, wall_mat) # rechts, voor de wallrun
	_wall(-WALL_X, 49.0, 57.0, LOW, LOW + 4.2, wall_mat) # links, voor de walljump
	_wall(WALL_X, 49.0, 57.0, LOW, LOW + 4.2, wall_mat)
	# 6. surf: een steile plaat omhoog, dan een platform
	_ramp(57.0, LOW, 61.0, HIGH, WALL_X, wall_mat)
	_block(Vector3(-WALL_X, 0, 61), Vector3(WALL_X, 0, 70), HIGH, floor_mat)
	# 7. grapple: een put met een blok erboven als anker
	var anchor := CSGBox3D.new()
	anchor.size = Vector3(6.0, 0.8, 7.0)
	anchor.position = Vector3(0, BASIS + HIGH + 3.4, 73.5)
	anchor.material = gate_mat
	anchor.use_collision = true
	add_child(anchor)
	_meshes += 1
	_block(Vector3(-WALL_X, 0, 77), Vector3(WALL_X, 0, 86), HIGH, floor_mat)
	# buitenrails: je valt niet naast de baan
	_wall(-RAIL_X, 0.0, 86.0, -6.0, 1.2, rail_mat)
	_wall(RAIL_X, 0.0, 86.0, -6.0, 1.2, rail_mat)
	# eindring, puur beeld
	var ring := CSGTorus3D.new()
	ring.inner_radius = 1.1
	ring.outer_radius = 1.35
	ring.position = Vector3(0, BASIS + HIGH + 1.2, 84.0)
	ring.material = _mat(MAT_HINT, 0.4, 0.9)
	add_child(ring)
	_meshes += 1
	print("TUTORIAL COURSE: %d blokken, basis y=%.1f" % [_meshes, BASIS])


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
