class_name CtfStatus
extends RefCounted
## #160 HUD text for CTF: the flag rows under the score and the popup for a flag event.
## Static and string-only, so the HUD stays thin and the check can test the wording.


## The rows under the score: only what is not normal. A flag at home says nothing; a carried or dropped one
## does. When you carry it yourself the row tells you what to do: [[text, colour], ...].
static func alerts(g: Node, my_peer: int) -> Array:
	var out: Array = []
	if g.flags.size() != 2:
		return out
	for t in 2:
		var f: Dictionary = g.flags[t]
		if int(f.state) == Objective.AT_HOME:
			continue
		if my_peer != 0 and int(f.carrier) == my_peer:
			out.push_front([Language.t("YOU HAVE THE FLAG: RUN HOME"), HudLayout.POPUP_FRIENDLY])
		else:
			out.append([CTF.status_text(g, t), StandingLine.team_tint(t)])
	return out


## Popup title for a flag event: e.g. "ORANGE FLAG TAKEN", "BLUE SCORES".
static func popup_title(kind: String, flag_team: int) -> String:
	var flag := Language.t(CTF.TEAM_NAMES[clampi(flag_team, 0, 1)])
	match kind:
		"captured":
			return Language.t("%s SCORES") % Language.t(CTF.TEAM_NAMES[1 - clampi(flag_team, 0, 1)])
		"taken":
			return Language.t("%s FLAG TAKEN") % flag
		"dropped":
			return Language.t("%s FLAG DROPPED") % flag
	return Language.t("%s FLAG RETURNED") % flag


## Team of whoever caused the event: the enemy of the flag, except a return (the flag's own team).
static func actor_team(kind: String, flag_team: int) -> int:
	return flag_team if kind == "returned" else 1 - flag_team


## Good news for `my_team`?
static func is_good(kind: String, flag_team: int, my_team: int) -> bool:
	return actor_team(kind, flag_team) == my_team if kind != "dropped" else flag_team == my_team
