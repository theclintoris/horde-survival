extends RefCounted
class_name Aspects

## The single table of aspects a spell can grow.
##
## Every id here is what a class JSON row lists in its `"aspects"` array; the
## ability's numbers are derived from the ranks the run has put into them. Rows
## without the key fall back to `SHARED`.

const STRENGTH := "strength"
const SPEED := "speed"
const REACH := "reach"
const MULTICAST := "multicast"
const SHIELD := "shield"
const DURATION := "duration"
const REDUCTION := "reduction"

## The three aspects every ordinary row offers. Multicast is never in here: it
## is a legendary-only option authored onto rows that can actually repeat.
const SHARED: Array[String] = [STRENGTH, SPEED, REACH]

const LABELS := {
	STRENGTH: "Strength",
	SPEED: "Speed",
	REACH: "Reach",
	MULTICAST: "Multicast",
	SHIELD: "Shield",
	DURATION: "Duration",
	REDUCTION: "Reduction",
}

const PER_RANK := {
	STRENGTH: 0.08,
	SPEED: 0.06,
	REACH: 0.08,
	MULTICAST: 1.0,
	SHIELD: 0.10,
	DURATION: 0.10,
	REDUCTION: 0.02,
}

const MULTICAST_EMITTERS := ["projectile", "weapon", "nova", "aura", "placed_rune"]

static func label(id: String) -> String:
	return str(LABELS.get(id, ""))

static func per_rank(id: String) -> float:
	return float(PER_RANK.get(id, 0.0))

static func is_known(id: String) -> bool:
	return LABELS.has(id)

static func list_for(row: Dictionary) -> Array[String]:
	var authored: Variant = row.get("aspects", [])
	if authored is Array and not (authored as Array).is_empty():
		var listed: Array[String] = []
		for id in authored:
			listed.append(str(id))
		return listed
	return SHARED.duplicate()

static func expressible(aspect: String, row: Dictionary) -> bool:
	match aspect:
		STRENGTH:
			return _amount(row, "base") > 0.0 or _amount(row, "base_heal") > 0.0
		SPEED:
			return _amount(row, "cooldown") > 0.0
		REACH:
			return _amount(row, "radius") > 0.0 or _amount(row, "range") > 0.0
		SHIELD:
			return _amount(row, "shield") > 0.0
		DURATION:
			return _amount(row, "duration") > 0.0
		REDUCTION:
			return _amount(row, "reduction") > 0.0
		MULTICAST:
			if not str(row.get("emitter", "projectile")) in MULTICAST_EMITTERS:
				return false
			return _amount(row, "base") > 0.0 or _amount(row, "base_heal") > 0.0
	return false

static func _amount(row: Dictionary, key: String) -> float:
	var value: Variant = row.get(key, 0.0)
	if value is float or value is int:
		return float(value)
	return 0.0
