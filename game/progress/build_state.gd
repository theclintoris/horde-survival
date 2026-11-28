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

## Adds one spell at `level - 1` Strength ranks, seeding the starting level of a
## hand-built build. Cards never pass a level: a learn card carries ranks.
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
			if finalised:
				return
			var learned := str(card.get("ability_id", ""))
			if add_ability(learned) >= 0:
				add_ranks(learned, str(card.get("aspect", "")), int(card.get("ranks", 0)))
		"replace":
			replace_ability(str(card.get("replaces", "")), str(card.get("ability_id", "")))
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

## The aspect ranks a replacement carries: each aspect travels at
## `floor(0.8 x rank)`, and an aspect that floors to zero is dropped. Pure and
## static so a card can price the same arrival the build will deliver.
static func transferred_aspects(entry: Dictionary) -> Dictionary:
	var kept := {}
	var aspects: Dictionary = entry.get("aspects", {})
	for aspect in aspects:
		if not Aspects.is_known(str(aspect)):
			continue
		var ranks := floori(0.8 * float(aspects[aspect]))
		if ranks > 0:
			kept[str(aspect)] = ranks
	return kept

## The level a replacement arrives at: one plus every rank that survived.
static func arriving_level(entry: Dictionary) -> int:
	var arriving := 1
	for ranks in transferred_aspects(entry).values():
		arriving += int(ranks)
	return arriving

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
	var aspects := transferred_aspects(old)
	var arriving := arriving_level(old)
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
	# Entries are copied so a caller can read aspects without mutating the build.
	var held: Array = []
	for entry in abilities:
		held.append((entry as Dictionary).duplicate(true))
	return {"stat_total": stat_total("Damage"), "totals": totals, "luck": luck,
		"ability_id": str(abilities[0]["ability_id"]) if abilities.size() > 0 else "arcane_bolt",
		"ability_level": ability_level, "ability_count": abilities.size(), "slots": slots,
		"imbue": imbue, "abilities": held, "finalised": finalised}

## The wire shape of this build: what a peer needs to draw the same bar.
func ability_rows() -> Array:
	var rows: Array = []
	for entry in abilities:
		var held: Dictionary = entry
		rows.append({
			"ability_id": str(held.get("ability_id", "")),
			"aspects": (held.get("aspects", {}) as Dictionary).duplicate(),
			"imbue": str(held.get("imbue", "")),
			"second_imbue": str(held.get("second_imbue", "")),
		})
	return rows

## Replaces the build from a peer's rows. Anything malformed aborts the whole
## load, so a truncated or hostile frame cannot empty or corrupt a working
## build. Ranks are re-validated here rather than trusted from the wire.
func load_abilities(rows: Array) -> bool:
	var next: Array = []
	for raw in rows:
		if next.size() >= slots:
			break
		if not (raw is Dictionary):
			return false
		var entry: Dictionary = raw
		var id := str(entry.get("ability_id", ""))
		if id.is_empty():
			return false
		var ranks := {}
		var source: Variant = entry.get("aspects", {})
		if source is Dictionary:
			for key in (source as Dictionary).keys():
				var aspect := str(key)
				if not Aspects.is_known(aspect):
					continue
				var value: Variant = (source as Dictionary)[key]
				if not (value is int or value is float):
					continue
				if not is_finite(float(value)):
					continue
				var rank := int(value)
				if rank <= 0:
					continue
				ranks[aspect] = rank
		next.append({
			"ability_id": id,
			"aspects": ranks,
			"imbue": str(entry.get("imbue", "")),
			"second_imbue": str(entry.get("second_imbue", "")),
		})
	if next.is_empty():
		return false
	abilities = next
	imbue = str((next[0] as Dictionary).get("imbue", ""))
	return true
