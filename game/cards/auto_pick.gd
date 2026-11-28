extends RefCounted
class_name AutoPick

# The 30-second timeout fallback. An aspect card only grows a spell the build
# already owns, so it is always safe. A learn is safe only with a free slot. A
# replace or an imbue spends something the run cannot take back, so they land in
# no bucket and an auto-pick never chooses one.
static func choose(offers: Array[Dictionary], state: Dictionary) -> Dictionary:
	var aspects: Array[Dictionary] = []
	var learns: Array[Dictionary] = []
	var stats: Array[Dictionary] = []
	var slots: int = int(state.get("slots", 4))
	var count: int = int(state.get("ability_count", 0))

	for offer in offers:
		match str(offer.get("kind", "stat")):
			"aspect":
				aspects.append(offer)
			"learn":
				if count < slots:
					learns.append(offer)
			"stat":
				stats.append(offer)

	for bucket in [aspects, learns, stats]:
		if not bucket.is_empty():
			return _rarest_then_first(bucket)
	return {}

static func _rarest_then_first(cards: Array[Dictionary]) -> Dictionary:
	var best: Dictionary = {}
	for card in cards:
		if best.is_empty() or int(card.get("rarity", 0)) > int(best.get("rarity", 0)):
			best = card
	return best.duplicate(true)
