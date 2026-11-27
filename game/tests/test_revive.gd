extends TestCase

func _host() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_revive.json"
	main.start_run("cleric")
	main.spawn_guest_body(2, "wizard")
	return main

func test_a_killed_guest_is_downed_and_can_be_revived() -> void:
	var main := _host()
	var guest := main.party.member(2)
	guest.wizard.take_damage(500.0)
	assert_eq(guest.state, Party.State.DOWNED, "downed by damage")
	main.player.position = guest.wizard.position
	for i in int(Party.REVIVE_SECONDS / RunClock.MAX_STEP) + 1:
		main.tick(RunClock.MAX_STEP)
	assert_eq(guest.state, Party.State.ALIVE, "revived")
	assert_almost_eq(guest.wizard.health, guest.base_health * 0.5, 0.5, "half health")
	main.free()

func test_walking_away_resets_the_revive_bar() -> void:
	var main := _host()
	var guest := main.party.member(2)
	guest.wizard.take_damage(500.0)
	main.player.position = guest.wizard.position
	for i in 30:
		main.tick(RunClock.MAX_STEP)
	assert_true(main.revive_progress_of(2) > 2.0, "banked three seconds")
	main.player.position += Vector3(20, 0, 0)
	main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.revive_progress_of(2), 0.0, 0.0001, "reset by leaving")
	main.free()

func test_the_third_death_removes_the_player_from_the_party() -> void:
	var main := _host()
	var guest := main.party.member(2)
	for death in PartyMember.MAX_DEATHS:
		guest.wizard.health = 1.0
		guest.wizard.take_damage(10.0)
		main.tick(RunClock.MAX_STEP)
	assert_true(guest.is_out(), "out after three")
	assert_eq(main.picker_ids(), [1], "no longer a picker")
	assert_eq(main.session.players, [1], "no longer in the vote")
	assert_true(not guest.wizard.visible, "body hidden")
	main.free()

func test_both_dying_ends_the_run() -> void:
	var main := _host()
	main.party.member(2).wizard.take_damage(500.0)
	main.player.take_damage(500.0)
	main.tick(RunClock.MAX_STEP)
	assert_true(main._finished, "run is over")
	main.free()

func test_the_survivor_keeps_running_after_a_downing() -> void:
	var main := _host()
	main.party.member(2).wizard.take_damage(500.0)
	for i in 10:
		main.tick(RunClock.MAX_STEP)
	assert_true(not main._finished, "still running")
	assert_almost_eq(main.clock.time, 1.0, 0.02, "clock advanced")
	main.free()
