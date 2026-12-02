extends RefCounted
class_name RunScore

const FIELDS := [&"damage_dealt", &"damage_received", &"healing_given", &"healing_received"]
const MAX_WIRE_VALUE := 1_000_000_000.0

var _players: Dictionary = {}
var _kills: Dictionary = {}
var _ability_damage: Dictionary = {}

func add_damage(id: int, ability_id: String, amount: float, lethal := false) -> void:
	if id <= 0 or amount <= 0.0 or not is_finite(amount):
		return
	add(id, &"damage_dealt", amount)
	if lethal:
		_kills[id] = int(_kills.get(id, 0)) + 1
	if not _ability_damage.has(id):
		_ability_damage[id] = {}
	var abilities: Dictionary = _ability_damage[id]
	var key := ability_id if not ability_id.is_empty() else "other"
	abilities[key] = float(abilities.get(key, 0.0)) + amount

func add(id: int, field: StringName, amount: float) -> void:
	if id <= 0 or amount <= 0.0 or not is_finite(amount):
		return
	if not _players.has(id):
		_players[id] = {}
	var row: Dictionary = _players[id]
	row[field] = float(row.get(field, 0.0)) + amount

func forget_member(id: int) -> void:
	_players.erase(id)
	_ability_damage.erase(id)
	_kills.erase(id)

func row_for(id: int) -> Dictionary:
	var row: Dictionary = _players.get(id, {}).duplicate()
	row["abilities"] = _ability_damage.get(id, {})
	row["kills"] = _kills.get(id, 0)
	return validated(row)

static func validated(raw: Variant) -> Dictionary:
	var row := {}
	for field: StringName in FIELDS:
		var value: Variant = raw.get(field) if raw is Dictionary else null
		row[field] = clampf(float(value), 0, MAX_WIRE_VALUE) if CoopProtocol.is_number(value) else 0.0
	var kills: Variant = raw.get("kills") if raw is Dictionary else null
	row["kills"] = int(clampf(float(kills), 0.0, MAX_WIRE_VALUE)) if CoopProtocol.is_number(kills) else 0
	var abilities := {}
	var values: Variant = raw.get("abilities") if raw is Dictionary else null
	if values is Dictionary:
		for key in values:
			if abilities.size() >= 128:
				break
			if key is String and key.length() <= 64 and CoopProtocol.is_number(values[key]):
				abilities[key] = clampf(float(values[key]), 0.0, MAX_WIRE_VALUE)
	row["abilities"] = abilities
	return row
