extends TestCase

func _host() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	main.start_run("wizard")
	main.spawn_guest_body(2, "cleric")
	main.begin_party_pause()
	return main

func test_both_players_are_pickers() -> void:
	var main := _host()
	assert_eq(main.picker_ids(), [1, 2], "both pick")
	assert_eq(main.session.players, [1, 2], "the session knows both")
	assert_true(main.pick_offers(1).size() > 0, "host has offers")
	assert_true(main.pick_offers(2).size() > 0, "guest has offers")
	main.free()

func test_a_downed_player_is_still_a_picker_and_an_out_player_is_not() -> void:
	var main := _host()
	main.party.on_defeated(2)
	assert_eq(main.picker_ids(), [1, 2], "downed still picks")
	main.party.on_defeated(2)
	main.party.on_defeated(2)
	assert_eq(main.picker_ids(), [1], "out stops picking")
	main.free()

func test_the_pause_resolves_when_every_picker_has_chosen() -> void:
	var main := _host()
	assert_eq(main.session.resolved(), false, "waiting for both")
	assert_true(main.submit_pick(1, 0), "host pick accepted")
	assert_eq(main.session.resolved(), false, "one left")
	assert_true(main.submit_pick(2, 0), "guest pick accepted")
	assert_eq(main.session.resolved(), true, "resolved")
	main.free()

func test_a_pick_for_an_index_that_is_not_offered_is_refused() -> void:
	var main := _host()
	assert_eq(main.submit_pick(2, 99), false, "out-of-range index")
	assert_eq(main.submit_pick(9, 0), false, "unknown player")
	assert_eq(main.session.resolved(), false, "still waiting")
	main.free()

func test_twenty_seconds_forces_a_random_pick_for_the_idle_player() -> void:
	var main := _host()
	assert_true(main.submit_pick(1, 0), "the host picks")
	var offers_before: int = main.pick_offers(2).size()
	assert_true(offers_before > 0, "the idle player has offers")
	for i in 199:
		main.tick_pick_timer(0.1)
	assert_eq(main.session.resolved(), false, "not yet at 19.9 s")
	main.tick_pick_timer(0.1)
	assert_eq(main.session.resolved(), true, "forced at 20.0 s")
	assert_eq(main.pick_offers(2).size(), offers_before, "offers were not mutated")
	main.free()

func test_the_card_screen_model_defaults_to_twenty_seconds() -> void:
	var model := CardScreenModel.new()
	model.open([], {})
	assert_almost_eq(model.seconds_left, 20.0, 0.0001, "twenty seconds")

func test_the_guest_gets_no_draft_actions() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	main.remote = true
	main.start_run("wizard")
	assert_eq(main.draft_actions_visible(), false, "guests only pick")
	main.remote = false
	assert_eq(main.draft_actions_visible(), true, "the host keeps its toolbox")
	main.free()
