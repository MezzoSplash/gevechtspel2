extends Node
## #499: FreezeGrade.amount() las float(null) zolang de shader-parameter niet gezet was, wat een
## SCRIPT ERROR gaf bij de eerste eind-freeze. Deze check maakt de laag zonder `amount` te zetten en
## vraagt de waarde: op main komt er dan een SCRIPT ERROR (de runs-check faalt erop), na de fix niet.

var fail := 0


func _ready() -> void:
	var grade := FreezeGrade.new()
	add_child(grade)
	await get_tree().process_frame
	_ok(grade.amount() == 0.0, "amount() is 0.0 zonder gezette parameter")
	# het materiaal heeft de parameter meteen gezet: op main is hij null en faalt de check hier
	_ok(grade._mat.get_shader_parameter("amount") != null,
		"de shader-parameter amount is al gezet (#499)")
	grade._go(0.0, 0.05) # eind-freeze zonder ooit grijs te zijn geweest
	await get_tree().create_timer(0.2).timeout
	_ok(grade.amount() == 0.0, "na de tween staat hij nog op 0.0")
	grade.clear()
	_ok(grade.amount() == 0.0, "clear() laat hem op 0.0")
	print("FREEZE GRADE CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)
