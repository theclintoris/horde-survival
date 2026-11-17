extends RefCounted
class_name CardDeck

const STAT_POOL := ["Damage", "Cast Speed", "Critical Damage", "Critical Chance", "Max HP", "Move Speed"]
const STAT_BASE := {"Damage": 6.0, "Cast Speed": 5.0, "Critical Damage": 12.0, "Critical Chance": 1.0, "Max HP": 6.0, "Move Speed": 2.5}
const DAMAGE_TYPED := ["Damage", "Critical Damage", "Critical Chance"]

static func offers(state: Dictionary, rng: RandomNumberGenerator, event_kinds: Array = ["hit"]) -> Array[Dictionary]:
	assert(STAT_POOL.size() >= 3)
	var offers: Array[Dictionary] = []
	var used_ids: Array[String] = []
	var luck: int = state.get("luck", 0)
	var level: int = state.get("ability_level", 1)
	if level < 15:
		var ability_card := _roll({"id": "ability_arcane_bolt", "kind": "ability", "ability_id": "arcane_bolt"}, luck, rng)
		ability_card["replaces"] = "arcane_bolt"
		ability_card["new_level"] = mini(level + Rarity.ability_levels(int(ability_card["rarity"])), 15)
		ability_card["levels_gained"] = int(ability_card["new_level"]) - level
		offers.append(ability_card)
		used_ids.append(ability_card["id"])
	if level >= 10 and str(state.get("imbue", "")) == "":
		var elements := ImbueEffects.offered_elements(event_kinds)
		if not elements.is_empty():
			var element := elements[rng.randi_range(0, elements.size() - 1)]
			offers.append(_roll({"id": "imbue_" + element.to_lower(), "kind": "imbue", "element": element}, luck, rng))
	while offers.size() < 3:
		var stat: String = STAT_POOL[rng.randi_range(0, STAT_POOL.size() - 1)]
		var id := "stat_" + stat
		if used_ids.has(id):
			continue
		var card := _roll({"id": id, "kind": "stat", "stat": stat, "base": STAT_BASE[stat], "damage_typed": stat in DAMAGE_TYPED}, luck, rng)
		offers.append(card)
		used_ids.append(id)
	return offers

static func _roll(card: Dictionary, luck: int, rng: RandomNumberGenerator) -> Dictionary:
	var rolled := card.duplicate()
	rolled["rarity"] = Rarity.roll(rng, luck)
	rolled["scope"] = "party" if rolled.get("stat", "") == "Exp Gain" else "self"
	return rolled
