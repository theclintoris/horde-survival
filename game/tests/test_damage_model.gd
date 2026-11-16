extends TestCase

func test_char_dps_from_class_damage() -> void:
	assert_almost_eq(DamageModel.char_dps(105.0), 5.25, 0.001, "wizard")
	assert_almost_eq(DamageModel.char_dps(80.0), 4.00, 0.001, "cleric")

func test_ability_base_grows_8_percent_per_level() -> void:
	assert_almost_eq(DamageModel.ability_base(18.0, 1), 18.0, 0.001, "L1")
	assert_almost_eq(DamageModel.ability_base(18.0, 10), 30.96, 0.001, "L10")
	assert_almost_eq(DamageModel.ability_base(18.0, 15), 38.16, 0.001, "L15")

func test_kill_stacks_add_to_base() -> void:
	assert_almost_eq(DamageModel.ability_base(18.0, 10, 100, 0.005), 39.96, 0.001, "100 stacks")

func test_hit_multiplies_the_two_pools() -> void:
	var base := DamageModel.ability_base(18.0, 10)
	assert_almost_eq(DamageModel.hit(5.25, 1.20, base, 0.825, 0.45), 98.599, 0.01, "hit")

func test_crit_multiplier_is_capped() -> void:
	assert_almost_eq(DamageModel.crit_multiplier(0.05, 0.50), 1.075, 0.001, "base")
	assert_almost_eq(DamageModel.crit_multiplier(0.30, 0.40), 1.42, 0.001, "built")
	assert_almost_eq(DamageModel.crit_multiplier(0.80, 1.40), 2.20, 0.001, "clamped to 0.50")
	assert_almost_eq(DamageModel.crit_multiplier(0.80, 0.0), 1.50, 0.001, "the cap is on the chance")

func test_expected_hit_applies_crit_once() -> void:
	var base := DamageModel.ability_base(18.0, 10)
	var expected := DamageModel.expected_hit(5.25, 1.20, base, 0.825, 0.45, 0.30, 0.40)
	assert_almost_eq(expected, 140.011, 0.05, "expected hit")
