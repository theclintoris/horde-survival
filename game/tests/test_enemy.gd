extends TestCase

func test_enemy_dies_at_zero() -> void:
	var enemy: CharacterBody3D = load("res://combat/enemy.tscn").instantiate()
	Engine.get_main_loop().root.add_child(enemy)
	enemy.max_health = 30.0
	enemy.health = 30.0
	var deaths := []
	enemy.died.connect(func(_position): deaths.append(1))
	enemy.take_damage(5.0)
	assert_eq(deaths.size(), 0, "a non-lethal hit does not kill")
	assert_almost_eq(enemy.health, 25.0, 0.001, "damage lands")
	enemy.take_damage(40.0)
	assert_eq(deaths.size(), 1, "died emitted once")
	assert_almost_eq(enemy.health, 0.0, 0.001, "a dead enemy sits at zero health")
	enemy.take_damage(40.0)
	assert_eq(deaths.size(), 1, "a dead enemy takes no more damage")
	assert_almost_eq(enemy.health, 0.0, 0.001, "and its health does not move")
	enemy._die()
	assert_eq(deaths.size(), 1, "the death path is re-entrant-safe")
	await Engine.get_main_loop().process_frame
