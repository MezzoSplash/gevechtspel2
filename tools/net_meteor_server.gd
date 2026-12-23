extends Node
## #619, server half of tools/net_meteor.sh: a normal dedicated server that prints where a Meteor comes
## down. Who picks the Meteor gets it for free, but only after a while: until then the client's request
## has to fail. Not a check on its own.
const FREE_AFTER := 2.0 # s after the pick

var _fell := false
var _picked := 0.0


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game


func _physics_process(delta: float) -> void:
	if Game.streak_choices.values().any(func(ids: Array) -> bool: return ids.has(&"meteor")):
		_picked += delta
		if _picked > FREE_AFTER:
			Game.test_streaks = ["meteor"]
	for m: Meteor in Meteor._live.values():
		if m.phase == Meteor.Phase.FALL and not _fell:
			print("[meteor] server target %s" % m.target)
		_fell = m.phase == Meteor.Phase.FALL
