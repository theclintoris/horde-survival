extends TestCase

func test_a_heal_scales_with_missing_health() -> void:
	assert_almost_eq(Healing.amount(20.0, 1.4, 100.0), 28.0, 0.001, "base times multiplier")

func test_a_heal_never_overheals() -> void:
	assert_almost_eq(Healing.amount(20.0, 1.4, 10.0), 10.0, 0.001, "clamped to what is missing")

func test_cleansing_drops_only_the_damaging_statuses() -> void:
	assert_eq(Healing.cleanses(["burn", "chilled", "slow"]), ["slow"], "burn and chilled go, slow stays")
	assert_eq(Healing.cleanses(["poison"]), [], "poison goes")
