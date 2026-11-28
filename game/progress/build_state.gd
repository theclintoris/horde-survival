extends RefCounted
class_name BuildState

var stats: Dictionary = {}
var abilities: Array = []
var imbue := ""
var slots := 4
var luck := 0
var finalised := false

## Slot zero's derived level, kept for the HUD and the run seams that read it.
## Ranks are the truth: the level is `1 +` every rank the spell holds, so there
## is no setter.
var ability_level: int:
	get:
		return level_of(str(abilities[0]["ability_id"])) if abilities.size() > 0 else 1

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
	if slot_of(id) < 0:
		return -1
	return 1 + spell_ranks(id)

## Every rank on one spell, across all its aspects. A spell never held reads 0.
func spell_ranks(id: String) -> int:
	var slot := slot_of(id)
	if slot < 0:
		return 0
	var total := 0
	var aspects: Dictionary = abilities[slot].get("aspects", {})
	for rank in aspects.values():
		total += int(rank)
	return total

## One aspect's rank on one spell. An unknown spell or aspect reads 0.
func rank_of(id: String, aspect: String) -> int:
	var slot := slot_of(id)
	if slot < 0:
		return 0
	var aspects: Dictionary = abilities[slot].get("aspects", {})
	return int(aspects.get(aspect, 0))

## Every rank of one aspect across the whole build.
func aspect_total(aspect: String) -> int:
	var total := 0
	for entry in abilities:
		var aspects: Dictionary = (entry as Dictionary).get("aspects", {})
		total += int(aspects.get(aspect, 0))
	return total

func is_full() -> bool:
	return abilities.size() >= slots

## Adds one spell to the build at `level - 1` Strength ranks. The rolled starting
## level is the legacy seed a pre-aspect card carried; the draw rolls aspects
## itself later (Task 6).
func add_ability(id: String, level := 1) -> int:
	var held := slot_of(id)
	if held >= 0:
		return held
	if is_full():
		return -1
	var aspects := {}
	if level > 1:
		aspects[Aspects.STRENGTH] = level - 1
	abilities.append({"ability_id": id, "aspects": aspects, "imbue": "", "second_imbue": ""})
	return abilities.size() - 1

## Writes one aspect's rank on a held spell. The rank is clamped at zero so a
## hostile card can never take a spell below its fresh state.
func set_ranks(id: String, aspect: String, rank: int) -> void:
	var slot := slot_of(id)
	if slot < 0:
		return
	var aspects: Dictionary = abilities[slot].get("aspects", {})
	aspects[aspect] = maxi(0, rank)
	abilities[slot]["aspects"] = aspects

## Raises one aspect's rank on a held spell. Unknown aspect ids are ignored, and
## a negative delta clamps the rank at zero instead of going below it.
func add_ranks(id: String, aspect: String, ranks: int) -> void:
	if not Aspects.is_known(aspect):
		return
	if slot_of(id) < 0:
		return
	set_ranks(id, aspect, rank_of(id, aspect) + ranks)

func finalise() -> void:
	finalised = true

func apply(card: Dictionary) -> void:
	match str(card.get("kind", "stat")):
		"aspect":
			# An aspect card only lands on a spell already held: a card naming an
			# unheld spell is a bad offer, not a way to learn it.
			var on := str(card.get("ability_id", ""))
			if slot_of(on) >= 0:
				add_ranks(on, str(card.get("aspect", "")), int(card.get("ranks", 0)))
		"learn":
			var learned := str(card.get("ability_id", ""))
			if add_ability(learned) >= 0:
				add_ranks(learned, str(card.get("aspect", "")), int(card.get("ranks", 0)))
		"replace":
			replace_ability(str(card.get("replaces", "")), str(card.get("ability_id", "")))
		"ability":
			# TODO(Task 6): delete once the draw emits aspect cards. The deck
			# still rolls a derived level (`new_level`); this shim turns it into
			# Strength ranks so the old draw keeps working until it is rewritten.
			var id := str(card.get("ability_id", "arcane_bolt"))
			if slot_of(id) < 0:
				var replaces := str(card.get("replaces", ""))
				if replaces != "":
					if slot_of(replaces) >= 0:
						replace_ability(replaces, id)
				elif not finalised:
					# A new-ability card (CardDeck marks these with an empty
					# `replaces`) takes the next free slot at its rolled level,
					# the same one the card face prints.
					add_ability(id, int(card.get("new_level", 1)))
				return
			var target := level_of(id)
			if card.has("new_level"):
				target = int(card["new_level"])
			else:
				target += Rarity.ability_levels(int(card.get("rarity", 0)))
			var missing := target - level_of(id)
			if missing > 0:
				add_ranks(id, Aspects.STRENGTH, missing)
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

## Swaps one held spell for another in the same slot. Each aspect travels at
## `floor(0.8 x rank)`; the first imbue only survives an arriving level of ten
## and the second one of fifteen, both computed from the ranks that arrived.
func replace_ability(replaces: String, id: String) -> int:
	if finalised:
		return -1
	var slot := slot_of(replaces)
	if slot < 0 or slot_of(id) >= 0:
		return -1
	var old: Dictionary = abilities[slot]
	var aspects := {}
	for aspect in old.get("aspects", {}):
		if not Aspects.is_known(str(aspect)):
			continue
		var kept := floori(0.8 * float(old["aspects"][aspect]))
		if kept > 0:
			aspects[str(aspect)] = kept
	var arriving := 1
	for rank in aspects.values():
		arriving += int(rank)
	var first := str(old.get("imbue", "")) if arriving >= 10 else ""
	var second := str(old.get("second_imbue", "")) if arriving >= 15 else ""
	abilities[slot] = {"ability_id": id, "aspects": aspects, "imbue": first, "second_imbue": second}
	if slot == 0:
		imbue = first
	return arriving

func as_context() -> Dictionary:
	var totals := {}
	for key in stats:
		totals[key] = stat_total(key)
	# TODO(Task 6): the deck still reads a per-entry `level`; mirror the derived
	# level into copies here so the old draw offers the right upgrades until it
	# is rewritten to read aspects.
	var held: Array = []
	for entry in abilities:
		var mirror: Dictionary = (entry as Dictionary).duplicate(true)
		mirror["level"] = level_of(str(entry["ability_id"]))
		held.append(mirror)
	return {"stat_total": stat_total("Damage"), "totals": totals, "luck": luck,
		"ability_id": str(abilities[0]["ability_id"]) if abilities.size() > 0 else "arcane_bolt",
		"ability_level": ability_level, "ability_count": abilities.size(), "slots": slots,
		"imbue": imbue, "abilities": held, "finalised": finalised}
