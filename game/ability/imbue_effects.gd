extends RefCounted
class_name ImbueEffects

static var _table := ElementTable.load_default()

static func effect(element: String, event_kind: String) -> Dictionary:
	return _table.effect(element, event_kind)

static func offered_elements(event_kinds: Array) -> Array[String]:
	return _table.offered_elements(event_kinds)

static func statuses(element: String, event_kind: String) -> Array[String]:
	var rule := effect(element, event_kind)
	if rule.has("status"):
		return [str(rule["status"])]
	return []

static func damage_multiplier(element: String, event_kind: String, family: String) -> float:
	var rule := effect(element, event_kind)
	var bonuses: Dictionary = rule.get("bonus_vs_family", {})
	return float(bonuses.get(family, 1.0))
