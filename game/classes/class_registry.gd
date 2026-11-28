extends RefCounted
class_name ClassRegistry

static var _rows: Dictionary = {}

static func load_all(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	var rows := {}
	if parsed is Array:
		for row in parsed:
			rows[str(row.get("id", ""))] = row
	_rows = rows
	return rows

static func get_class_row(id: String) -> Dictionary:
	return _rows.get(id, {}).duplicate(true)

static func innate_bonus(row: Dictionary, level: int) -> Dictionary:
	var party := {}
	for innate in row.get("innates", []):
		if int(innate.get("slot", 0)) == 1:
			party = innate
			break
	if party.is_empty():
		return {}
	var factor := 1.0 if not bool(party.get("scales", true)) else 0.25 + 0.75 * clampf((float(level) - 1.0) / 19.0, 0.0, 1.0)
	var out := party.duplicate(true)
	out["full"] = float(party.get("value", 0.0))
	out["value"] = float(party.get("value", 0.0)) * factor
	out["factor"] = factor
	return out
