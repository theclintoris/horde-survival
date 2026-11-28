extends TestCase

func _full_build() -> BuildState:
	var build := BuildState.new()
	build.add_ability("zap")
	build.add_ability("heal")
	build.add_ability("guard")
	return build

func test_a_level_twelve_replacement_arrives_at_nine_and_drops_the_imbue() -> void:
	var build := _full_build()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 11)
	build.abilities[0]["imbue"] = "Fire"
	assert_eq(build.replace_ability("arcane_bolt", "nova"), 9, "arriving level")
	assert_eq(build.abilities[0]["ability_id"], "nova", "slot one replaced")
	assert_eq(build.level_of("nova"), 9, "level travels at a cost")
	assert_eq(build.slot_of("nova"), 0, "same slot")
	assert_eq(build.level_of("arcane_bolt"), -1, "old ability gone")
	assert_eq(build.abilities[0]["imbue"], "", "below the gate, the first imbue is lost")
	assert_eq(build.imbue, "", "the mirror follows slot one")

func test_a_level_fifteen_replacement_keeps_the_first_imbue_only() -> void:
	var build := _full_build()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 14)
	build.abilities[0]["imbue"] = "Fire"
	build.abilities[0]["second_imbue"] = "Light"
	assert_eq(build.replace_ability("arcane_bolt", "nova"), 12, "arriving level")
	assert_eq(build.abilities[0]["imbue"], "Fire", "the first imbue survives twelve")
	assert_eq(build.abilities[0]["second_imbue"], "", "the second does not survive twelve")
	assert_eq(build.imbue, "Fire", "the mirror follows slot one")

func test_a_level_three_replacement_arrives_at_two() -> void:
	var build := _full_build()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 2)
	assert_eq(build.replace_ability("arcane_bolt", "nova"), 2, "arriving level")
	assert_eq(build.level_of("nova"), 2, "held at two")

func test_a_level_one_replacement_cannot_go_below_one() -> void:
	var build := _full_build()
	assert_eq(build.replace_ability("arcane_bolt", "nova"), 1, "the floor holds")
	assert_eq(build.level_of("nova"), 1, "held at one")

func test_a_finalised_build_refuses_replacement() -> void:
	var build := _full_build()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 11)
	build.finalise()
	assert_eq(build.replace_ability("arcane_bolt", "nova"), -1, "refused")
	assert_eq(build.abilities[0]["ability_id"], "arcane_bolt", "unchanged")
	assert_eq(build.abilities.size(), 4, "still four")

func test_the_shared_arrival_helper_matches_what_the_swap_delivers() -> void:
	assert_eq(BuildState.arriving_level({"aspects": {Aspects.STRENGTH: 5}}), 5, "level six arrives at five")
	assert_eq(BuildState.arriving_level({"aspects": {Aspects.STRENGTH: 10}}), 9, "level eleven arrives at nine")
	for level in range(1, 16):
		var build := _full_build()
		build.add_ranks("arcane_bolt", Aspects.STRENGTH, level - 1)
		var expected := BuildState.arriving_level(build.abilities[0])
		assert_eq(build.replace_ability("arcane_bolt", "nova"), expected, "level " + str(level))
		assert_eq(build.level_of("nova"), expected, "held at the helper's level")

func test_transferred_aspects_floor_each_rank_and_drop_zeroes() -> void:
	var kept := BuildState.transferred_aspects({"aspects": {Aspects.STRENGTH: 10, Aspects.SPEED: 4, Aspects.MULTICAST: 1}})
	assert_eq(int(kept.get(Aspects.STRENGTH, 0)), 8, "ten keeps eight")
	assert_eq(int(kept.get(Aspects.SPEED, 0)), 3, "four keeps three")
	assert_true(not kept.has(Aspects.MULTICAST), "one transfers nothing and is dropped")
	assert_true(not kept.has("nonsense"), "unknown aspects never travel")

func test_each_aspect_transfers_at_eighty_percent() -> void:
	var build := _full_build()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 10)
	build.add_ranks("arcane_bolt", Aspects.SPEED, 4)
	assert_eq(build.replace_ability("arcane_bolt", "nova"), 12, "1 + floor(8) + floor(3.2)")
	assert_eq(build.rank_of("nova", Aspects.STRENGTH), 8, "strength at eighty percent")
	assert_eq(build.rank_of("nova", Aspects.SPEED), 3, "speed at eighty percent")
	assert_eq(build.level_of("nova"), 12, "the arriving level is the transferred total")
