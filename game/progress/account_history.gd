extends RefCounted
class_name AccountHistory

## An account streak follows every completed run. A character streak follows
## that character's own results, so switching characters does not reset it.
const COUNT_FIELDS := [
	"runs", "wins", "kills", "level_ups", "highest_level", "current_streak",
	"best_streak", "gold_earned", "most_kills",
]
const TIME_FIELDS := ["seconds_played", "longest_run"]
const MAX_TOTAL := 9_000_000_000_000.0

var _account: Dictionary = {}
var _characters: Dictionary = {}

func record(class_id: String, won: bool, seconds: float, level: int, gold: int, score: Dictionary) -> void:
	if class_id.is_empty():
		return
	var normalized := RunScore.validated(score)
	_account = _with_run(_account, won, seconds, level, gold, normalized)
	_characters[class_id] = _with_run(_characters.get(class_id, {}), won, seconds, level, gold, normalized)

func totals(class_id := "") -> Dictionary:
	return _validated(_account if class_id.is_empty() else _characters.get(class_id))

func to_dict() -> Dictionary:
	return {"account": _account, "characters": _characters}

func load_data(raw: Variant) -> void:
	_account = {}
	_characters = {}
	if not raw is Dictionary:
		return
	_account = _validated(raw.get("account"))
	var characters: Variant = raw.get("characters")
	if characters is Dictionary:
		for class_id in characters:
			if class_id is String and not class_id.is_empty() and characters[class_id] is Dictionary:
				_characters[class_id] = _validated(characters[class_id])

func _with_run(old: Dictionary, won: bool, seconds: float, level: int, gold: int, score: Dictionary) -> Dictionary:
	var row := _validated(old)
	var kills := int(score["kills"])
	seconds = _number(seconds)
	row["runs"] += 1
	row["wins"] += int(won)
	row["kills"] += kills
	row["most_kills"] = maxi(row["most_kills"], kills)
	row["level_ups"] += maxi(0, level - 1)
	row["highest_level"] = maxi(row["highest_level"], level)
	row["current_streak"] = int(row["current_streak"]) + 1 if won else 0
	row["best_streak"] = maxi(row["best_streak"], row["current_streak"])
	row["seconds_played"] += seconds
	row["longest_run"] = maxf(row["longest_run"], seconds)
	row["gold_earned"] += maxi(0, gold)
	for metric: StringName in RunScore.FIELDS:
		var key := String(metric)
		row[key] += score[metric]
	return row

static func _validated(raw: Variant) -> Dictionary:
	var data: Dictionary = raw if raw is Dictionary else {}
	var row := {}
	for key: String in COUNT_FIELDS:
		row[key] = int(_number(data.get(key)))
	for key: String in TIME_FIELDS:
		row[key] = _number(data.get(key))
	for metric: StringName in RunScore.FIELDS:
		var key := String(metric)
		row[key] = _number(data.get(key))
	return row

static func _number(value: Variant) -> float:
	return clampf(float(value), 0.0, MAX_TOTAL) if CoopProtocol.is_number(value) else 0.0
