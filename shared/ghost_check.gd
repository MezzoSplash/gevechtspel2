class_name GhostCheck
extends RefCounted
## #426: controleert een ingestuurde Trials-run voordat de master hem op een ranglijst zet. Pure logica,
## zonder physics of map: de master laadt geen wereld.
##
## Dit is een plausibiliteitscheck, geen herhaling van de run. De ghost (30 Hz, [x, y, z, yaw] per
## sample, zoals trials_run.gd hem opneemt) moet:
## - bij de start beginnen, met een tijd die past bij het aantal samples (30 Hz);
## - nergens sneller gaan dan het spel kan (met ruimte), behalve een val die je terugzet op een
##   checkpoint dat je al had;
## - elk checkpoint op volgorde halen, op het moment van de tussentijd die erbij hoort.
## Een verzonnen ghost die zich aan al die regels houdt, komt erdoor. De speler opnieuw laten lopen kan
## (nog) niet: dat de physics op twee machines precies gelijk lopen is niet bewezen.

const HZ := 30.0
const MS_MIN := 1000
const MS_MAX := 300000
## Samples meer of minder dan ms * HZ, plus een fractie: de opname mist hooguit een tick per kant.
const RATE_SLACK := 2
const RATE_SLACK_FRAC := 0.02
## m/s. Het spel blijft onder Player.NET_CLAIM_H_CAP (25.2) en NET_CLAIM_V_CAP (45); dit is ruimer.
const H_CAP := 30.0
const V_CAP := 54.0
const STEP_SLACK := 0.15 # m per stap bovenop cap * dt (de samples liggen precies twee ticks uit elkaar)
## Zo dicht bij een checkpoint (vlak) telt een sample als "terug op dat checkpoint" na een val.
const RESET_M := 3.0
## Een checkpoint telt binnen PICK_M plus dit (de samples liggen een tick uit elkaar).
const PICK_SLACK := 0.6
## De hint-y van een checkpoint is niet de vloer: de runner zoekt die tussen 4 m eronder en 8 m erboven,
## en telt daarna PICK_DY (2.5) in de hoogte.
const Y_BELOW := 6.5
const Y_ABOVE := 10.5
const COORD_MAX := 10000.0


## "" als de run klopt, anders de reden (Engels: komt in het log van de master en bij de speler).
static func validate(checkpoints: Array, ms: int, splits: PackedInt32Array, ghost: PackedFloat32Array) -> String:
	if checkpoints.size() < 2:
		return "no such line"
	if ms < MS_MIN or ms > MS_MAX:
		return "time out of range"
	if ghost.size() % 4 != 0 or ghost.size() < 16:
		return "ghost too short"
	var n := ghost.size() / 4
	var expect := float(ms) / 1000.0 * HZ
	if absf(float(n) - expect) > RATE_SLACK + expect * RATE_SLACK_FRAC:
		return "ghost does not match the time"
	for v in ghost:
		if is_nan(v) or is_inf(v) or absf(v) > COORD_MAX:
			return "ghost out of bounds"
	var why := _check_splits(checkpoints, ms, splits)
	if why != "":
		return why
	var dt := float(ms) / 1000.0 / float(n)
	if _flat(_at(ghost, 0), checkpoints[0]) > Trials.START_M + RESET_M:
		return "ghost does not start at the start"
	why = _check_steps(checkpoints, splits, ghost, dt)
	if why != "":
		return why
	return _check_passes(checkpoints, splits, ghost, dt)


## Eén tussentijd per checkpoint na de start, oplopend, de laatste is de eindtijd.
static func _check_splits(checkpoints: Array, ms: int, splits: PackedInt32Array) -> String:
	if splits.size() != checkpoints.size() - 1:
		return "wrong number of splits"
	var prev := 0
	for s in splits:
		if s <= prev:
			return "splits out of order"
		prev = s
	if absi(splits[splits.size() - 1] - ms) > 1:
		return "last split is not the time"
	return ""


## Sample k ligt op ongeveer (k + 1) * dt in de run: de runner neemt pas op na de eerste tick.
static func _check_steps(checkpoints: Array, splits: PackedInt32Array, ghost: PackedFloat32Array, dt: float) -> String:
	var n := ghost.size() / 4
	var h_max := H_CAP * dt + STEP_SLACK
	var v_max := V_CAP * dt + STEP_SLACK
	for k in range(1, n):
		var a := _at(ghost, k - 1)
		var b := _at(ghost, k)
		if _flat(a, b) <= h_max and absf(b.y - a.y) <= v_max:
			continue
		# Te ver voor één stap: alleen goed als het een val was die je terugzette op een checkpoint dat je
		# al had. Terug gaat nooit sneller, dus dat kost niets aan de controle.
		var t_ms := (float(k + 1) * dt + 2.0 * dt + 0.25) * 1000.0
		var had := 0
		for s in splits:
			if float(s) <= t_ms:
				had += 1
		var back := false
		for j in mini(had, checkpoints.size() - 1) + 1:
			if _near(b, checkpoints[j], RESET_M):
				back = true
				break
		if not back:
			return "moved too fast at %.2fs" % (float(k + 1) * dt)
	return ""


## Elk checkpoint i (na de start) moet rond tussentijd i-1 gehaald worden: een stuk tussen twee samples
## binnen dat venster komt binnen PICK_M (+ speling) langs het checkpoint.
static func _check_passes(checkpoints: Array, splits: PackedInt32Array, ghost: PackedFloat32Array, dt: float) -> String:
	var n := ghost.size() / 4
	var tol := 2.0 * dt + 0.25
	for i in range(1, checkpoints.size()):
		var t := float(splits[i - 1]) / 1000.0
		var k0 := clampi(int(floor((t - tol) / dt)) - 1, 0, n - 1)
		var k1 := clampi(int(ceil((t + tol) / dt)), 0, n - 1)
		var hit := false
		for k in range(k0, k1 + 1):
			var a := _at(ghost, maxi(k - 1, 0))
			var b := _at(ghost, k)
			if _near(_closest(a, b, checkpoints[i]), checkpoints[i], Trials.PICK_M + PICK_SLACK):
				hit = true
				break
		if not hit:
			return "checkpoint %d not reached at its split" % i
	return ""


static func _at(ghost: PackedFloat32Array, k: int) -> Vector3:
	return Vector3(ghost[k * 4], ghost[k * 4 + 1], ghost[k * 4 + 2])


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Vlak binnen `r` van het checkpoint en in de hoogteband rond zijn hint-y.
static func _near(p: Vector3, cp: Vector3, r: float) -> bool:
	return _flat(p, cp) <= r and p.y >= cp.y - Y_BELOW and p.y <= cp.y + Y_ABOVE


## Het punt op stuk a-b dat vlak het dichtst bij `c` ligt (de y loopt mee).
static func _closest(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var len2 := ab.length_squared()
	if len2 < 0.000001:
		return a
	var f := clampf(Vector2(c.x - a.x, c.z - a.z).dot(ab) / len2, 0.0, 1.0)
	return a.lerp(b, f)
