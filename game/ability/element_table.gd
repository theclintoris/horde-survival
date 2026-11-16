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

func offered_elements(event_kinds: Array[String]) -> Array[String]:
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
	return rules[element].get(event_kind, {})
