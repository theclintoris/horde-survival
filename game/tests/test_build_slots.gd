extends TestCase

func test_a_fresh_build_holds_the_bolt() -> void:
	var build := BuildState.new()
	assert_eq(build.abilities.size(), 1, "one ability")
	assert_eq(build.abilities[0]["ability_id"], "arcane_bolt", "the wizard opener")
	assert_eq(build.ability_level, 1, "level one")
	assert_eq(build.is_full(), false, "three slots still free")
	assert_eq(build.finalised, false, "not finalised")

func test_adding_three_fills_the_four_slots() -> void:
	var build := BuildState.new()
	assert_eq(build.add_ability("zap"), 1, "second slot")
	assert_eq(build.add_ability("heal"), 2, "third slot")
	assert_eq(build.add_ability("guard"), 3, "fourth slot")
	assert_eq(build.abilities.size(), 4, "four held")
	assert_eq(build.is_full(), true, "full")
	assert_eq(build.as_context()["ability_count"], 4, "context count follows")

func test_a_full_build_refuses_a_fifth() -> void:
	var build := BuildState.new()
	build.add_ability("zap")
	build.add_ability("heal")
	build.add_ability("guard")
	assert_eq(build.add_ability("nova"), -1, "refused")
	assert_eq(build.abilities.size(), 4, "still four")
	assert_eq(build.level_of("nova"), -1, "not held")

func test_adding_the_same_ability_twice_is_a_no_op() -> void:
	var build := BuildState.new()
	var first := build.add_ability("zap")
	var again := build.add_ability("zap")
	assert_eq(again, first, "same slot")
	assert_eq(build.abilities.size(), 2, "no duplicate")

func test_unowned_abilities_report_minus_one() -> void:
	var build := BuildState.new()
	assert_eq(build.slot_of("nope"), -1, "no slot")
	assert_eq(build.level_of("nope"), -1, "no level")
	assert_eq(build.slot_of("arcane_bolt"), 0, "the opener is slot zero")

func test_finalise_sticks() -> void:
	var build := BuildState.new()
	build.finalise()
	assert_eq(build.finalised, true, "finalised")

func test_ability_level_is_slot_one() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 8)
	assert_eq(build.level_of("arcane_bolt"), 9, "eight ranks is level nine")
	assert_eq(build.ability_level, 9, "getter reads slot one")
	build.add_ability("zap")
	build.add_ranks("zap", Aspects.STRENGTH, Rarity.ability_levels(1))
	assert_eq(build.level_of("zap"), 1 + Rarity.ability_levels(1), "the named ability grows")
	assert_eq(build.level_of("arcane_bolt"), 9, "slot one is untouched")

func test_aspect_cards_raise_the_derived_level_through_ranks() -> void:
	var build := BuildState.new()
	build.add_ability("zap")
	build.apply({"kind": "aspect", "ability_id": "zap", "aspect": Aspects.STRENGTH, "ranks": 5, "rarity": 2})
	assert_eq(build.level_of("zap"), 6, "five Strength ranks are level six")
	assert_eq(build.rank_of("zap", Aspects.STRENGTH), 5, "the rank is the truth")
	build.apply({"kind": "aspect", "ability_id": "zap", "aspect": Aspects.SPEED, "ranks": 1, "rarity": 0})
	assert_eq(build.level_of("zap"), 7, "a Speed rank also raises the derived level")
	assert_eq(build.rank_of("zap", Aspects.SPEED), 1, "speed rank recorded")
