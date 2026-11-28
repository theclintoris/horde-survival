extends TestCase

## The boulder is the horde's only ranged attack: it aims at where the player
## stood and flies a ballistic arc, so moving is the dodge. These tests build a
## whole run so the player body, its collision layer and the physics all behave
## as they do in play.

func _run() -> Main:
	Boulder.reset_budget()
	var main := Main.new()
	_tree().root.add_child(main)
	main.start_run()
	main.spawner.alive_cap = 0
	main.ability._cooldown = 60.0
	await _tree().physics_frame
	return main

func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

func _enemy(main: Main, at: Vector3, kind := Enemy.Archetype.BONE_RAIDER) -> Enemy:
	var enemy := Main.ENEMY_SCENE.instantiate() as Enemy
	enemy.configure(kind)
	enemy.position = at
	enemy.max_health = 100.0
	enemy.health = 100.0
	main.spawner.add_child(enemy)
	return enemy

func _frames(count: int) -> void:
	for i in count:
		await _tree().physics_frame

func _rock(main: Main, origin: Vector3, target: Vector3, damage: float) -> Boulder:
	var rock := Boulder.new()
	main.add_child(rock)
	rock.launch(origin, target, damage)
	return rock

func test_a_boulder_hits_a_wizard_it_sweeps() -> void:
	var main := await _run()
	main.player.position = Vector3.ZERO
	var before := main.player.health
	_rock(main, Vector3(0.0, 1.2, 5.0), main.player.position, 12.0)
	await _frames(45)
	assert_eq(main.player.health, before - 12.0, "the swept rock takes its 12 from the player")
	main.free()

func test_a_boulder_ignores_an_enemy_in_its_path() -> void:
	var main := await _run()
	var enemy := _enemy(main, Vector3(0.0, 0.0, 2.5))
	var before := main.player.health
	_rock(main, Vector3(0.0, 1.2, 5.0), main.player.position, 12.0)
	await _frames(45)
	assert_eq(enemy.health, 100.0, "the rock passes through the raider")
	assert_eq(main.player.health, before - 12.0, "and still lands on the player behind it")
	main.free()

func test_a_landed_boulder_frees_itself() -> void:
	var main := await _run()
	var rock := _rock(main, Vector3(0.0, 1.2, 5.0), Vector3(0.0, 0.0, 2.0), 0.0)
	await _frames(60)
	assert_true(not is_instance_valid(rock), "the rock frees itself when it meets the ground")
	main.free()

func test_six_rocks_can_fly_at_once_and_the_seventh_is_refused() -> void:
	Boulder.reset_budget()
	var main := await _run()
	var accepted := 0
	for i in 6:
		var rock := Boulder.new()
		main.add_child(rock)
		if rock.launch(Vector3(0.0, 1.2, 6.0 + i), Vector3(0.0, 0.0, 6.0 + i), 0.0):
			accepted += 1
	assert_eq(accepted, 6, "six rocks spend the whole budget")
	var seventh := Boulder.new()
	main.add_child(seventh)
	assert_true(not seventh.launch(Vector3(0.0, 1.2, 20.0), Vector3(0.0, 0.0, 20.0), 0.0),
			"the seventh throw is refused")
	assert_true(not Boulder.can_launch(), "the budget stays full while six are in the air")
	main.free()

func test_a_landed_rock_gives_its_budget_back() -> void:
	var main := await _run()
	_rock(main, Vector3(0.0, 1.2, 5.0), Vector3(0.0, 0.0, 2.0), 0.0)
	assert_eq(Boulder._live, 1, "the flying rock holds one slot")
	await _frames(60)
	assert_eq(Boulder._live, 0, "landing releases the slot")
	assert_true(Boulder.can_launch(), "the budget is open again")
	main.free()

func test_a_rock_does_not_follow_a_target_that_steps_aside() -> void:
	var main := await _run()
	main.player.position = Vector3.ZERO
	var before := main.player.health
	_rock(main, Vector3(0.0, 1.2, 5.0), main.player.position, 12.0)
	main.player.position = Vector3(3.0, 0.0, 0.0)
	await _frames(45)
	assert_eq(main.player.health, before, "the rock lands where the player stood")
	main.free()
