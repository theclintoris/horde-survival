extends RefCounted
class_name Healing

const CLEANSED := ["burn", "poison", "chilled"]

static func amount(base: float, heal_mult: float, missing_hp: float) -> float:
	return clampf(base * heal_mult, 0.0, maxf(0.0, missing_hp))

static func cleanses(statuses: Array) -> Array:
	var kept: Array = []
	for status in statuses:
		if not CLEANSED.has(str(status)):
			kept.append(status)
	return kept
