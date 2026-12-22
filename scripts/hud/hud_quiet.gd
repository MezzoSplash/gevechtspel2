class_name HudQuiet
extends RefCounted
## Which HUD pieces stay off the screen because you can do nothing with them right now (part of the HUD).
##   round end (#595): everything about playing on, the match clock included; the result, the chat and the
##     notice that answers your own key ("Clip saved") stay
##   dead, or a mode's own end card (#596): the trick word, the streak/flag popup and the combo meter
## Only the picture: by the visibility layer, not `visible`, the alpha or the data behind it. Those belong
## to each piece's own show, hide and fade, and score, sound and saving never notice.

var hud: Hud
var card := false # the end card of the style trial is up


func _init(h: Hud) -> void:
	hud = h


## Every frame: a popup or meter made while quiet is quiet too.
func apply(round_end: bool, dead: bool) -> void:
	var off := round_end_nodes() if round_end else (dead_nodes() if dead or card else [])
	for n: CanvasItem in round_end_nodes():
		n.visibility_layer = 0 if off.has(n) else 1


func round_end_nodes() -> Array:
	var out: Array = []
	for path in ["HpCorner", "WeaponCorner", "StreakSlots", "Minimap", "KillFeed", "Timer", "Death"]:
		var n := hud.get_node_or_null(path)
		if n:
			out.append(n)
	out.append_array(hud.get_node("Bottom").get_children().filter(func(n: Node) -> bool: return n.name != &"Notice"))
	out.append_array(_made([hud._standing, hud._death_report, hud.speed_meter, hud.defuse_hud, hud.overlay]))
	out.append_array(dead_nodes())
	return out


func dead_nodes() -> Array:
	return _made([hud.trick, hud.popup_control(), hud.combo_meter])


## The popup is up and drawn; while it is not, the rows under the clock tell the flag and bomb news.
func popup_seen() -> bool:
	var p := hud.popup_control()
	return p != null and p.visible and p.visibility_layer != 0


func _made(nodes: Array) -> Array:
	return nodes.filter(func(n: Variant) -> bool: return n != null and is_instance_valid(n))
