extends TestCase

func test_xp_curve() -> void:
	assert_almost_eq(XpPool.xp_to_next(1), 10.0, 0.001, "L1")
	assert_almost_eq(XpPool.xp_to_next(2), 18.0, 0.001, "L2")

func test_pool_returns_earned_levels() -> void:
	var pool := XpPool.new()
	assert_eq(pool.add(28.0), 2, "two levels")
	assert_eq(pool.level, 3, "level 3")
	assert_almost_eq(pool.experience, 0.0, 0.001, "carried zero")

func test_multiple_levels_queue() -> void:
	var pool := XpPool.new()
	assert_true(pool.add(1000.0) >= 6, "batched levels")
	assert_true(pool.level >= 7, "level rose")
