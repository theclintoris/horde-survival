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

func test_rally_revives_a_downed_guest_in_one_tick_and_arms_180_seconds() -> void:
	var main := _host()
	var cleric := main.party.member(1)
	var ally := main.party.member(2)
	var rally := _equip_rally(main, cleric)
	ally.wizard.set_max_health(120.0)
	ally.wizard.position = cleric.wizard.position + Vector3(6.0, 0, 0)
	main.tick(RunClock.MAX_STEP)
	assert_eq(rally.casts, 0, "a standing teammate does not trigger Rally")
	assert_almost_eq(rally.cooldown_fraction(), 1.0, 0.001, "Rally stays ready")
	ally.wizard.take_damage(500.0)
	ally.revive_progress = 2.0
	main.tick(RunClock.MAX_STEP)
	assert_eq(ally.state, Party.State.ALIVE, "a single tick skips the revive channel")
	assert_almost_eq(ally.wizard.health, 60.0, 0.001, "half of current maximum health")
	assert_almost_eq(ally.revive_progress, 0.0, 0.001, "ordinary channel ended")
	assert_eq(ally.deaths, 1, "the downing counted once")
	assert_true(ally.wizard.visible and ally.wizard.collision_layer == 1, "revived body is solid again")
	assert_eq(rally.casts, 1, "one cast")
	assert_almost_eq(rally._cooldown, 180.0, 0.001, "three-minute base cooldown is armed")
	assert_eq(rally.last_target, ally.wizard.position, "the animation targets the downed ally")
	ally.wizard.take_damage(500.0)
	main.tick(RunClock.MAX_STEP)
	assert_eq(ally.state, Party.State.DOWNED, "a second downing waits while Rally is on cooldown")
	main.free()

func test_a_guest_cleric_can_rally_the_host_with_reach() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_revive.json"
	main.start_run("wizard")
	main.spawn_guest_body(2, "cleric")
	var ally := main.party.member(1)
	var cleric := main.party.member(2)
	var rally := _equip_rally(main, cleric)
	ally.wizard.take_damage(500.0)
	cleric.wizard.position = ally.wizard.position + Vector3(6.3, 0, 0)
	main.tick(RunClock.MAX_STEP)
	assert_eq(rally.casts, 0, "base reach would miss")
	assert_eq(ally.state, Party.State.DOWNED, "no revive outside reach")
	main._apply_card_for(cleric, {"kind": "aspect", "ability_id": "rally", "aspect": "reach", "ranks": 1})
	main.tick(RunClock.MAX_STEP)
	assert_eq(ally.state, Party.State.ALIVE, "the host resolves the guest's upgraded Rally")
	assert_eq(rally.casts, 1, "the guest's spell handles the cast")
	main.free()

func test_rally_cannot_revive_an_out_or_disconnected_ally() -> void:
	var main := _host()
	var cleric := main.party.member(1)
	var ally := main.party.member(2)
	var rally := _equip_rally(main, cleric)
	ally.wizard.position = cleric.wizard.position
	ally.state = Party.State.OUT
	main.tick(RunClock.MAX_STEP)
	assert_eq(rally.casts, 0, "an eliminated teammate is ineligible")
	assert_eq(ally.state, Party.State.OUT, "the third death is final")
	ally.state = Party.State.DOWNED
	main.on_member_left(ally.id)
	main.tick(RunClock.MAX_STEP)
	assert_eq(rally.casts, 0, "a disconnected teammate is ineligible")
	main.free()

func test_rally_can_be_drafted_only_while_playing_coop() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_revive.json"
	main.start_run("cleric")
	main.ability_pool = ["rally"]
	# This seed takes the new-spell branch. The only eligible arrival is Rally.
	var context := main.build.as_context()
	var seed_for_learn := 0
	for i in 64:
		main.rng.seed = i
		if main.rng.randf() < CardDeck.NEW_SPELL_CHANCE:
			seed_for_learn = i
			break
	main.rng.seed = seed_for_learn
	assert_true(not _offers_rally(main._draw_offers(context)), "solo cannot offer Rally")
	main.spawn_guest_body(2, "wizard")
	main.rng.seed = seed_for_learn
	assert_true(_offers_rally(main._draw_offers(context)), "co-op can offer Rally")
	main.on_member_left(2)
	main.rng.seed = seed_for_learn
	assert_true(not _offers_rally(main._draw_offers(context)), "a departed teammate closes the pool")
	main.free()

func _offers_rally(offers: Array) -> bool:
	return offers.any(func(card): return card.get("ability_id") == "rally")

func _equip_rally(main: Main, cleric: PartyMember) -> Ability:
	main._apply_card_for(cleric, {"kind": "learn", "ability_id": "rally", "aspect": "speed", "ranks": 0})
	for spell: Ability in cleric.abilities:
		if spell.definition.id == "rally":
			return spell
	return null
