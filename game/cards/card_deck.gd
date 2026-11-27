extends RefCounted
class_name CardDeck

const STAT_POOL := ["Damage", "Cast Speed", "Critical Damage", "Critical Chance", "Max HP", "Move Speed"]
const STAT_BASE := {"Damage": 6.0, "Cast Speed": 5.0, "Critical Damage": 12.0, "Critical Chance": 1.0, "Max HP": 6.0, "Move Speed": 2.5}
const DAMAGE_TYPED := ["Damage", "Critical Damage", "Critical Chance"]

static func offers(state: Dictionary, rng: RandomNumberGenerator, event_kinds: Array = ["hit"], pool: Array = []) -> Array[Dictionary]:
	assert(STAT_POOL.size() >= 3)
	var offers: Array[Dictionary] = []
	var used_ids: Array[String] = []
	var luck: int = state.get("luck", 0)
	var level: int = state.get("ability_level", 1)
	var ability_card := _ability_offer(state, pool, luck, rng)
	if not ability_card.is_empty():
		offers.append(ability_card)
		used_ids.append(str(ability_card["id"]))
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

static func _ability_offer(state: Dictionary, pool: Array, luck: int, rng: RandomNumberGenerator) -> Dictionary:
	var candidates: Array = pool if not pool.is_empty() else state.get("pool", ["arcane_bolt"])
	var held: Array = state.get("abilities", [])
	if held.is_empty():
		held = [{"ability_id": str(state.get("ability_id", "arcane_bolt")), "level": int(state.get("ability_level", 1))}]
	var owned := {}
	var upgradable: Array = []
	for entry in held:
		var id := str(entry.get("ability_id", ""))
		owned[id] = true
		if int(entry.get("level", 1)) < 15:
			upgradable.append(id)
	var fresh: Array = []
	for id in candidates:
		if not owned.has(str(id)):
			fresh.append(str(id))
	var has_room: bool = held.size() < int(state.get("slots", 4))
	var make_new := has_room and not fresh.is_empty() and (upgradable.is_empty() or rng.randf() < 0.5)
	if make_new:
		var id: String = str(fresh[rng.randi_range(0, fresh.size() - 1)])
		var card := _roll({"id": "ability_" + id, "kind": "ability", "ability_id": id}, luck, rng)
		card["replaces"] = ""
		card["new_level"] = Rarity.ability_levels(int(card["rarity"]))
		card["levels_gained"] = int(card["new_level"])
		return card
	# All four slots taken: a replacement competes with an upgrade while the
	# build is still open and the hero's pool holds something new to bring in.
	var make_replacement := not has_room and not bool(state.get("finalised", false)) and not fresh.is_empty() and not upgradable.is_empty() and rng.randf() < 0.5
	if make_replacement:
		var arrival: String = str(fresh[rng.randi_range(0, fresh.size() - 1)])
		var leaving: Dictionary = held[rng.randi_range(0, held.size() - 1)]
		var leaving_id := str(leaving.get("ability_id", ""))
		var leaving_level := int(leaving.get("level", 1))
		var replacement := _roll({"id": "ability_" + arrival, "kind": "ability", "ability_id": arrival}, luck, rng)
		replacement["replaces"] = leaving_id
		replacement["new_level"] = maxi(1, leaving_level - ceili(0.2 * float(leaving_level)))
		replacement["levels_gained"] = int(replacement["new_level"])
		return replacement
	if upgradable.is_empty():
		return {}
	var target: String = str(upgradable[rng.randi_range(0, upgradable.size() - 1)])
	var level: int = 1
	for entry in held:
		if str(entry.get("ability_id", "")) == target:
			level = int(entry.get("level", 1))
	var upgrade := _roll({"id": "ability_" + target, "kind": "ability", "ability_id": target}, luck, rng)
	upgrade["replaces"] = target
	upgrade["new_level"] = mini(level + Rarity.ability_levels(int(upgrade["rarity"])), 15)
	upgrade["levels_gained"] = int(upgrade["new_level"]) - level
	return upgrade

static func _roll(card: Dictionary, luck: int, rng: RandomNumberGenerator) -> Dictionary:
	var rolled := card.duplicate()
	rolled["rarity"] = Rarity.roll(rng, luck)
	rolled["scope"] = "party" if rolled.get("stat", "") == "Exp Gain" else "self"
	return rolled
