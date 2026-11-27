extends TestCase

## A transport that can push a datagram in without a socket. The real transport
## emits two arguments; this is the shape the guest has to survive.
class FakeTransport extends Transport:
	func deliver(peer_id: int, bytes: PackedByteArray) -> void:
		received.emit(peer_id, bytes)

func _fresh_guest_run() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_guest.json"
	main.remote = true
	main.start_run("cleric")
	return main

func _guest_run() -> Main:
	var main := _fresh_guest_run()
	# The host hands out the ids: the second player is 2. In play `attach` copies
	# `transport.local_id`; a test has no transport, so it says so itself.
	main.party.members[0].id = 2
	return main

func _state(players: Array, enemies: Array) -> Dictionary:
	return CoopProtocol.state_message(123.4, players, enemies, [], [], {}, [], false, "")

func _row(id: int, at: Vector3) -> Array:
	return CoopProtocol.player_row(id, "wizard" if id == 1 else "cleric", at,
			100.0, 100.0, 0.0, 3, 0.4, 0, 0, 0.0, "Arcane Bolt 3")

func test_a_received_state_reaches_the_guest() -> void:
	var main := _guest_run()
	var transport := FakeTransport.new()
	transport.local_id = 2
	var guest := CoopGuest.new()
	guest.attach(main, transport)
	var host_row := _row(1, Vector3(3, 0, 1))
	transport.deliver(1, CoopProtocol.encode(_state([host_row], [])))
	assert_true(main.party.member(1) != null, "the datagram created the host body")
	assert_almost_eq(main.party.member(1).wizard.position.x, 3.0, 0.0001, "at the host's position")
	main.free()

func test_a_state_before_the_id_is_known_moves_no_local_body() -> void:
	var main := _fresh_guest_run()
	var transport := FakeTransport.new()
	var guest := CoopGuest.new()
	guest.attach(main, transport)
	var local: Wizard = main.party.members[0].wizard
	var before := local.position
	var host_row := _row(1, Vector3(5, 0, 0))
	transport.deliver(1, CoopProtocol.encode(_state([host_row], [])))
	assert_eq(main.party.members.size(), 1, "no body for a row we cannot attribute yet")
	assert_almost_eq(local.position.x, before.x, 0.0001, "the host's row did not move our body")
	transport.local_id = 2
	transport.deliver(1, CoopProtocol.encode(_state([host_row], [])))
	assert_true(main.party.member(1) != null, "the host body exists once we know our id")
	assert_eq(main.party.members[0].id, 2, "we took the transport's id")
	assert_almost_eq(main.party.member(1).wizard.position.x, 5.0, 0.0001, "the host body is placed")
	main.free()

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

func test_a_non_array_enemies_state_keeps_the_actors() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	guest.apply(_state([], [CoopProtocol.enemy_row(4, 0, Vector3.ONE, 1.0, false, 0)]))
	var body: Node3D = guest.actors[4]
	var state := _state([], [])
	state["enemies"] = "not an array"
	state["paused"] = true
	guest.apply(state)
	assert_true(is_instance_valid(guest.actors.get(4)), "the actor is still there")
	assert_true(body.visible, "and still shown")
	assert_true(guest.paused, "the rest of the state still applied")
	main.free()

func test_a_bad_health_field_does_not_build_a_body() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	guest.apply(_state([_row(1, Vector3(2, 0, 0))], []))
	var host_body: Wizard = main.party.member(1).wizard
	var bad: Array = _row(3, Vector3(9, 0, 9))
	bad[4] = {}
	guest.apply(_state([_row(1, Vector3(2, 0, 0)), bad], []))
	assert_true(main.party.member(3) == null, "the malformed row built nothing")
	assert_eq(main.party.members.size(), 2, "still just the two of us")
	assert_almost_eq(host_body.position.x, 2.0, 0.0001, "the good row's body is untouched")
	main.free()

func test_a_non_positive_player_id_builds_nothing() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	guest.apply(_state([_row(0, Vector3.ONE), _row(-1, Vector3.ONE)], []))
	assert_eq(main.party.members.size(), 2, "only the host's slot and ours")
	assert_true(main.party.member(0) == null and main.party.member(-1) == null,
			"zero and negative ids are not players")
	main.free()

func test_the_guest_never_advances_the_clock_or_spawner() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var row: Array = CoopProtocol.player_row(1, "wizard", Vector3.ZERO, 100.0, 100.0, 0.0, 1, 0.0, 0, 0, 0.0, "Arcane Bolt 1")
	guest.apply(_state([row], []))
	main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.clock.time, 123.4, 0.0001, "the host's tick is the guest's clock")
	assert_true(not main.clock.paused, "the snapshot is not paused")
	for i in 30:
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.clock.time, 123.4, 0.0001, "the guest never advances the clock itself")
	guest.apply(CoopProtocol.state_message(200.0, [row], [], [], [], {}, [], true, ""))
	main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.clock.time, 200.0, 0.0001, "the newest tick still drives it")
	assert_true(main.clock.paused, "a paused snapshot pauses the guest clock")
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

func test_a_missing_enemy_is_freed_after_two_seconds() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var enemy := CoopProtocol.enemy_row(6, 0, Vector3.ONE, 1.0, false, 0)
	guest.apply(_state([], [enemy]))
	guest.apply(_state([], []))
	var body: Node3D = guest.actors[6]
	guest.interpolate(1.0)
	assert_true(guest.actors.has(6), "still hidden under two seconds")
	guest.interpolate(1.01)
	assert_true(not guest.actors.has(6), "freed after two seconds")
	assert_true(body.is_queued_for_deletion(), "the body is queued free")
	main.free()

func test_a_freed_actor_is_replaced() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	var enemy := CoopProtocol.enemy_row(7, 0, Vector3.ONE, 1.0, false, 0)
	guest.apply(_state([], [enemy]))
	var body: Node3D = guest.actors[7]
	body.free()
	guest.apply(_state([], [enemy]))
	assert_true(is_instance_valid(guest.actors.get(7)), "a fresh body replaces the freed one")
	main.free()

func test_guest_enemies_do_not_block_the_local_body() -> void:
	var main := _guest_run()
	var guest := CoopGuest.new()
	guest.attach(main, null)
	guest.apply(_state([], [CoopProtocol.enemy_row(3, 0, Vector3.ONE, 1.0, false, 0)]))
	var body: Node3D = guest.actors[3]
	assert_eq(body.collision_layer, 0, "no layer")
	assert_eq(body.collision_mask, 0, "no mask")
	main.free()
