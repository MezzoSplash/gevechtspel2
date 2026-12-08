extends Node
## #499: FreezeGrade.amount() las float(null) zolang de shader-parameter niet gezet was, wat een
## SCRIPT ERROR gaf bij de eerste end_freeze. Deze check maakt de laag zonder ooit `amount` te
## zetten, vraagt de waarde op en laat hem naar kleur tweenen. Rood op main.

var fail := 0


func _ready() -> void:
	var grade := FreezeGrade.new()
	add_child(grade)
	await get_tree().process_frame
	var v := grade.amount()
	_ok(v == 0.0, "amount() is 0.0 zonder gezette parameter (nu %s)" % str(v))
	grade._go(0.0, 0.05) # eind-freeze zonder ooit grijs te zijn geweest
	await get_tree().create_timer(0.2).timeout
	_ok(grade.amount() == 0.0, "na de tween staat hij nog op 0.0 (nu %s)" % str(grade.amount()))
	grade.clear()
	_ok(grade.amount() == 0.0, "clear() laat hem op 0.0")
	print("FREEZE GRADE CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)