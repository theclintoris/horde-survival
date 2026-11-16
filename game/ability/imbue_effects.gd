extends RefCounted
class_name ImbueEffects

# `ElementTable.load_default()` re-reads the JSON on every call. For the slice
# that is one small file per hit; cache the table here when profiling shows the
# read is hot.
static func statuses(element: String, event_kind: String) -> Array[String]:
	var effect := ElementTable.load_default().effect(element, event_kind)
	if effect.has("status"):
		return [str(effect["status"])]
	return []

static func damage_multiplier(element: String, event_kind: String, family: String) -> float:
	var effect := ElementTable.load_default().effect(element, event_kind)
	var bonuses: Dictionary = effect.get("bonus_vs_family", {})
	return float(bonuses.get(family, 1.0))
