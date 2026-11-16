extends RefCounted
class_name AutoPick

# The 30-second timeout fallback. Imbue cards deliberately land in no bucket:
# the player may choose one, but an auto-pick may never spend a choice on an
# element the run cannot take back.
static func choose(offers: Array[Dictionary], state: Dictionary) -> Dictionary:
	var upgrades: Array[Dictionary] = []
	var new_abilities: Array[Dictionary] = []
	var stats: Array[Dictionary] = []
	var ability_id: String = str(state.get("ability_id", "arcane_bolt"))
	var current_level: int = int(state.get("ability_level", 1))
	var slots: int = int(state.get("slots", 4))
	var count: int = int(state.get("ability_count", 1))

	for offer in offers:
		match offer.get("kind", "stat"):
			"ability":
				var replaces := str(offer.get("replaces", ""))
				# Only an upgrade of the ability the build already owns is safe,
				# and the card's new level must beat the build's level. A card
				# trusted to report its own current level could otherwise smuggle
				# a downgrade past this guard.
				if replaces != "" and replaces == ability_id:
					if int(offer.get("new_level", 1)) > current_level:
						upgrades.append(offer)
				elif replaces == "" and count < slots:
					new_abilities.append(offer)
			"stat":
				stats.append(offer)

	for bucket in [upgrades, new_abilities, stats]:
		if not bucket.is_empty():
			return _rarest_then_first(bucket)
	return {}

static func _rarest_then_first(cards: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	for card in cards:
		if best.is_empty() or int(card.get("rarity", 0)) > int(best.get("rarity", 0)):
			best = card
	return best.duplicate(true)
