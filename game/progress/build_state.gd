extends RefCounted
class_name BuildState

var stats: Dictionary = {}
var ability_level := 1
var imbue := ""
var slots := 4
var ability_count := 1
var luck := 0

func stat_total(name: String) -> float:
	return float(stats.get(name, 0.0))

func apply(card: Dictionary) -> void:
	match card.get("kind", "stat"):
		"ability":
			if str(card.get("ability_id", "arcane_bolt")) != "arcane_bolt":
				return
			if card.has("new_level"):
				ability_level = int(card["new_level"])
			else:
				ability_level += Rarity.ability_levels(int(card.get("rarity", 0)))
			ability_level = mini(ability_level, 15)
		"imbue":
			if imbue == "":
				imbue = str(card.get("element", ""))
		_:
			var stat_name := str(card.get("stat", ""))
			if stat_name == "":
				return
			stats[stat_name] = stat_total(stat_name) + Rarity.value_for(card)
			if stat_name == "Luck":
				luck = int(stats[stat_name])

func as_context() -> Dictionary:
	var totals := {}
	for key in stats:
		totals[key] = stat_total(key)
	return {"stat_total": stat_total("Damage"), "totals": totals, "luck": luck,
		"ability_id": "arcane_bolt", "ability_level": ability_level,
		"ability_count": ability_count, "slots": slots, "imbue": imbue}
