extends RefCounted
class_name DraftActions

const KINDS := ["reroll", "banish", "lock"]

var _charges := {"reroll": 0, "banish": 0, "lock": 0}
var _banished := {}
var _locked: Array = []

func bind(reroll: int, banish: int, lock: int) -> void:
	_charges = {"reroll": maxi(0, reroll), "banish": maxi(0, banish), "lock": maxi(0, lock)}

func can(kind: String) -> bool:
	return KINDS.has(kind) and int(_charges.get(kind, 0)) > 0

func spend(kind: String) -> bool:
	if not can(kind):
		return false
	_charges[kind] = int(_charges[kind]) - 1
	return true

func banish_id(id: String) -> void:
	_banished[id] = true

func is_banished(id: String) -> bool:
	return _banished.has(id)

## Every id banished this run, sorted so the draw is deterministic for a seed.
func banished_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in _banished:
		ids.append(str(id))
	ids.sort()
	return ids

func set_locked(offers: Array) -> void:
	_locked = offers.duplicate(true)

func locked_offers() -> Array:
	return _locked

func take_locked() -> Array:
	var taken := _locked
	_locked = []
	return taken

func finalise(build: BuildState) -> void:
	build.finalise()
