extends RefCounted
class_name XpPool

var level := 1
var experience := 0.0

static func xp_to_next(current_level: int) -> float:
	return 10.0 + 8.0 * float(current_level - 1)

func add(amount: float) -> int:
	experience += amount
	var earned := 0
	while experience >= xp_to_next(level):
		experience -= xp_to_next(level)
		level += 1
		earned += 1
	return earned
