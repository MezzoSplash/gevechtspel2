class_name DefuseStatus
extends RefCounted
## #161 HUD text for Defuse: the three lines under the clock, the popup for a bomb event and the
## round banner. Static and string-only, like CtfStatus, so the check can test the wording.


## Team name of `team` in caps.
static func team_name(team: int) -> String:
	return Defuse.TEAM_NAMES[clampi(team, 0, 1)]


## One short line under the clock: the score, your side and who is still standing. Only a planted
## bomb adds a second line (where it is). No instructions: the tutorial teaches the mode (#429), and
## playtest found the old three-line block too much text on screen.
static func line(g: Node, my_peer: int) -> String:
	var d: Dictionary = g.defuse
	if d.is_empty():
		return ""
	var me: Player = g.player_for_peer(my_peer)
	var my_team := me.team_id if me else 0
	var role := "ATTACK" if Defuse.attacking(g, my_team) else "DEFEND"
	var s := "%d - %d  ·  %s  ·  %d v %d" % [Defuse.wins(g, 0), Defuse.wins(g, 1), role,
		Defuse.alive(g, my_team), Defuse.alive(g, 1 - my_team)]
	var b := bomb_line(g, my_peer, my_team)
	if b != "":
		s += "\n" + b
	return s


## The bomb, only when it changes what you do: where it was planted, or that it lies on the ground
## for your team to pick up. Nothing else (the popups and the banner say the rest).
static func bomb_line(g: Node, _my_peer: int, my_team: int) -> String:
	var d: Dictionary = g.defuse
	if int(d.phase) != Defuse.LIVE:
		return ""
	match int(d.bomb):
		Defuse.DROPPED:
			return Language.t("BOMB DROPPED") if Defuse.attacking(g, my_team) else ""
		Defuse.PLANTED:
			return Language.t("BOMB ON %s") % site_name(g, int(d.site))
	return ""


## "A or B".
static func site_names(g: Node) -> String:
	var names: PackedStringArray = []
	for s in Maps.bomb_sites(g.map_id):
		names.append(str(s.name))
	return " or ".join(names)


static func site_name(g: Node, i: int) -> String:
	var sites := Maps.bomb_sites(g.map_id)
	return str(sites[i].name) if i >= 0 and i < sites.size() else "?"


## Why the round ended, short: "bomb defused".
static func round_line(winner: int, why: int) -> String:
	if winner < 0:
		return ""
	return why_text(why)


static func why_text(why: int) -> String:
	match why:
		Defuse.WHY_ELIMINATED:
			return Language.t("team eliminated")
		Defuse.WHY_EXPLODED:
			return Language.t("bomb exploded")
		Defuse.WHY_DEFUSED:
			return Language.t("bomb defused")
		Defuse.WHY_TIME:
			return Language.t("time ran out")
	return ""


## Popup title for an event, or "" for events that get no popup (the round has its banner). `mine`:
## this player did it.
static func popup_title(kind: String, my_team_attacks: bool, mine := false) -> String:
	match kind:
		"planted":
			return Language.t("BOMB PLANTED")
		"defused":
			return Language.t("BOMB DEFUSED")
		"carrier":
			return Language.t("YOU HAVE THE BOMB") if mine else ""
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
		return [Language.t("ROUND WON" if won else "ROUND LOST"), round_line(team, why), won]
	if kind == "swap":
		return [Language.t("SIDES SWAPPED"), Language.t("attack" if attack_now == my_team else "defend"), true]
	return []
