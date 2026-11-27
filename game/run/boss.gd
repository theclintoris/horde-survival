extends RefCounted
class_name Boss

var hp_fraction := 1.0
var _def: Dictionary = {}

func configure(def: Dictionary) -> void:
	_def = def.duplicate(true)

func phase() -> int:
	if hp_fraction > 0.66:
		return 1
	if hp_fraction > 0.33:
		return 2
	return 3

func immune_to_execute() -> bool:
	return true

func abilities() -> Array:
	var unique: Array = _def.get("unique", [])
	var shared: Array = _def.get("shared", [])
	return unique + shared

func name() -> String:
	return str(_def.get("name", ""))

func hp_multiplier() -> float:
	return float(_def.get("hp_multiplier", 1.0))

func element() -> String:
	return str(_def.get("element", ""))
