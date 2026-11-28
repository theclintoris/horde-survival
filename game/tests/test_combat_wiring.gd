extends TestCase

func _enemy(hp := 100.0) -> Enemy:
	var enemy := Enemy.new()
	enemy.max_health = hp
	enemy.health = hp
	return enemy

func test_plain_hit_deals_raw_damage() -> void:
	var enemy := _enemy()
	var result := CombatWiring.resolve_hit(enemy, 10.0, "", "hit")
	assert_almost_eq(result["damage"], 10.0, 0.001, "raw")
	assert_almost_eq(enemy.health, 90.0, 0.001, "applied")
	enemy.free()

func test_light_hits_undead_harder() -> void:
	var enemy := _enemy()
	enemy.family = "undead"
	assert_almost_eq(CombatWiring.resolve_hit(enemy, 10.0, "Light", "hit")["damage"], 15.0, 0.001, "1.5x")
	enemy.free()

	# Lightning is a chain, not a multiplier: the struck enemy takes the full
	# hit and two neighbours within 6 m take 60% of it.
	var host := Node3D.new()
	Engine.get_main_loop().root.add_child(host)
	var struck := _enemy()
	host.add_child(struck)
	var first := _enemy()
	first.position = Vector3(1.0, 0.0, 0.0)
	host.add_child(first)
	var second := _enemy()
	second.position = Vector3(-1.0, 0.0, 0.0)
	host.add_child(second)
	var third := _enemy()
	third.position = Vector3(2.0, 0.0, 0.0)
	host.add_child(third)
	var far := _enemy()
	far.position = Vector3(20.0, 0.0, 0.0)
	host.add_child(far)
	var result := CombatWiring.resolve_hit(struck, 10.0, "Lightning", "hit")
	assert_almost_eq(struck.health, 90.0, 0.001, "the struck enemy takes the full hit")
	assert_almost_eq(first.health, 94.0, 0.001, "first chain takes 60%")
	assert_almost_eq(second.health, 94.0, 0.001, "second chain takes 60%")
	assert_almost_eq(third.health, 100.0, 0.001, "limited to two chains")
	assert_almost_eq(far.health, 100.0, 0.001, "outside six metres")
	assert_eq(result["statuses"].size(), 0, "no status")
	assert_eq(result["chain_targets"], [first.position, second.position], "chain visuals use the actual targets")
	host.free()

func test_fire_applies_burn() -> void:
	var enemy := _enemy()
	var result := CombatWiring.resolve_hit(enemy, 10.0, "Fire", "hit")
	assert_eq(result["statuses"], ["burn"], "burn reported")
	assert_true(enemy.statuses.has("burn"), "burn on the enemy")
	enemy.tick_statuses(3.0)
	assert_almost_eq(enemy.health, 78.0, 0.001, "fire deals 4 damage per second for 3 seconds")
	enemy.free()

	var poisoned := _enemy()
	CombatWiring.resolve_hit(poisoned, 10.0, "Poison", "hit")
	poisoned.tick_statuses(8.0)
	assert_almost_eq(poisoned.health, 74.0, 0.001, "poison uses its own damage and duration")
	poisoned.free()

	var marked := _enemy()
	for element: String in ["Water", "Acid", "Ice"]:
		CombatWiring.resolve_hit(marked, 10.0, element, "hit")
	assert_eq(marked.statuses, ["soaked", "corroded", "chilled"], "nondamaging effects each track a distinct status")
	marked.tick_statuses(3.0)
	assert_eq(marked.statuses, ["soaked", "corroded"], "chill expires on schedule")
	marked.free()

	# End to end: the build's imbue must travel through Ability.cast_fired into
	# Main.cast_at and out through resolve_hit. The literal-element assertions
	# above would keep passing even if the signal were never connected.
	var main := Main.new()
	Engine.get_main_loop().root.add_child(main)
	main.start_run()
	main.build.imbue = "Fire"
	main.spawner.alive_cap = 0
	main.ability._cooldown = 60.0
	var victim := Main.ENEMY_SCENE.instantiate() as Enemy
	victim.position.x = 4.0
	main.spawner.add_child(victim)
	main.ability.cast_fired.emit(Vector3.ZERO, victim.position, 10.0, victim.position)
	assert_true(not victim.statuses.has("burn"), "imbue waits for impact")
	for i in 15:
		await (Engine.get_main_loop() as SceneTree).physics_frame
	assert_true(victim.statuses.has("burn"), "imbue reaches the traveling hit through Main")
	main.free()

func test_lethal_hit_emits_died() -> void:
	var enemy := _enemy(5.0)
	Engine.get_main_loop().root.add_child(enemy)
	var deaths: Array[Vector3] = []
	enemy.died.connect(func(position): deaths.append(position))
	CombatWiring.resolve_hit(enemy, 10.0, "", "hit")
	assert_eq(deaths, [Vector3.ZERO], "died once")

	# Death's execute threshold turns a survivable hit into a kill when the
	# post-hit fraction is below 10% of maximum health.
	var wounded := _enemy(100.0)
	Engine.get_main_loop().root.add_child(wounded)
	CombatWiring.resolve_hit(wounded, 90.0, "Death", "hit")
	assert_almost_eq(wounded.health, 10.0, 0.001, "exactly ten percent survives")
	CombatWiring.resolve_hit(wounded, 1.0, "Death", "hit")
	assert_almost_eq(wounded.health, 0.0, 0.001, "executed below ten percent")
	await (Engine.get_main_loop() as SceneTree).process_frame
