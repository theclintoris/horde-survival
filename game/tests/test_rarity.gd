extends TestCase

func test_zero_luck_matches_base_weights() -> void:
	var weights := Rarity.weights(0)
	assert_almost_eq(weights[0], 0.60, 0.001, "common")
	assert_almost_eq(weights[4], 0.01, 0.001, "mythic")

func test_ten_luck_matches_the_spec_table() -> void:
	var weights := Rarity.weights(10)
	assert_almost_eq(weights[0], 0.4570, 0.001, "common")
	assert_almost_eq(weights[2], 0.1523, 0.001, "rare")
	assert_almost_eq(weights[4], 0.0259, 0.001, "mythic")

func test_weights_always_sum_to_one() -> void:
	for luck in [0, 5, 10, 20, 30]:
		var total := 0.0
		for weight in Rarity.weights(luck):
			total += weight
		assert_almost_eq(total, 1.0, 0.0001, "sum at luck " + str(luck))

func test_magnitude_ladder_is_linear() -> void:
	assert_eq(Rarity.magnitude(0), 1.0, "common")
	assert_eq(Rarity.magnitude(2), 3.0, "rare")
	assert_eq(Rarity.magnitude(4), 5.0, "mythic")
	var magnitudes := [1.0, 2.0, 3.0, 4.0, 5.0]
	for i in magnitudes.size():
		assert_eq(Rarity.magnitude(i), magnitudes[i], "magnitude " + str(i))

func test_discrete_and_level_ladders() -> void:
	assert_eq(Rarity.discrete(0), 1, "C reroll")
	assert_eq(Rarity.discrete(2), 2, "R reroll")
	assert_eq(Rarity.discrete(4), 3, "M reroll")
	assert_eq(Rarity.ability_levels(0), 1, "C levels")
	assert_eq(Rarity.ability_levels(4), 5, "M levels")
	var discrete := [1, 1, 2, 2, 3]
	var levels := [1, 2, 3, 4, 5]
	for i in discrete.size():
		assert_eq(Rarity.discrete(i), discrete[i], "discrete " + str(i))
	for i in levels.size():
		assert_eq(Rarity.ability_levels(i), levels[i], "level " + str(i))

func test_aspect_and_learn_rank_ladders() -> void:
	var aspect_ranks := [1, 1, 2, 2, 3]
	var learn_ranks := [0, 0, 1, 1, 2]
	for i in aspect_ranks.size():
		assert_eq(Rarity.aspect_ranks(i), aspect_ranks[i], "aspect rank " + str(i))
	for i in learn_ranks.size():
		assert_eq(Rarity.learn_ranks(i), learn_ranks[i], "learn rank " + str(i))

func test_damage_typed_value_carries_the_125_bonus() -> void:
	var card := {"kind": "stat", "stat": "Damage", "rarity": 2, "base": 6.0, "damage_typed": true}
	assert_almost_eq(Rarity.value_for(card), 22.5, 0.001, "rare damage")

func test_damage_typed_bonus_is_not_compounded_per_rarity() -> void:
	var card := {"kind": "stat", "stat": "Damage", "rarity": 4, "base": 6.0, "damage_typed": true}
	assert_almost_eq(Rarity.value_for(card), 37.5, 0.001, "mythic damage")

func test_roll_is_deterministic_for_a_seeded_rng() -> void:
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 1234
	b.seed = 1234
	for i in 20:
		assert_eq(Rarity.roll(a, 0), Rarity.roll(b, 0), "same seed")
	var c := RandomNumberGenerator.new()
	c.seed = 99
	var state_before := c.state
	Rarity.roll(c, 0)
	assert_true(c.state != state_before, "roll consumes the rng")
