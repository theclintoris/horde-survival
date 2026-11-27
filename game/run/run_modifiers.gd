extends RefCounted
class_name RunModifiers

const CATALOGUE_PATH := "res://run/run_modifiers.json"

# The closed vocabulary every catalogue entry's `kind` must come from. A kind is
# read at one named seam; a scroll that cannot be expressed as a number is still
# labelled with the hook it feeds.
const KINDS: Array[String] = [
	"damage_mult",
	"crit_chance_add",
	"area_mult",
	"cast_speed_mult",
	"spread_radius_mult",
	"chain_count_add",
	"execute_threshold_add",
	"dot_stack_mult",
	"slow_strength_mult",
	"heal_mult",
	"pickup_radius_mult",
	"spawn_rate_mult",
	"on_kill_blink",
	"heal_per_kill",
	"repeat_damage",
	"survive_lethal",
	"status_duration_mult",
	"gold_mult",
	"fifth_cast_repeat",
	"damage_reduction_below_half",
	"overkill_carry",
	"stand_still_slow",
	"culling_mark",
]

var _catalogue: Dictionary = {}
var _entries: Array[Dictionary] = []

func _init() -> void:
	_catalogue = load_catalogue(CATALOGUE_PATH)

static func load_catalogue(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var catalogue: Dictionary = parsed
	return catalogue

static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT

static func validate(catalogue: Dictionary) -> Array:
	var problems: Array = []
	for id in catalogue:
		if typeof(catalogue[id]) != TYPE_DICTIONARY:
			problems.append("%s is not a row" % id)
			continue
		var row: Dictionary = catalogue[id]
		if not KINDS.has(row.get("kind", "")):
			problems.append("%s has unknown kind %s" % [id, str(row.get("kind", ""))])
			continue
		if not _is_number(row.get("value")):
			problems.append("%s has no numeric value" % id)
			continue
		if not _is_number(row.get("tier")):
			problems.append("%s has no numeric tier" % id)
	return problems

func add(id: String) -> bool:
	if has(id):
		return false
	if not _catalogue.has(id):
		return false
	var row: Dictionary = _catalogue[id]
	var entry: Dictionary = row.duplicate(true)
	entry["id"] = id
	_entries.append(entry)
	return true

func add_entry(kind: String, value: float) -> void:
	# An effect the run grants at runtime, with no catalogue row behind it.
	# Unlike `add`, it neither needs nor refuses a kind from KINDS.
	_entries.append({"kind": kind, "value": value})

func merge(other: RunModifiers) -> RunModifiers:
	# A fresh stack holding this stack's entries followed by the other's, so a
	# live blessing can sit on top of the scrolls without either overwriting the
	# other: `mult` composes multiplicatively and `add_total` sums across both.
	var merged := RunModifiers.new()
	for entry in _entries:
		merged._entries.append(entry.duplicate(true))
	if other != null:
		for entry in other._entries:
			merged._entries.append(entry.duplicate(true))
	return merged

func has(id: String) -> bool:
	if id == "":
		return false
	for entry in _entries:
		if entry.get("id", "") == id:
			return true
	return false

func value_of(id: String, field: String, fallback: float) -> float:
	if not has(id):
		return fallback
	var row: Dictionary = _catalogue.get(id, {})
	if not row.has(field):
		return fallback
	return float(row[field])

func mult(kind: String) -> float:
	var total := 1.0
	for entry in _entries:
		if entry["kind"] == kind:
			total *= float(entry["value"])
	return total

func add_total(kind: String) -> float:
	var total := 0.0
	for entry in _entries:
		if entry["kind"] == kind:
			total += float(entry["value"])
	return total

func count(kind: String) -> int:
	var total := 0
	for entry in _entries:
		if entry["kind"] == kind:
			total += 1
	return total

func ids() -> Array:
	var placed: Array = []
	for entry in _entries:
		if entry.has("id"):
			placed.append(entry["id"])
	return placed
