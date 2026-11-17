extends RefCounted
class_name XpPool

var level := 1
var experience := 0.0
var _curve_scale: float

func _init(curve_scale: float = 1.0) -> void:
	_curve_scale = curve_scale if curve_scale > 0.0 and is_finite(curve_scale) else 1.0

static func xp_to_next(current_level: int) -> float:
	return 10.0 + 8.0 * float(current_level - 1)

func next_threshold() -> float:
	return xp_to_next(level) * _curve_scale

func add(amount: float) -> int:
	experience += amount
	var earned := 0
	while experience >= next_threshold():
		experience -= next_threshold()
		level += 1
		earned += 1
	return earned
