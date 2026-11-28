extends TestCase

func _coop() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	main.start_run("wizard")
	main.spawn_guest_body(2, "cleric")
	return main

func _host() -> Main:
	var main := _coop()
	main.begin_party_pause()
	return main

## A Main in the running tree, so the pause really does freeze the process loop.
func _coop_in_tree() -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	tree.root.add_child(main)
	main.start_run("wizard")
	main.spawn_guest_body(2, "cleric")
	await tree.process_frame
	return main

func _solo_in_tree(local_remote: bool) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	main.remote = local_remote
	tree.root.add_child(main)
	main.start_run("wizard")
	await tree.process_frame
	return main

## The live card view's Actions row, found the way `CardScreen.set_actions_visible`
## finds it. Null when the scene has no Actions node, so a test can fail loudly
## instead of passing on a missing node.
func _actions_of(main: Main) -> Control:
	var view: CardScreen = null
	for child in main.get_children():
		if child is CardScreen:
			view = child
			break
	if view == null or not view.has_node("Actions"):
		return null
	return view.get_node("Actions") as Control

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
	assert_eq(model.seconds_left, 20.0, "exactly twenty seconds")

func test_the_guest_gets_no_draft_actions() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	main.remote = true
	main.start_run("wizard")
	assert_eq(main.draft_actions_visible(), false, "guests only pick")
	main.remote = false
	assert_eq(main.draft_actions_visible(), true, "the host keeps its toolbox")
	main.free()

## Fix 1: the party pause must freeze the world. `Main` stays INHERIT, so its
## own tick stops with the tree, and a dedicated always-on ticker is the only
## thing that moves the party deadline.
func test_the_pause_freezes_the_world_and_a_ticker_drives_the_deadline() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main := await _coop_in_tree()
	main.begin_party_pause()
	assert_eq(main.process_mode, Node.PROCESS_MODE_INHERIT, "Main must inherit the pause")
	assert_eq(tree.paused, true, "the tree is paused")
	assert_eq(main.can_process(), false, "the horde is frozen with the player")
	var ticker: Node = main._pause_ticker
	assert_true(ticker != null, "a pause ticker drives the deadline")
	assert_eq(ticker.process_mode, Node.PROCESS_MODE_ALWAYS, "the ticker may run while paused")
	var before: float = main._pick_time_left
	await tree.process_frame
	assert_true(main._pick_time_left < before, "the ticker advanced the party deadline")
	assert_true(main.submit_pick(1, 0), "host pick")
	assert_true(main.submit_pick(2, 0), "guest pick")
	assert_eq(tree.paused, false, "the tree resumes")
	assert_eq(main.can_process(), true, "the world runs again")
	assert_eq(main._pause_ticker, null, "the ticker is dropped on resolve")
	await tree.process_frame
	assert_true(not is_instance_valid(ticker), "the ticker node is freed")
	tree.paused = false
	main.free()

## Fix 2: the model the pause drops must not be able to apply a second card,
## and a refused late pick must change nothing once a session exists.
func test_a_resolved_pause_cannot_apply_a_second_card() -> void:
	var main := _host()
	var dead := main.screen
	assert_eq(main.pause_reason, "cards", "the pause reports a card pause")
	assert_true(main.submit_pick(1, 0), "host pick")
	assert_true(main.submit_pick(2, 0), "guest pick resolves the pause")
	assert_eq(main.session.is_pending(), false, "the vote is over")
	assert_eq(main.screen, null, "the pause dropped its model")
	assert_eq(main.pause_reason, "", "the resolved pause clears its reason")
	assert_true(dead.resolved, "the dropped model was retired first")
	var stats: Dictionary = main.build.stats.duplicate(true)
	var abilities: Array = main.build.abilities.duplicate(true)
	var imbue: String = main.build.imbue
	main._on_local_card_picked({"id": "stat_Damage", "kind": "stat", "stat": "Damage", "base": 99.0, "rarity": 4})
	dead.tick(20.0)
	assert_eq(main.build.stats, stats, "a late pick changes no stat")
	assert_eq(main.build.abilities, abilities, "a late pick changes no ability")
	assert_eq(main.build.imbue, imbue, "a late pick spends no imbue")
	assert_eq(main.clock.paused, false, "the clock stays resumed")
	main.free()

## Fix 3: a solo pause keeps the model's own 20 s auto-pick. The party-wide
## deadline must not force a random card on a solo run.
func test_a_solo_pause_keeps_the_model_deadline() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	main.start_run("wizard")
	main.begin_party_pause()
	assert_eq(main.session.is_pending(), true, "a solo pause is still a pending vote")
	main.tick_pick_timer(25.0)
	assert_eq(main._pick_time_left, 20.0, "the party deadline does not run solo")
	assert_eq(main.session.is_pending(), true, "the forced pick did not fire")
	assert_true(main.screen != null and not main.screen.resolved, "the card model is still live")
	main.screen.tick(20.0)
	assert_eq(main.session.is_pending(), false, "the model timeout resolves the pause")
	assert_eq(main.clock.paused, false, "the clock resumes")
	assert_eq(main.screen, null, "the screen is cleared")
	main.free()

## Fix 4: a picker who leaves mid-pause is forgotten, and the remaining vote can
## still resolve instead of waiting forever for a body that is gone.
func test_a_picker_leaving_mid_pause_does_not_hang_the_vote() -> void:
	var main := _host()
	assert_eq(main.session.is_pending(), true, "the pause is open")
	main.on_member_left(2)
	assert_eq(main.session.players, [1], "the session forgot the leaver")
	assert_eq(main.session.is_pending(), true, "the remaining picker still owes a pick")
	assert_true(main.submit_pick(1, 0), "the remaining pick resolves it")
	assert_eq(main.session.is_pending(), false, "resolved")
	assert_eq(main.clock.paused, false, "the clock resumes")
	main.on_member_left(2)
	assert_eq(main.screen, null, "a leave with nothing pending is a no-op")
	assert_eq(main.clock.paused, false, "the clock stays resumed")
	main.free()

## Fix 4b: a pause with no pickers at all must not leave the run frozen.
func test_a_pause_with_no_pickers_never_stays_paused() -> void:
	var main := _coop()
	for i in 3:
		main.party.on_defeated(1)
		main.party.on_defeated(2)
	assert_eq(main.picker_ids().size(), 0, "nobody is left to draft")
	main.begin_party_pause()
	assert_eq(main.session.is_pending(), false, "an empty vote resolves at once")
	assert_eq(main.clock.paused, false, "the run is not left paused")
	assert_eq(main.screen, null, "no screen survives an empty vote")
	main.free()

## Fix 5: the guest's cards come from its own class kit, never the host's.
func test_the_guest_draws_from_its_own_class_kit() -> void:
	var main := _coop()
	var cleric_ids := {}
	for row in ClassKit.rows_for("cleric"):
		if row is Dictionary:
			cleric_ids[str(row.get("id", ""))] = true
	assert_true(cleric_ids.has("mace") and not cleric_ids.has("meteor"),
			"the fixture separates the two kits")
	# Over many seeds the host's wizard pool would leak a wizard-only id, so
	# every spell card is inspected; a full screen always carries two of them.
	for i in 24:
		main.rng.seed = i + 1
		main.begin_party_pause()
		var spells := 0
		for card in main.pick_offers(2):
			var kind := str(card.get("kind", ""))
			if not ["aspect", "learn", "replace"].has(kind):
				continue
			spells += 1
			var id := str(card.get("ability_id", ""))
			assert_true(cleric_ids.has(id), "guest offer %s is not a wizard-only ability" % id)
			if kind == "replace":
				assert_true(cleric_ids.has(str(card.get("replaces", ""))), "the leaving spell is cleric too")
		assert_eq(spells, 2, "two spell cards per draw")
	main.free()

## Fix 6: the live card screen's toolbox follows the host flag.
func test_the_live_card_screen_shows_the_toolbox_only_for_the_host() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var guest := await _solo_in_tree(true)
	guest.begin_party_pause()
	var guest_actions := _actions_of(guest)
	assert_true(guest_actions != null, "the guest screen has its Actions node")
	if guest_actions != null:
		assert_eq(guest_actions.visible, false, "a guest does not own the draft toolbox")
	tree.paused = false
	guest.free()
	var host := await _solo_in_tree(false)
	host.begin_party_pause()
	var host_actions := _actions_of(host)
	assert_true(host_actions != null, "the host screen has its Actions node")
	if host_actions != null:
		assert_eq(host_actions.visible, true, "the host keeps the toolbox")
	tree.paused = false
	host.free()

## Fix 7: a reroll restarts the real deadline along with the displayed one.
func test_a_reroll_restarts_the_real_deadline() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_level_up.json"
	main.start_run("wizard")
	main.begin_party_pause()
	main._pick_time_left = 3.0
	main.screen.seconds_left = 3.0
	main._reroll_offers()
	assert_eq(main._pick_time_left, 20.0, "the real deadline restarts with the reroll")
	assert_eq(main.screen.seconds_left, 20.0, "the displayed countdown restarts too")
	main.free()

## Fix 7: a forced pick is drawn from the run's seeded rng, so a seed reproduces
## which card an idle picker receives.
func _forced_guest_build(seed_value: int) -> String:
	var main := _coop()
	main.rng.seed = seed_value
	main.begin_party_pause()
	main.tick_pick_timer(25.0)
	var guest := main.party.member(2)
	var snapshot := {
		"stats": guest.build.stats,
		"abilities": guest.build.abilities,
		"imbue": guest.build.imbue,
	}
	var text := var_to_str(snapshot)
	main.free()
	return text

func test_a_forced_pick_is_reproducible_from_the_run_seed() -> void:
	# Old code used the global randi(), whose state keeps moving between runs;
	# several seeds make that divergence overwhelmingly likely to show up.
	for seed_value in [11, 22, 33, 44, 55, 66]:
		var first := _forced_guest_build(seed_value)
		var second := _forced_guest_build(seed_value)
		assert_eq(first, second, "seed %d forces the same card twice" % seed_value)
