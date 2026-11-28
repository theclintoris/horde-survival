extends TestCase

func _ability(id: String, class_id := "wizard") -> Ability:
	var made: Ability = track(Ability.new())
	made.definition = ClassKit.definition_for(class_id, id)
	return made

func test_strength_raises_the_base_eight_percent_per_rank() -> void:
	var made := _ability("arcane_bolt")
	made.ranks = {Aspects.STRENGTH: 3}
	assert_almost_eq(made.base(), 18.0 * 1.24, 0.001, "18 at three ranks")

func test_strength_raises_heals_too() -> void:
	var made := _ability("mend", "cleric")
	made.ranks = {Aspects.STRENGTH: 2}
	assert_almost_eq(made.heal_base(), 30.0 * 1.16, 0.001, "30 at two ranks")

func test_speed_lowers_the_interval_multiplicatively() -> void:
	var made := _ability("arcane_bolt")
	made.ranks = {Aspects.SPEED: 5}
	assert_almost_eq(made.cast_cadence(), 1.2 * pow(0.94, 5), 0.001, "1.2 at five ranks")
	# The table stores a 6% step, so the exponential has to come from the table
	# and not from a literal: pull the step out and compare the composition.
	assert_almost_eq(1.0 - Aspects.per_rank(Aspects.SPEED), 0.94, 0.0001,
			"the table's speed step is 6%")
	assert_almost_eq(made.cast_cadence(),
			1.2 * pow(1.0 - Aspects.per_rank(Aspects.SPEED), 5), 0.0001,
			"speed is multiplicative from the aspect table")

func test_the_interval_never_reaches_zero() -> void:
	var made := _ability("arcane_bolt")
	made.ranks = {Aspects.SPEED: 200}
	assert_true(made.cast_cadence() >= 0.05, "floored")

func test_reach_raises_range_and_area() -> void:
	var made := _ability("arcane_bolt")
	made.ranks = {Aspects.REACH: 5}
	assert_almost_eq(made.cast_range(), 14.0 * 1.4, 0.001, "range")
	assert_almost_eq(made.cast_area(), 2.5 * 1.4, 0.001, "area")

func test_signatures_fold_their_own_fields() -> void:
	var barrier := _ability("warding_light", "cleric")
	barrier.ranks = {Aspects.SHIELD: 2, Aspects.DURATION: 1}
	assert_almost_eq(barrier.shield_value(), 40.0 * 1.2, 0.001, "shield")
	assert_almost_eq(barrier.effect_duration(), 8.0 * 1.1, 0.001, "duration")

func test_reduction_grows_two_points_a_rank_and_caps_at_half() -> void:
	var made := _ability("sanctuary", "cleric")
	assert_almost_eq(made.reduction_value(), 0.15, 0.001, "the row's own guard")
	made.ranks = {Aspects.REDUCTION: 2}
	assert_almost_eq(made.reduction_value(), 0.19, 0.001, "two points a rank")
	made.ranks = {Aspects.REDUCTION: 40}
	assert_almost_eq(made.reduction_value(), 0.50, 0.001, "capped at half")

func test_multicast_adds_one_target_per_rank() -> void:
	var made := _ability("arcane_bolt")
	assert_eq(made.multicast_targets(), 1, "single target at rank zero")
	made.ranks = {Aspects.MULTICAST: 2}
	assert_eq(made.multicast_targets(), 3, "three firings at rank two")

func test_no_ranks_measures_the_row_as_written() -> void:
	# Task 8 is what copies the build's ranks onto the instance, so a spell can
	# be ticking with no ranks at all; every getter has to read that as rank 0.
	var made := _ability("arcane_bolt")
	assert_eq(made.ranks, {}, "a hand-built spell starts with no ranks")
	assert_almost_eq(made.base(), 18.0, 0.001, "base")
	assert_almost_eq(made.heal_base(), 0.0, 0.001, "no heal")
	assert_almost_eq(made.cast_cadence(), 1.2, 0.001, "cadence")
	assert_almost_eq(made.cast_range(), 14.0, 0.001, "range")
	assert_almost_eq(made.cast_area(), 2.5, 0.001, "area")
	assert_eq(made.multicast_targets(), 1, "multicast")
	assert_almost_eq(made.shield_value(), 0.0, 0.001, "no shield")
	assert_almost_eq(made.effect_duration(), 0.0, 0.001, "no duration")
	assert_almost_eq(made.reduction_value(), 0.0, 0.001, "no reduction")

func test_the_legacy_level_no_longer_raises_the_cast_damage() -> void:
	var made := _ability("arcane_bolt")
	made.level = 15
	var target := Node3D.new()
	target.position = Vector3(1.0, 0.0, 0.0)
	made.tick(0.1, [target])
	assert_almost_eq(made.last_damage, 18.0, 0.001, "level is display only")
	target.free()
	made.free()

func test_tick_reads_reach_ranks_instead_of_the_row_range() -> void:
	var made := _ability("arcane_bolt")
	var outside := Node3D.new()
	outside.position = Vector3(15.0, 0.0, 0.0)
	made.tick(0.1, [outside])
	assert_eq(made.casts, 0, "14 metres is the row's reach")
	made.ranks = {Aspects.REACH: 5}
	made.tick(0.1, [outside])
	assert_eq(made.casts, 1, "19.6 metres reaches it")
	outside.free()
	made.free()

func test_heal_mult_scales_with_strength_ranks() -> void:
	var mods := RunModifiers.new()
	assert_almost_eq(HealMath.mult(1.2, 5, mods), 1.2 * 1.4, 0.001, "affinity times ranks")
