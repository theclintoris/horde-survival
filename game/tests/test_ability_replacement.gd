extends TestCase

func _full_build() -> BuildState:
	var build := BuildState.new()
	build.add_ability("zap")
	build.add_ability("heal")
	build.add_ability("guard")
	return build

func test_a_level_twelve_replacement_arrives_at_nine_and_drops_the_imbue() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 12
	build.abilities[0]["imbue"] = "Fire"
	assert_eq(build.replace_ability("arcane_bolt", "nova", 12), 9, "arriving level")
	assert_eq(build.abilities[0]["ability_id"], "nova", "slot one replaced")
	assert_eq(build.level_of("nova"), 9, "level travels at a cost")
	assert_eq(build.slot_of("nova"), 0, "same slot")
	assert_eq(build.level_of("arcane_bolt"), -1, "old ability gone")
	assert_eq(build.abilities[0]["imbue"], "", "below the gate, the first imbue is lost")
	assert_eq(build.imbue, "", "the mirror follows slot one")

func test_a_level_fifteen_replacement_keeps_the_first_imbue_only() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 15
	build.abilities[0]["imbue"] = "Fire"
	build.abilities[0]["second_imbue"] = "Light"
	assert_eq(build.replace_ability("arcane_bolt", "nova", 15), 12, "arriving level")
	assert_eq(build.abilities[0]["imbue"], "Fire", "the first imbue survives twelve")
	assert_eq(build.abilities[0]["second_imbue"], "", "the second does not survive twelve")
	assert_eq(build.imbue, "Fire", "the mirror follows slot one")

func test_a_level_three_replacement_arrives_at_two() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 3
	assert_eq(build.replace_ability("arcane_bolt", "nova", 3), 2, "arriving level")
	assert_eq(build.level_of("nova"), 2, "held at two")

func test_a_level_one_replacement_cannot_go_below_one() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 1
	assert_eq(build.replace_ability("arcane_bolt", "nova", 1), 1, "the floor holds")
	assert_eq(build.level_of("nova"), 1, "held at one")

func test_a_finalised_build_refuses_replacement() -> void:
	var build := _full_build()
	build.abilities[0]["level"] = 12
	build.finalise()
	assert_eq(build.replace_ability("arcane_bolt", "nova", 12), -1, "refused")
	assert_eq(build.abilities[0]["ability_id"], "arcane_bolt", "unchanged")
	assert_eq(build.abilities.size(), 4, "still four")
