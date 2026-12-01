extends RefCounted
class_name CardDeck

const STAT_POOL := ["Damage", "Cast Speed", "Critical Damage", "Critical Chance", "Max HP", "Move Speed"]
const STAT_BASE := {"Damage": 6.0, "Cast Speed": 5.0, "Critical Damage": 12.0, "Critical Chance": 1.0, "Max HP": 6.0, "Move Speed": 2.5}
const DAMAGE_TYPED := ["Damage", "Critical Damage", "Critical Chance"]

const CARDS_PER_SCREEN := 4
const SPELL_CARDS := 2
const NEW_SPELL_CHANCE := 0.25

## These emitters read the grown circle, so Reach previews `radius` for them.
## Every other row emits at `cast_range()`, whose default is the flat 14 m.
const AREA_EMITTERS := ["weapon", "nova", "aura", "barrier", "placed_rune", "revive"]

## Draws one level-up screen: four cards, two of them spell cards (aspects of
## spells the build already holds, or one new-spell card on a 25% roll) and two
## distinct stat cards. Every offered card can be applied exactly as printed,
## so a spell card never names a spell the build does not hold. Banished ids
## never appear; a screen that runs out of spell candidates is padded with
## extra distinct stat cards, never with a duplicate.
static func level_up(state: Dictionary, rng: RandomNumberGenerator, event_kinds: Array = ["hit"], pool: Array = [], class_id := "wizard", banished: Array = []) -> Array[Dictionary]:
	assert(STAT_POOL.size() >= CARDS_PER_SCREEN)
	var luck: int = int(state.get("luck", 0))
	var held: Array = state.get("abilities", [])
	var slots: int = int(state.get("slots", 4))
	var finalised: bool = bool(state.get("finalised", false))
	var banned := {}
	for id in banished:
		banned[str(id)] = true
	var cards: Array[Dictionary] = []
	var used := {}

	# An imbue is the only spell card on its screen and takes one of the two
	# spell slots, so the other three slots are stats.
	if int(state.get("ability_level", 1)) >= 10 and str(state.get("imbue", "")) == "":
		var elements := ImbueEffects.offered_elements(event_kinds)
		if not elements.is_empty():
			var element := str(elements[rng.randi_range(0, elements.size() - 1)])
			var imbue_id := "imbue_" + element.to_lower()
			if not banned.has(imbue_id):
				cards.append(_roll({"id": imbue_id, "kind": "imbue", "element": element}, luck, rng))
				used[imbue_id] = true
				_fill_stats(cards, used, banned, luck, rng)
				return cards

	if not finalised and rng.randf() < NEW_SPELL_CHANCE:
		var fresh := _new_spell_card(held, slots, pool, class_id, luck, rng, banned)
		if not fresh.is_empty():
			cards.append(fresh)
			used[str(fresh["id"])] = true

	while cards.size() < SPELL_CARDS:
		var aspect := _aspect_card(held, class_id, luck, rng, used, banned)
		if aspect.is_empty():
			break
		cards.append(aspect)
		used[str(aspect["id"])] = true

	_fill_stats(cards, used, banned, luck, rng)
	return cards

## Rolls the one new-spell card of the screen: a learn while a slot is free,
## or a replacement once the build is full. Empty when the pool holds nothing
## unowned, or when every card it could make is banished.
static func _new_spell_card(held: Array, slots: int, pool: Array, class_id: String, luck: int, rng: RandomNumberGenerator, banned: Dictionary) -> Dictionary:
	var owned := {}
	for entry in held:
		owned[str((entry as Dictionary).get("ability_id", ""))] = true
	var unowned: Array = []
	for raw in pool:
		var id := str(raw)
		if id == "" or owned.has(id):
			continue
		unowned.append(id)
	if unowned.is_empty():
		return {}
	if held.size() < slots:
		var learnable: Array = []
		for id in unowned:
			if not banned.has("learn_" + str(id)):
				learnable.append(id)
		if learnable.is_empty():
			return {}
		var learned: String = str(learnable[rng.randi_range(0, learnable.size() - 1)])
		var row := ClassKit.row(class_id, learned)
		var signature := Aspects.STRENGTH
		for listed in Aspects.list_for(row):
			if Aspects.is_known(str(listed)):
				signature = str(listed)
				break
		var rarity := Rarity.roll(rng, luck)
		return _rolled({"id": "learn_" + learned, "kind": "learn", "ability_id": learned,
			"ability_name": str(row.get("name", learned)), "aspect": signature,
			"ranks": Rarity.learn_ranks(rarity)}, rarity)
	var replaceable: Array = []
	for entry in held:
		var held_id := str((entry as Dictionary).get("ability_id", ""))
		for arrival in unowned:
			if not banned.has("replace_%s_%s" % [held_id, arrival]):
				replaceable.append([entry, str(arrival)])
	if replaceable.is_empty():
		return {}
	var pair: Array = replaceable[rng.randi_range(0, replaceable.size() - 1)]
	var leaving: Dictionary = pair[0]
	var arrival_id: String = str(pair[1])
	var leaving_id := str(leaving.get("ability_id", ""))
	var rarity := Rarity.roll(rng, luck)
	return _rolled({"id": "replace_%s_%s" % [leaving_id, arrival_id], "kind": "replace",
		"ability_id": arrival_id,
		"ability_name": str(ClassKit.row(class_id, arrival_id).get("name", arrival_id)),
		"replaces": leaving_id,
		"replaces_name": str(ClassKit.row(class_id, leaving_id).get("name", leaving_id)),
		"new_level": BuildState.arriving_level(leaving)}, rarity)

## Rolls one aspect card off a held spell. The rarity is rolled once and drives
## both the rank it adds and whether multicast (legendary-only) is a candidate.
static func _aspect_card(held: Array, class_id: String, luck: int, rng: RandomNumberGenerator, used: Dictionary, banned: Dictionary) -> Dictionary:
	var rarity := Rarity.roll(rng, luck)
	var candidates: Array = []
	for entry in held:
		var spell_id := str((entry as Dictionary).get("ability_id", ""))
		var row := ClassKit.row(class_id, spell_id)
		if row.is_empty():
			continue
		for listed in Aspects.list_for(row):
			var aspect := str(listed)
			if not Aspects.is_known(aspect):
				continue
			if aspect == Aspects.MULTICAST and rarity != 4:
				continue
			var id := "aspect_%s_%s" % [spell_id, aspect]
			if used.has(id) or banned.has(id):
				continue
			candidates.append({"ability_id": spell_id, "aspect": aspect, "row": row})
	if candidates.is_empty():
		return {}
	var pick: Dictionary = candidates[rng.randi_range(0, candidates.size() - 1)]
	var before_rank := 0
	for entry in held:
		if str((entry as Dictionary).get("ability_id", "")) == str(pick["ability_id"]):
			var ranks: Dictionary = (entry as Dictionary).get("aspects", {})
			before_rank = int(ranks.get(pick["aspect"], 0))
			break
	var ranks_added := Rarity.aspect_ranks(rarity)
	var row: Dictionary = pick["row"]
	var values := _aspect_values(row, str(pick["aspect"]), before_rank, before_rank + ranks_added)
	return _rolled({"id": "aspect_%s_%s" % [pick["ability_id"], pick["aspect"]], "kind": "aspect",
		"ability_id": pick["ability_id"], "ability_name": str(row.get("name", pick["ability_id"])),
		"aspect": pick["aspect"], "ranks": ranks_added,
		"field": values["field"], "before": values["before"], "after": values["after"]}, rarity)

## The number a card will change, computed from the class row and the rank step
## so CardText can print the before/after without re-deriving any game maths.
## Speed is multiplicative and floors at the ability's 0.05 s cadence; the other
## aspects grow from the row's authored amount, and reduction caps at 50%.
static func _aspect_values(row: Dictionary, aspect: String, before_rank: int, after_rank: int) -> Dictionary:
	if aspect == Aspects.STRENGTH:
		# A row authors one damage number: `base`, or `base_heal` on heal-only
		# rows. Presence decides the label, not the value, so a row with neither
		# key cannot masquerade as healing zero.
		var is_heal := row.has("base_heal") and not row.has("base")
		var amount := float(row.get("base_heal" if is_heal else "base", 0.0))
		var field := "heal" if is_heal else "base"
		return {"field": field, "before": amount * _growth(aspect, before_rank), "after": amount * _growth(aspect, after_rank)}
	if aspect == Aspects.SPEED:
		var cooldown := float(row.get("cooldown", 0.0))
		var step := 1.0 - Aspects.per_rank(Aspects.SPEED)
		return {"field": "cooldown",
			"before": 0.0 if cooldown <= 0.0 else maxf(0.05, cooldown * pow(step, float(before_rank))),
			"after": 0.0 if cooldown <= 0.0 else maxf(0.05, cooldown * pow(step, float(after_rank)))}
	if aspect == Aspects.REACH:
		if str(row.get("emitter", "")) in AREA_EMITTERS:
			var area := float(row.get("radius", 0.0))
			return {"field": "area", "before": area * _growth(aspect, before_rank), "after": area * _growth(aspect, after_rank)}
		var range_m := float(row.get("range", 14.0))
		return {"field": "range", "before": range_m * _growth(aspect, before_rank), "after": range_m * _growth(aspect, after_rank)}
	if aspect == Aspects.MULTICAST:
		return {"field": "targets", "before": 1.0 + float(before_rank), "after": 1.0 + float(after_rank)}
	if aspect == Aspects.SHIELD:
		var shield := float(row.get("shield", 0.0))
		return {"field": "shield", "before": shield * _growth(aspect, before_rank), "after": shield * _growth(aspect, after_rank)}
	if aspect == Aspects.DURATION:
		var duration := float(row.get("duration", 0.0))
		return {"field": "duration", "before": duration * _growth(aspect, before_rank), "after": duration * _growth(aspect, after_rank)}
	var reduction := float(row.get("reduction", 0.0))
	var per_rank := Aspects.per_rank(aspect)
	return {"field": "reduction",
		"before": minf(0.50, reduction + per_rank * float(before_rank)),
		"after": minf(0.50, reduction + per_rank * float(after_rank))}

static func _growth(aspect: String, rank: int) -> float:
	return 1.0 + Aspects.per_rank(aspect) * float(rank)

static func _fill_stats(cards: Array[Dictionary], used: Dictionary, banned: Dictionary, luck: int, rng: RandomNumberGenerator) -> void:
	while cards.size() < CARDS_PER_SCREEN:
		var candidates: Array = []
		for stat in STAT_POOL:
			var id := "stat_" + str(stat)
			if used.has(id) or banned.has(id):
				continue
			candidates.append(str(stat))
		if candidates.is_empty():
			# A banished-out category shrinks the screen rather than duplicating
			# a card or resurrecting a banished one.
			return
		var stat: String = str(candidates[rng.randi_range(0, candidates.size() - 1)])
		var id := "stat_" + stat
		cards.append(_roll({"id": id, "kind": "stat", "stat": stat, "base": STAT_BASE[stat], "damage_typed": stat in DAMAGE_TYPED}, luck, rng))
		used[id] = true

static func _roll(card: Dictionary, luck: int, rng: RandomNumberGenerator) -> Dictionary:
	return _rolled(card, Rarity.roll(rng, luck))

static func _rolled(card: Dictionary, rarity: int) -> Dictionary:
	var rolled := card.duplicate()
	rolled["rarity"] = rarity
	rolled["scope"] = "party" if rolled.get("stat", "") == "Exp Gain" else "self"
	return rolled
