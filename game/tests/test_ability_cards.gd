extends TestCase

## The twenty-five percent new-spell roll: a learn while the build has room, a
## replace once it is full, and never more than one new spell on a screen.

func _rng(seed_value := 7) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _pool() -> Array:
	var ids: Array = []
	for row in ClassKit.rows_for("wizard"):
		ids.append(str(row["id"]))
	return ids

func _full_build() -> BuildState:
	var build := BuildState.new()
	for id in ["arcane_blast", "mana_lance", "gravity_well"]:
		build.add_ability(id)
	return build

func _cards(build: BuildState, seed_value: int, pool: Array = []) -> Array[Dictionary]:
	var cards_pool: Array = pool if not pool.is_empty() else _pool()
	return CardDeck.level_up(build.as_context(), _rng(seed_value), ["hit"], cards_pool, "wizard")

func test_a_learn_card_rolls_the_raritys_starting_ranks() -> void:
	var build := BuildState.new()
	var found: Dictionary = {}
	for seed_value in range(0, 40):
		for card in _cards(build, seed_value):
			if str(card.get("kind", "")) == "learn":
				found = card
				break
		if not found.is_empty():
			break
	assert_true(not found.is_empty(), "a learn card turns up")
	assert_eq(str(found["id"]), "learn_" + str(found["ability_id"]), "the id names the spell")
	assert_eq(int(found["ranks"]), Rarity.learn_ranks(int(found["rarity"])), "the rolled starting ranks")
	var row := ClassKit.row("wizard", str(found["ability_id"]))
	assert_true(not row.is_empty(), "the spell comes from the kit")
	assert_eq(str(found["ability_name"]), str(row["name"]), "the card carries the spell name")
	assert_eq(str(found["aspect"]), str(Aspects.list_for(row)[0]), "the signature aspect")
	assert_true(str(found["ability_id"]) != "arcane_bolt", "the spell is not already held")

func test_a_replace_card_prices_the_level_the_build_delivers() -> void:
	var build := _full_build()
	var found: Dictionary = {}
	for seed_value in range(0, 80):
		for card in _cards(build, seed_value):
			if str(card.get("kind", "")) == "replace":
				found = card
				break
		if not found.is_empty():
			break
	assert_true(not found.is_empty(), "a replace card turns up")
	var leaving_id := str(found.get("replaces", ""))
	var leaving_slot := build.slot_of(leaving_id)
	assert_true(leaving_slot >= 0, "the card names a held spell it leaves")
	assert_eq(int(found["new_level"]), BuildState.arriving_level(build.abilities[leaving_slot]), "the arrival the build delivers")
	assert_eq(str(found["id"]), "replace_%s_%s" % [leaving_id, found["ability_id"]], "the id names both spells")
	assert_true(str(found["ability_id"]) != leaving_id, "the arrival is a different spell")
	assert_eq(str(found["replaces_name"]), str(ClassKit.row("wizard", leaving_id)["name"]), "the leaving name")
	assert_eq(str(found["ability_name"]), str(ClassKit.row("wizard", str(found["ability_id"]))["name"]), "the arriving name")

func test_a_full_build_with_nothing_left_to_learn_gets_no_new_spell() -> void:
	var build := _full_build()
	var held_pool: Array = []
	for entry in build.abilities:
		held_pool.append(str(entry["ability_id"]))
	for seed_value in range(0, 60):
		var cards := _cards(build, seed_value, held_pool)
		assert_eq(cards.size(), 4, "four cards")
		for card in cards:
			assert_true(not ["learn", "replace"].has(str(card.get("kind", ""))), "no new spell when nothing is unowned")

func test_at_most_one_new_spell_card_per_screen() -> void:
	var build := BuildState.new()
	build.add_ability("arcane_blast")
	for seed_value in range(0, 60):
		var fresh := 0
		for card in _cards(build, seed_value):
			if ["learn", "replace"].has(str(card.get("kind", ""))):
				fresh += 1
		assert_true(fresh <= 1, "at most one new-spell card")

func test_the_deck_never_emits_a_level_card() -> void:
	for seed_value in range(0, 20):
		for card in _cards(BuildState.new(), seed_value):
			assert_true(str(card.get("kind", "")) != "ability", "the legacy level card is gone")
