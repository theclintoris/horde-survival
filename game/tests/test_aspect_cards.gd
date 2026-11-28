extends TestCase

## The level-up deck: four cards, two of them spells and two distinct stats.
## Spell cards name the spell they grow, and a new spell only arrives on a 25%
## roll - as a learn while the build has room, or a replace once it is full.

const SPELL_KINDS := ["aspect", "learn", "replace"]

func _rng(seed_value := 7) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _pool() -> Array:
	var ids: Array = []
	for row in ClassKit.rows_for("wizard"):
		ids.append(str(row["id"]))
	return ids

func _state(ids: Array = ["arcane_bolt"]) -> Dictionary:
	var held: Array = []
	for id in ids:
		held.append({"ability_id": str(id), "aspects": {}, "imbue": "", "second_imbue": ""})
	return {"stat_total": 0.0, "totals": {}, "luck": 0, "ability_id": "arcane_bolt",
		"ability_level": 1, "ability_count": held.size(), "slots": 4, "imbue": "",
		"abilities": held, "finalised": false}

func _cards(state: Dictionary, seed_value: int, banished: Array = []) -> Array[Dictionary]:
	return CardDeck.level_up(state, _rng(seed_value), ["hit"], _pool(), "wizard", banished)

func test_a_screen_is_always_four_cards() -> void:
	var cards := _cards(_state(), 7)
	assert_eq(cards.size(), 4, "four cards per level-up")

func test_two_cards_are_spells_and_two_are_stat() -> void:
	var cards := _cards(_state(), 7)
	var spells := 0
	var stats := 0
	for card in cards:
		if SPELL_KINDS.has(str(card.get("kind", ""))):
			spells += 1
		else:
			assert_eq(str(card.get("kind", "")), "stat", "the other cards are stat cards")
			stats += 1
	assert_eq(spells, 2, "two spell cards")
	assert_eq(stats, 2, "two stat cards")

func test_no_card_id_repeats() -> void:
	var seen := {}
	for card in _cards(_state(), 7):
		var id := str(card.get("id", ""))
		assert_true(not seen.has(id), "distinct id " + id)
		seen[id] = true

func test_an_aspect_card_names_the_spell_it_grows() -> void:
	var cards := _cards(_state(), 7)
	var found := false
	for card in cards:
		if str(card.get("kind", "")) != "aspect":
			continue
		found = true
		var spell_id := str(card.get("ability_id", ""))
		var row := ClassKit.row("wizard", spell_id)
		assert_true(not row.is_empty(), "the aspect names a held wizard spell")
		assert_eq(str(card.get("ability_name", "")), str(row["name"]), "the spell's name")
		assert_true(Aspects.list_for(row).has(str(card.get("aspect", ""))), "the row authors the aspect")
		assert_true(int(card.get("ranks", 0)) >= 1, "an aspect card always grows a rank")
	assert_true(found, "an aspect card turns up")

func test_multicast_only_arrives_legendary() -> void:
	# Luck leans the rarity table towards legendary; the fixed seed range is
	# deterministic, and the final assertion keeps the claim non-vacuous.
	var state := _state()
	state["luck"] = 20
	var seen := 0
	for seed_value in range(0, 200):
		for card in _cards(state, seed_value):
			if str(card.get("aspect", "")) == Aspects.MULTICAST:
				seen += 1
				assert_eq(int(card.get("rarity", -1)), 4, "multicast is legendary-only")
	assert_true(seen > 0, "a legendary multicast turns up")

func test_banished_cards_never_come_back() -> void:
	var banished := ["aspect_arcane_bolt_speed", "stat_Damage"]
	for seed_value in range(0, 60):
		var cards := _cards(_state(), seed_value, banished)
		assert_eq(cards.size(), 4, "a banish still leaves four cards")
		for card in cards:
			assert_true(not banished.has(str(card.get("id", ""))), "banished id never offered")

func test_a_full_open_build_gets_a_replace() -> void:
	var state := _state(["arcane_bolt", "arcane_blast", "mana_lance", "gravity_well"])
	var seen := false
	for seed_value in range(0, 80):
		for card in _cards(state, seed_value):
			if str(card.get("kind", "")) == "replace":
				seen = true
				assert_true(str(card.get("replaces", "")) != "", "the leaving spell is named")
				assert_true(state["abilities"].any(func(entry): return entry["ability_id"] == card["replaces"]), "the leaving spell is held")
				assert_true(not state["abilities"].any(func(entry): return entry["ability_id"] == card["ability_id"]), "the arrival is not held")
	assert_true(seen, "a replace card turns up")

func test_a_finalised_build_is_never_offered_a_new_spell() -> void:
	var state := _state(["arcane_bolt", "arcane_blast", "mana_lance", "gravity_well"])
	state["finalised"] = true
	for seed_value in range(0, 80):
		for card in _cards(state, seed_value):
			assert_true(not ["learn", "replace"].has(str(card.get("kind", ""))), "no new spell after finalising")

func test_a_learn_only_arrives_with_room_and_once_a_screen() -> void:
	var state := _state()
	for seed_value in range(0, 60):
		var learns := 0
		for card in _cards(state, seed_value):
			if str(card.get("kind", "")) == "learn":
				learns += 1
				assert_eq(str(card.get("id", "")), "learn_" + str(card.get("ability_id", "")), "the learn id names the spell")
				assert_true(not ["arcane_bolt"].has(str(card.get("ability_id", ""))), "the learned spell is not held")
		assert_true(learns <= 1, "at most one learn a screen")
	# No room: a full build never learns.
	var full := _state(["arcane_bolt", "arcane_blast", "mana_lance", "gravity_well"])
	for seed_value in range(0, 60):
		for card in _cards(full, seed_value):
			assert_true(str(card.get("kind", "")) != "learn", "no learn without a free slot")
