extends TestCase

func _run() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_hit_geometry_physics_profile.json"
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

func test_bolt_hits_first_body_in_its_sweep() -> void:
	var main := await _run()
	var front := _enemy(main, Vector3(3, 0, 0), Enemy.Archetype.BRAMBLE_HOUND)
	var back := _enemy(main, Vector3(7, 0, 0), Enemy.Archetype.BRIAR_GUARD)
	main.cast_at(Vector3.ZERO, back.position, 10.0)
	assert_eq(front.health, 100.0, "no immediate damage")
	await _frames(24)
	assert_eq(front.health, 90.0, "swept sphere hits a hound at bolt height")
	assert_eq(back.health, 100.0, "bolt stops on the first body")
	main.free()

func test_bolt_can_miss_a_target_that_leaves_its_path() -> void:
	var main := await _run()
	var enemy := _enemy(main, Vector3(4, 0, 0))
	main.cast_at(Vector3.ZERO, enemy.position, 10.0)
	enemy.position.z = 1.5
	await _frames(22)
	assert_eq(enemy.health, 100.0, "a sidestep clears the swept sphere")
	main.free()

func test_enemy_attack_can_be_dodged_during_its_windup() -> void:
	var main := await _run()
	var enemy := _enemy(main, Vector3.ZERO)
	main.player.position = Vector3(0, 0, 1.21)
	enemy.target = main.player
	await _frames(11)
	assert_true(enemy._attack_elapsed >= 0.0, "attack has wound up")
	assert_true(enemy._attack_marker != null and enemy._attack_marker.visible, "the strike area is marked during wind-up")
	assert_eq(main.player.health, 90.0, "no damage during wind-up")
	main.player.position.z = -1.35
	await _frames(15)
	assert_eq(main.player.health, 90.0, "the committed swing misses behind the attacker")
	main.free()

func test_enemy_swing_lands_once_when_you_stay_in_reach() -> void:
	var main := await _run()
	var enemy := _enemy(main, Vector3.ZERO)
	main.player.position = Vector3(0, 0, 1.21)
	enemy.target = main.player
	await _frames(29)
	assert_eq(main.player.health, 83.0, "one impact lands at the advertised reach")
	assert_true(enemy._attack_marker != null and not enemy._attack_marker.visible, "the marker clears after impact")
	main.free()
