extends TestCase

func test_elite_is_bigger_and_flagged() -> void:
	var foe := Enemy.new()
	foe.make_elite("Fire")
	assert_true(foe.is_elite, "flagged")
	assert_eq(foe.element, "Fire", "element recorded")
	assert_almost_eq(foe.max_health, Enemy.BASE_HEALTH * 1.6, 0.001, "1.6x health")
	assert_almost_eq(foe.health, foe.max_health, 0.001, "starts full")
	assert_almost_eq(foe.move_speed(), 3.15 * 1.25, 0.001, "1.25x speed")
	foe.free()

func test_same_element_damage_is_halved() -> void:
	var foe := Enemy.new()
	foe.make_elite("Fire")
	foe.take_damage(10.0, "Fire")
	assert_almost_eq(foe.health, foe.max_health - 5.0, 0.001, "half damage")
	foe.free()

func test_other_element_and_plain_hit_are_full() -> void:
	var foe := Enemy.new()
	foe.make_elite("Fire")
	foe.take_damage(10.0, "Ice")
	assert_almost_eq(foe.health, foe.max_health - 10.0, 0.001, "other element full")
	foe.take_damage(10.0)
	assert_almost_eq(foe.health, foe.max_health - 20.0, 0.001, "plain hit full")
	foe.free()

func test_same_element_status_is_refused() -> void:
	var foe := Enemy.new()
	foe.make_elite("Fire")
	assert_true(not foe.apply_status("burn", 3.0, 5.0, {"element": "Fire"}), "refused")
	assert_eq(foe.statuses.size(), 0, "not recorded")
	assert_true(foe.apply_status("chilled", 3.0, 0.0, {"element": "Ice"}), "applied")
	assert_eq(foe.statuses.size(), 1, "recorded")
	foe.free()

func test_share_and_lethal_hit() -> void:
	var sp := Spawner.new()
	assert_almost_eq(sp.elite_share(5.0), 0.0, 0.0001, "no elites before six")
	assert_almost_eq(sp.elite_share(6.0), 1.0 / 12.0, 0.0001, "one in twelve after")
	assert_almost_eq(sp.elite_share(14.0), 1.0 / 12.0, 0.0001, "rate holds")
	sp.free()
	var foe := Enemy.new()
	foe.make_elite("Fire")
	foe.health = 4.0
	var deaths := []
	foe.died.connect(func(pos: Vector3) -> void: deaths.append(pos))
	foe.take_damage(8.0, "Fire")
	assert_eq(deaths.size(), 1, "a lethal hit kills even at half damage")
	assert_almost_eq(foe.health, 0.0, 0.001, "health floored")
	foe.free()
	# Even resistance: the same 4-point blow on 4 health is halved to 2 and no
	# longer kills, so the halving is not skipped just because the full amount
	# would have been lethal.
	var spared := Enemy.new()
	spared.make_elite("Fire")
	spared.health = 4.0
	var spared_deaths := []
	spared.died.connect(func(pos: Vector3) -> void: spared_deaths.append(pos))
	spared.take_damage(4.0, "Fire")
	assert_eq(spared_deaths.size(), 0, "a would-be-lethal hit is halved and survives")
	assert_almost_eq(spared.health, 2.0, 0.001, "strict half damage")
	spared.free()
