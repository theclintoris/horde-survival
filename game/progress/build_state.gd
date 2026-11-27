extends RefCounted
class_name BuildState

var stats: Dictionary = {}
var abilities: Array = []
var imbue := ""
var slots := 4
var luck := 0
var finalised := false

var ability_level: int:
	get:
		return int(abilities[0]["level"]) if abilities.size() > 0 else 1
	set(value):
		if abilities.size() > 0:
			abilities[0]["level"] = clampi(value, 1, 15)

func _init() -> void:
	add_ability("arcane_bolt")

func stat_total(name: String) -> float:
	return float(stats.get(name, 0.0))

func slot_of(id: String) -> int:
	for i in abilities.size():
		if str(abilities[i]["ability_id"]) == id:
			return i
	return -1

func level_of(id: String) -> int:
	var slot := slot_of(id)
	if slot < 0:
		return -1
	return int(abilities[slot]["level"])

func is_full() -> bool:
	return abilities.size() >= slots

func add_ability(id: String, level := 1) -> int:
	var held := slot_of(id)
	if held >= 0:
		return held
	if is_full():
		return -1
	abilities.append({"ability_id": id, "level": maxi(1, level), "imbue": "", "second_imbue": ""})
	return abilities.size() - 1

func finalise() -> void:
	finalised = true

func apply(card: Dictionary) -> void:
	match card.get("kind", "stat"):
		"ability":
			var id := str(card.get("ability_id", "arcane_bolt"))
			var slot := slot_of(id)
			if slot < 0:
				var replaces := str(card.get("replaces", ""))
				if replaces != "":
					if slot_of(replaces) >= 0:
						replace_ability(replaces, id, level_of(replaces))
				elif not finalised:
					# A new-ability card (CardDeck marks these with an empty
					# `replaces`) takes the next free slot at its rolled level,
					# the same one the card face prints.
					add_ability(id, int(card.get("new_level", 1)))
				return
			var level := int(abilities[slot]["level"])
			if card.has("new_level"):
				level = int(card["new_level"])
			else:
				level += Rarity.ability_levels(int(card.get("rarity", 0)))
			abilities[slot]["level"] = mini(level, 15)
		"imbue":
			if imbue == "":
				imbue = str(card.get("element", ""))
				abilities[0]["imbue"] = imbue
		_:
			var stat_name := str(card.get("stat", ""))
			if stat_name == "":
				return
			stats[stat_name] = stat_total(stat_name) + Rarity.value_for(card)
			if stat_name == "Luck":
				luck = int(stats[stat_name])

func replace_ability(replaces: String, id: String, level: int) -> int:
	if finalised:
		return -1
	var slot := slot_of(replaces)
	if slot < 0 or slot_of(id) >= 0:
		return -1
	var arriving := maxi(1, level - ceili(0.2 * float(level)))
	var old: Dictionary = abilities[slot]
	var first := str(old.get("imbue", "")) if arriving >= 10 else ""
	var second := str(old.get("second_imbue", "")) if arriving >= 15 else ""
	abilities[slot] = {"ability_id": id, "level": arriving, "imbue": first, "second_imbue": second}
	if slot == 0:
		imbue = first
	return arriving

func as_context() -> Dictionary:
	var totals := {}
	for key in stats:
		totals[key] = stat_total(key)
	return {"stat_total": stat_total("Damage"), "totals": totals, "luck": luck,
		"ability_id": str(abilities[0]["ability_id"]) if abilities.size() > 0 else "arcane_bolt",
		"ability_level": ability_level, "ability_count": abilities.size(), "slots": slots,
		"imbue": imbue, "abilities": abilities, "finalised": finalised}
