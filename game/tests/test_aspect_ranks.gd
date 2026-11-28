extends TestCase

func test_a_fresh_spell_is_level_one_with_no_ranks() -> void:
	var build := BuildState.new()
	assert_eq(build.level_of("arcane_bolt"), 1, "level one")
	assert_eq(build.spell_ranks("arcane_bolt"), 0, "no ranks")
	assert_eq(build.rank_of("arcane_bolt", Aspects.STRENGTH), 0, "no strength")

func test_ranks_raise_the_derived_level() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 3)
	build.add_ranks("arcane_bolt", Aspects.SPEED, 2)
	assert_eq(build.level_of("arcane_bolt"), 6, "five ranks means level six")
	assert_eq(build.ability_level, 6, "the alias follows slot zero")

func test_ranks_are_unbounded() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 40)
	assert_eq(build.level_of("arcane_bolt"), 41, "no cap")
	assert_eq(build.aspect_total(Aspects.STRENGTH), 40, "totals add up")

func test_set_ranks_replaces_instead_of_adding() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.SPEED, 3)
	build.set_ranks("arcane_bolt", Aspects.SPEED, 1)
	assert_eq(build.rank_of("arcane_bolt", Aspects.SPEED), 1, "set wins")

func test_a_learn_card_adds_the_spell_with_its_seed_ranks() -> void:
	var build := BuildState.new()
	build.apply({"kind": "learn", "ability_id": "nova", "aspect": Aspects.STRENGTH, "ranks": 2})
	assert_eq(build.slot_of("nova"), 1, "second slot")
	assert_eq(build.rank_of("nova", Aspects.STRENGTH), 2, "seeded ranks")

func test_an_aspect_card_lands_on_the_named_spell() -> void:
	var build := BuildState.new()
	build.add_ability("nova")
	build.apply({"kind": "aspect", "ability_id": "nova", "aspect": Aspects.SPEED, "ranks": 2})
	assert_eq(build.rank_of("nova", Aspects.SPEED), 2, "speed rank")
	assert_eq(build.level_of("bolt"), -1, "unknown spell stays unheld")

func test_an_aspect_card_for_an_unheld_spell_is_ignored() -> void:
	var build := BuildState.new()
	build.apply({"kind": "aspect", "ability_id": "nova", "aspect": Aspects.STRENGTH, "ranks": 3})
	assert_eq(build.slot_of("nova"), -1, "no ghost slot")
	assert_eq(build.level_of("arcane_bolt"), 1, "the bolt is untouched")

func test_a_hostile_aspect_card_cannot_go_below_zero() -> void:
	var build := BuildState.new()
	build.apply({"kind": "aspect", "ability_id": "arcane_bolt", "aspect": Aspects.SPEED, "ranks": -5})
	assert_eq(build.rank_of("arcane_bolt", Aspects.SPEED), 0, "clamped")
	assert_eq(build.level_of("arcane_bolt"), 1, "level intact")

func test_a_replace_card_swaps_the_slot_and_keeps_the_transferred_ranks() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 10)
	build.apply({"kind": "replace", "replaces": "arcane_bolt", "ability_id": "nova"})
	assert_eq(build.slot_of("nova"), 0, "same slot")
	assert_eq(build.rank_of("nova", Aspects.STRENGTH), 8, "eighty percent of ten")
	assert_eq(build.level_of("nova"), 9, "derived from the ranks that arrived")
	assert_eq(build.level_of("arcane_bolt"), -1, "old spell gone")
