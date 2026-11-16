extends TestCase

func test_enemy_dies_at_zero() -> void:
	var enemy: CharacterBody3D = load("res://combat/enemy.tscn").instantiate()
	Engine.get_main_loop().root.add_child(enemy)
	enemy.max_health = 30.0
	enemy.health = 30.0
	var died := [false]
	enemy.died.connect(func(_position): died[0] = true)
	enemy.take_damage(40.0)
	await Engine.get_main_loop().process_frame
	assert_true(died[0], "died emitted")
