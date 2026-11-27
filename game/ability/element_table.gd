extends RefCounted
class_name ElementTable

const EVENT_KINDS := ["hit", "heal", "summon", "aura_tick", "barrier_break"]

var rules: Dictionary = {}

static func load_default() -> ElementTable:
	return load_from("res://ability/data/elements.json")

static func load_from(path: String) -> ElementTable:
	var table := ElementTable.new()
	var file := FileAccess.open(path, FileAccess.READ)
	table.rules = JSON.parse_string(file.get_as_text())
	return table

# `Array`, not `Array[String]`: a caller holding an untyped array would otherwise
# abort at runtime with "does not have the same element type as the expected typed array argument".
func offered_elements(event_kinds: Array) -> Array[String]:
	var offered: Array[String] = []
	for element in rules:
		for kind in event_kinds:
			if rules[element].has(kind):
				offered.append(element)
				break
	offered.sort()
	return offered

func effect(element: String, event_kind: String) -> Dictionary:
	if not rules.has(element):
		return {}
	var per_element: Dictionary = rules[element]
	if not per_element.has(event_kind):
		return {}
	var rule: Dictionary = per_element[event_kind]
	return rule.duplicate(true)
