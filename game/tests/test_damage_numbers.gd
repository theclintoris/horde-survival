extends TestCase

func _numbers() -> DamageNumbers:
	var numbers := DamageNumbers.new()
	numbers._ensure_pool()
	return numbers

func test_a_hit_shows_the_rounded_number_over_the_target() -> void:
	var numbers := _numbers()
	numbers.show_hit(Vector3(1.0, 0.0, 2.0), 12.4)
	assert_eq(numbers.active_count(), 1, "one number")
	assert_eq(numbers.label_text(0), "12", "whole damage")
	assert_almost_eq(numbers.label_position(0).x, 1.0, 0.001, "over the target")
	assert_almost_eq(numbers.label_position(0).z, 2.0, 0.001, "over the target")
	assert_true(numbers.label_position(0).y > 0.0, "lifted out of the body")
	numbers.free()

func test_a_crit_is_its_own_bigger_number() -> void:
	var numbers := _numbers()
	numbers.show_hit(Vector3.ZERO, 40.0, true)
	assert_eq(numbers.active_count(), 1, "a crit is still one number")
	assert_eq(numbers.label_text(0), "40", "the applied value")
	numbers.free()

func test_zero_shows_nothing() -> void:
	var numbers := _numbers()
	numbers.show_hit(Vector3.ZERO, 0.0)
	numbers.show_taken(Vector3.ZERO, 0.0, 0.0)
	assert_eq(numbers.active_count(), 0, "no empty numbers")
	numbers.free()

func test_taken_damage_splits_into_health_and_shield() -> void:
	var numbers := _numbers()
	numbers.show_taken(Vector3.ZERO, 20.0, 10.0)
	assert_eq(numbers.active_count(), 2, "red loss and blue soak")
	assert_true(numbers.label_text(0) == "20" or numbers.label_text(0) == "10", "both numbers drawn")
	numbers.free()

func test_the_pool_recycles_instead_of_growing() -> void:
	var numbers := _numbers()
	for i in 40:
		numbers.show_hit(Vector3.ZERO, float(i + 1))
	assert_true(numbers.active_count() <= 32, "never more than the pool")
	assert_eq(numbers._labels.size(), 32, "no extra labels were made")
	numbers.free()

func test_numbers_rise_and_fade_away() -> void:
	var numbers := _numbers()
	numbers.show_hit(Vector3.ZERO, 5.0)
	var start := numbers.label_position(0).y
	numbers.tick(0.35)
	assert_almost_eq(numbers.label_position(0).y, start + DamageNumbers.RISE * 0.5, 0.06, "rising")
	assert_eq(numbers.active_count(), 1, "still visible halfway")
	numbers.tick(0.7)
	assert_eq(numbers.active_count(), 0, "gone when its life runs out")
	numbers.free()

func test_burn_and_poison_numbers_are_distinct_and_bounded() -> void:
	var numbers := _numbers()
	numbers.show_status_hit(Vector3.ZERO, 0.5, "burn")
	numbers.show_status_hit(Vector3.ZERO, 2.0, "poison")
	assert_eq(numbers.label_text(0), "0.5", "fractional ticks are visible")
	assert_eq(numbers.label_text(1), "2", "whole ticks stay compact")
	assert_eq(numbers._colors[0], DamageNumbers.DOT_COLORS["burn"])
	assert_eq(numbers._colors[1], DamageNumbers.DOT_COLORS["poison"])
	assert_true(numbers.label_position(0).x < numbers.label_position(1).x, "the two kinds separate")
	for i in DamageNumbers.POOL:
		numbers.show_status_hit(Vector3.ZERO, 1.0, "burn")
	numbers.show_hit(Vector3.ZERO, 20.0, true)
	assert_eq(numbers.active_count(), DamageNumbers.DOT_LIMIT + 1, "direct hits still fit")
	numbers.free()
