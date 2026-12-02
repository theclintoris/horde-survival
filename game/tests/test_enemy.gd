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

func test_status_damage_batches_stacks_and_reports_the_actual_loss() -> void:
	var enemy := Enemy.new()
	var ticks: Array = []
	enemy.status_damage.connect(func(_at, amount, status): ticks.append([status, amount]))
	enemy.apply_status("burn", 0.7, 2.0)
	enemy.apply_status("poison", 1.0, 1.0, {"stacks": 2})
	enemy.apply_status("poison", 1.0, 3.0, {"stacks": 2})
	enemy.tick_statuses(0.25)
	assert_almost_eq(enemy.health, 28.5, 0.001, "health changes before display")
	assert_true(ticks.is_empty(), "nothing displayed before the half second")
	enemy.tick_statuses(0.25)
	assert_eq(ticks, [["burn", 1.0], ["poison", 2.0]], "each kind reports its own batch")
	enemy.tick_statuses(0.25)
	assert_eq(ticks[2][0], "burn", "expiration flushes that kind")
	assert_almost_eq(ticks[2][1], 0.4, 0.001, "burn spends only its remaining duration")
	enemy.health = 0.5
	enemy.tick_statuses(0.5)
	assert_eq(ticks.size(), 4, "one final poison number")
	assert_almost_eq(ticks[3][1], 1.5, 0.001, "includes the prior tick and caps damage at health")
	enemy.free()

func test_score_credits_only_remaining_health_to_each_damage_source() -> void:
	var enemy := Enemy.new()
	var score := RunScore.new()
	var first := func(amount: float, lethal: bool) -> void: score.add_damage(1, "mace", amount, lethal)
	var second := func(amount: float, lethal: bool) -> void: score.add_damage(2, "meteor", amount, lethal)
	enemy.health = 10.0
	enemy.take_damage(3.0, "", first)
	enemy.apply_status("poison", 2.0, 2.0, {"stacks": 2}, first)
	enemy.apply_status("poison", 2.0, 8.0, {"stacks": 2}, second)
	enemy.tick_statuses(0.5)
	enemy.tick_statuses(0.5)
	assert_almost_eq(score.row_for(1)[&"damage_dealt"], 4.0, 0.001, "direct and poison")
	assert_almost_eq(score.row_for(2)[&"damage_dealt"], 6.0, 0.001, "poison damage is capped at remaining HP")
	assert_eq(score.row_for(1)["kills"], 0, "the first player contributed damage")
	assert_eq(score.row_for(2)["kills"], 1, "lethal poison credits its caster once")
	enemy.free()
