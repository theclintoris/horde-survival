extends TestCase

func _arena() -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var packed := load("res://scenes/arena.tscn") as PackedScene
	if packed == null:
		return null
	var main := packed.instantiate() as Main
	tree.root.add_child(main)
	if FileAccess.file_exists("user://test_meta_slice_flow.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_meta_slice_flow.json"))
	main.profile_path = "user://test_meta_slice_flow.json"
	main.start_run()
	await tree.process_frame
	return main

func test_the_clock_stops_at_fifteen_minutes() -> void:
	var main := await _arena()
	assert_true(main != null, "the default arena loads")
	if main == null:
		return
	assert_true(main.player != null, "the arena starts itself")
	var finished := [0]
	main.run_finished.connect(func(): finished[0] += 1)
	main.build.add_ranks(str(main.build.abilities[0]["ability_id"]), Aspects.STRENGTH, 4)
	main.tick(0.016)
	assert_eq(main.ability.level, 5, "the build is the source of truth for ability level")
	main.clock.time = Timeline.RUN_END - 0.05
	main.tick(0.10)
	main.tick(0.10)
	if is_instance_valid(main._card_view):
		main._on_scroll_picked(0)
	assert_eq(finished[0], 0, "the clock alone does not end the run")
	assert_eq(main.clock.time, Timeline.RUN_END, "the clock stays at 15:00")
	assert_true(main._boss != null, "the 15:00 boss is on the field")
	assert_true(main.get_tree().paused == false, "so the arena runs on until it dies")
	main.free()

func test_kill_grants_xp() -> void:
	var main := await _arena()
	assert_true(main != null, "the default arena loads")
	if main == null:
		return
	main.ability._cooldown = 60.0
	main.spawner.alive_cap = 0
	var enemy := Main.ENEMY_SCENE.instantiate() as Enemy
	enemy.position = Vector3(3.0, 0.0, 0.0)
	enemy.health = 1.0
	enemy.died.connect(func(at: Vector3): main.spawner.enemy_died.emit(at, 1.0))
	main.spawner.add_child(enemy)
	main.ability.cast_fired.emit(Vector3.ZERO, enemy.position, 10.0, enemy.position)
	assert_almost_eq(main.xp.experience, 0.0, 0.001, "XP waits for the projectile")
	for i in 12:
		await (Engine.get_main_loop() as SceneTree).physics_frame
	assert_eq(main.gems.gems.size(), 1, "the kill drops a gem, not experience")
	assert_almost_eq(main.xp.experience, 0.0, 0.001, "and nothing is banked until it is touched")
	main.player.position = Vector3(1.6, 0.0, 0.0)
	for i in 20:
		main.grant_xp(main.gems.tick(0.1, main.player.position, main.pickup_radius()))
	assert_almost_eq(main.xp.experience, 1.0, 0.001, "walking into it banks one XP")
	assert_almost_eq(main.kill_rate(), 0.2, 0.001, "kill contributes to current spawn rate")
	main.grant_xp(4.0)
	var draft := main.screen
	main.player.take_damage(main.player.health)
	assert_eq(main.screen, null, "defeat dismisses an open draft")
	draft.tick(30.0)
	assert_eq(main.hud.result_title.text, "Wizard defeated", "zero health ends the solo run")
	assert_true(main.get_tree().paused, "defeat stops the arena")
	main.get_tree().paused = false
	main.free()

func test_the_run_clock_feeds_the_spawner() -> void:
	var main := await _arena()
	assert_true(main != null, "the default arena loads")
	if main == null:
		return
	# A silenced room: the tick must not spawn, so the assertion is about the
	# wire from the run clock into the spawner, not about the horde.
	main.spawner.alive_cap = 0
	# A jumped clock would fire the 3:00 scroll and the 5:00 miniboss; those
	# timeline events are another test's subject, so the event cursor is parked.
	main.clock.time = 185.0
	main._last_event_at = 185.0
	main.tick(0.016)
	assert_almost_eq(main.spawner.minute, 185.016 / 60.0, 0.0001,
			"the run clock's minute reaches the spawner")
	# `_elite_chance()` read zero forever because `spawner.minute` was never
	# assigned. 185 s is still before 6:00, where the roll is legitimately zero,
	# so a clock past six minutes is what proves the roll is live.
	main.clock.time = 361.0
	main._last_event_at = 361.0
	main.tick(0.016)
	assert_almost_eq(main.spawner.minute, 361.016 / 60.0, 0.0001,
			"and it moves with the clock")
	assert_true(main.spawner._elite_chance() > 0.0,
			"past 6:00 the elite roll is finally live")
	main.free()
