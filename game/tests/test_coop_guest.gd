extends TestCase

func _guest_run() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_guest.json"
	main.remote = true
	main.start_run("cleric")
	# The host hands out the ids: the second player is 2. In play `attach` copies
	# `transport.local_id`; a test has no transport, so it says so itself.
	main.party.members[0].id = 2
	return main

func _state(players: Array, enemies: Array) -> Dictionary:
	return CoopProtocol.state_message(10.0, players, enemies, [], [], {}, [], false, "")

func _row(id: int, at: Vector3) -> Array:
	return CoopProtocol.player_row(id, "wizard" if id == 1 else "cleric", at,
			100.0, 100.0, 0.0, 3, 0.4, 0, 0, 0.0, "Arcane Bolt 3")

func test_a_state_creates_the_other_body_once() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var host_row := _row(1, Vector3(2, 0, 3))
	var mine := _row(2, Vector3(1, 0, 0))
	guest.apply(_state([host_row, mine], []))
	guest.apply(_state([host_row, mine], []))
	assert_eq(main.party.members.size(), 2, "the host's body is created once")
	assert_almost_eq(main.party.member(1).wizard.position.x, 2.0, 0.0001, "the host body is positioned")
	assert_eq(main.party.members[0].id, 2, "the local body keeps its id")
	assert_eq(main.player, main.party.members[0].wizard, "the local body is still the one we move")
	main.free()

func test_the_guest_never_advances_the_clock_or_spawner() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var row: Array = CoopProtocol.player_row(1, "wizard", Vector3.ZERO, 100.0, 100.0, 0.0, 1, 0.0, 0, 0, 0.0, "Arcane Bolt 1")
	guest.apply(_state([row], []))
	var before := main.clock.time
	for i in 30:
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.clock.time, before, 0.0001, "clock does not move on the guest")
	assert_eq(main.spawner.get_child_count(), 0, "no enemy spawned locally")
	main.free()

func test_an_enemy_row_becomes_one_local_enemy() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var enemy := CoopProtocol.enemy_row(5, 1, Vector3(4, 0, 5), 0.5, false, 0)
	guest.apply(_state([], [enemy]))
	guest.apply(_state([], [enemy]))
	assert_eq(guest.actors.size(), 1, "one enemy actor")
	assert_eq(main.spawner.get_child_count(), 0, "the guest never uses the spawner")
	main.free()

func test_a_far_correction_snaps_and_a_near_one_does_not() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var local := Vector3(0, 0, 0)
	var near := guest.correction_for(1, local, Vector3(0.5, 0, 0))
	assert_eq(near, local, "within 0.75 m keeps the local position")
	var far := guest.correction_for(1, local, Vector3(3.0, 0, 0))
	assert_eq(far, Vector3(3.0, 0, 0), "beyond it snaps to the host")
	main.free()

func test_a_missing_enemy_is_hidden_not_popped() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var enemy := CoopProtocol.enemy_row(9, 0, Vector3.ONE, 1.0, false, 0)
	guest.apply(_state([], [enemy]))
	guest.apply(_state([], []))
	assert_true(guest.actors.has(9), "actor is kept for interpolation")
	assert_true(not guest.actors[9].visible, "but hidden")
	main.free()

func test_guest_enemies_do_not_block_the_local_body() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	guest.apply(_state([], [CoopProtocol.enemy_row(3, 0, Vector3.ONE, 1.0, false, 0)]))
	var body: Node3D = guest.actors[3]
	assert_eq(body.collision_layer, 0, "no layer")
	assert_eq(body.collision_mask, 0, "no mask")
	assert_true(not body.is_physics_processing(), "no AI on the guest")
	main.free()
