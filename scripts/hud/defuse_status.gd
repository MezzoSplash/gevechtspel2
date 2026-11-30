class_name DefuseStatus
extends RefCounted
## #161 HUD text for Defuse: the three lines under the clock, the popup for a bomb event and the
## round banner. Static and string-only, like CtfStatus, so the check can test the wording.


## Team name of `team` in caps.
static func team_name(team: int) -> String:
	return Defuse.TEAM_NAMES[clampi(team, 0, 1)]


## Line 1 the score, line 2 your side and who is still standing, line 3 what the bomb asks of you.
static func line(g: Node, my_peer: int) -> String:
	var d: Dictionary = g.defuse
	if d.is_empty():
		return ""
	var me: Player = g.player_for_peer(my_peer)
	var my_team := me.team_id if me else 0
	var s := "BLUE %d - %d ORANGE  ·  first to %d  ·  round %d" % [
		Defuse.wins(g, 0), Defuse.wins(g, 1), Defuse.ROUNDS_TO_WIN, int(d.round)]
	var role := "YOU ATTACK" if Defuse.attacking(g, my_team) else "YOU DEFEND"
	s += "\n%s  ·  %d vs %d alive" % [role, Defuse.alive(g, my_team), Defuse.alive(g, 1 - my_team)]
	s += "\n" + bomb_line(g, my_peer, my_team)
	return s


## What the bomb means for this player right now.
static func bomb_line(g: Node, my_peer: int, my_team: int) -> String:
	var d: Dictionary = g.defuse
	var key := Game.binding_text("interact") if InputMap.has_action("interact") else "X"
	var attack := Defuse.attacking(g, my_team)
	var sites := site_names(g)
	match int(d.phase):
		Defuse.FREEZE:
			return "GET READY  ·  %s" % ("plant on %s" % sites if attack else "guard %s" % sites)
		Defuse.POST, Defuse.OVER:
			return round_line(int(d.winner), int(d.why))
	match int(d.bomb):
		Defuse.CARRIED:
			if int(d.carrier) == my_peer and my_peer != 0:
				return "YOU HAVE THE BOMB: hold %s on %s" % [key, sites]
			if attack:
				return "BOMB: %s carries it to %s" % [g._display_name_for(int(d.carrier)), sites]
			return "STOP THE PLANT  ·  guard %s" % sites
		Defuse.DROPPED:
			return "BOMB DROPPED: pick it up" if attack else "STOP THE PLANT  ·  guard %s" % sites
		Defuse.PLANTED:
			var at := site_name(g, int(d.site))
			if attack:
				return "BOMB PLANTED ON %s  ·  hold the site" % at
			return "BOMB PLANTED ON %s: hold %s on it to defuse" % [at, key]
	return "plant on %s" % sites if attack else "guard %s" % sites


## "A or B".
static func site_names(g: Node) -> String:
	var names: PackedStringArray = []
	for s in Maps.bomb_sites(g.map_id):
		names.append(str(s.name))
	return " or ".join(names)


static func site_name(g: Node, i: int) -> String:
	var sites := Maps.bomb_sites(g.map_id)
	return str(sites[i].name) if i >= 0 and i < sites.size() else "?"


## "BLUE TAKES THE ROUND  ·  bomb defused".
static func round_line(winner: int, why: int) -> String:
	if winner < 0:
		return ""
	return "%s TAKES THE ROUND  ·  %s" % [team_name(winner), why_text(why)]


static func why_text(why: int) -> String:
	match why:
		Defuse.WHY_ELIMINATED:
			return "team wiped out"
		Defuse.WHY_EXPLODED:
			return "the bomb went off"
		Defuse.WHY_DEFUSED:
			return "bomb defused"
		Defuse.WHY_TIME:
			return "time ran out"
	return ""


## Popup title for an event, or "" for events that get no popup (the round has its banner). `mine`:
## this player did it.
static func popup_title(kind: String, my_team_attacks: bool, mine := false) -> String:
	match kind:
		"planted":
			return "BOMB PLANTED"
		"defused":
			return "BOMB DEFUSED"
		"dropped":
			return "BOMB DROPPED" if my_team_attacks else ""
		"picked":
			return "BOMB PICKED UP" if my_team_attacks else ""
		"carrier":
			if mine:
				return "YOU HAVE THE BOMB"
			return "BOMB CARRIER" if my_team_attacks else ""
	return ""


## Good news for a player on `my_team`? `team` is the team the event is about (the actor's).
static func is_good(kind: String, team: int, my_team: int) -> bool:
	if kind == "dropped":
		return team != my_team
	return team == my_team


## The big centre banner: [title, sub-line, good?] for the round's end and the side swap.
static func banner(kind: String, team: int, my_team: int, why: int, attack_now: int) -> Array:
	if kind == "round":
		var won := team == my_team
		return ["ROUND WON" if won else "ROUND LOST", round_line(team, why), won]
	if kind == "swap":
		return ["SIDES SWAPPED", "you attack now" if attack_now == my_team else "you defend now", true]
	return []
