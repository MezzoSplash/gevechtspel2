extends Node3D
## Check voor #324: de eigen style-kaart op het eindscherm toont de cijfers die erin gestopt worden,
## telt moves tijdens de ronde en gaat weer leeg bij een nieuwe ronde.

var fails := 0
var passes := 0

func _ok(cond: bool, what: String) -> void:
	if cond:
		passes += 1
		print("  PASS ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	var card := PanelContainer.new()
	card.set_script(load("res://scripts/hud/round_stats.gd"))
	add_child(card)
	await get_tree().process_frame

	card.set_rows(21.4, 480, ["GRAPPLE KILL", "AIRSHOT"], "LOS LONG", 260, {
		"wallrun": 7, "surf": 3, "dive": 2, "roll": 5, "grapple": 1})
	await get_tree().process_frame
	var text := _text(card)
	_ok(text.contains("21.4 m/s"), "top speed staat erop (%s)" % text)
	_ok(text.contains("480 punten") and text.contains("GRAPPLE KILL"), "langste combo met de trick-namen")
	_ok(text.contains("LOS LONG") and text.contains("260"), "beste trick met punten")
	_ok(text.contains("wallrun 7") and text.contains("grapple 1"), "moves per soort")

	# Moves tellen vanaf de pawn: een wallrun en een dive zijn elk één keer.
	var pawn := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	add_child(pawn)
	pawn.velocity = Vector3(0, 0, -16)
	pawn.move_fx = Player.MOVE_NONE
	card.sample(pawn, 1.0 / 60.0)
	pawn.move_fx = Player.MOVE_WALLRUN
	card.sample(pawn, 1.0 / 60.0)
	pawn.move_fx = Player.MOVE_WALLRUN
	card.sample(pawn, 1.0 / 60.0)
	pawn.move_fx = Player.MOVE_DIVE
	card.sample(pawn, 1.0 / 60.0)
	card.set_rows(card._speed, 0, [], "", 0, card._moves)
	await get_tree().process_frame
	var counted := _text(card)
	_ok(counted.contains("wallrun 1"), "één wallrun geteld, niet twee (%s)" % counted)
	_ok(counted.contains("dive 1"), "de dive is geteld")
	_ok(card._speed > 15.0, "top speed volgt de pawn (%.1f)" % card._speed)

	# Nieuwe ronde: leeg.
	card.reset()
	_ok(not card.visible and card._speed == 0.0, "reset maakt de kaart leeg")

	pawn.queue_free()
	print("ROUND STATS CHECK: %s (%d passes, %d failures)" % ["OK" if fails == 0 else "FAIL", passes, fails])
	get_tree().quit(0 if fails == 0 else 1)


func _text(node: Node) -> String:
	var out := ""
	for c in node.get_children():
		if c is Label:
			out += (c as Label).text + " "
		out += _text(c)
	return out
