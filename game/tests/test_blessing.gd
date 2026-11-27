extends TestCase

const DAMAGE := [{"kind": "damage_mult", "value": 1.20}]
const SPEED := [{"kind": "cast_speed_mult", "value": 1.15}]

func test_apply_sets_the_multiplier() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	assert_true(b.has("zeal"), "held")
	assert_almost_eq(b.mods().mult("damage_mult"), 1.20, 0.0001, "applied")
	assert_almost_eq(b.mods().mult("area_mult"), 1.0, 0.0001, "untouched kind is neutral")

func test_expiry_removes_the_effect() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	b.tick(4.9)
	assert_true(b.has("zeal"), "still live just before the end")
	b.tick(0.2)
	assert_true(not b.has("zeal"), "expired past the end")
	assert_almost_eq(b.mods().mult("damage_mult"), 1.0, 0.0001, "multiplier gone")

func test_reapply_refreshes_without_stacking() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	b.tick(3.0)
	b.apply("zeal", 5.0, DAMAGE)
	assert_almost_eq(b.remaining("zeal"), 5.0, 0.001, "timer refreshed")
	assert_almost_eq(b.mods().mult("damage_mult"), 1.20, 0.0001, "not stacked to 1.44")

func test_two_blessings_stack_multiplicatively() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	b.apply("swiftness", 5.0, SPEED)
	assert_almost_eq(b.mods().mult("damage_mult"), 1.20, 0.0001, "damage")
	assert_almost_eq(b.mods().mult("cast_speed_mult"), 1.15, 0.0001, "speed")
	assert_almost_eq(b.remaining("swiftness"), 5.0, 0.001, "both live")

func test_remaining_counts_down() -> void:
	var b := Blessing.new()
	b.apply("zeal", 5.0, DAMAGE)
	b.tick(2.0)
	assert_almost_eq(b.remaining("zeal"), 3.0, 0.001, "three seconds left")
	assert_almost_eq(b.remaining("absent"), 0.0, 0.001, "unknown id is zero")
