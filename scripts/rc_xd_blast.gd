class_name RcXdBlast
extends RefCounted
## #317: what the RC-XD does when it goes off: the numbers. The damage and the wall check are StreakBlast's,
## the push is Knockback's. Server authority only; the car's own machine never decides who got hit.

const RADIUS := 8.0
const DAMAGE := 220.0 # 100 HP out to about 4.4 m at the chest. 140 / 4.5 m only killed at their feet.


## Same rules as the grenade: no teammates, the driver can still hurt their own pawn.
func blast(car: RcXd, pos: Vector3) -> void:
	StreakBlast.hit(car.owner_peer, car.owner_team, pos, RADIUS, DAMAGE, &"rcxd")
	Knockback.blast(pos, RADIUS, Knockback.RCXD_POWER, car.owner_peer, car.owner_team, car)


func reaches(_car: RcXd, pos: Vector3, p: Player) -> bool:
	return StreakBlast.reaches(pos, p)
