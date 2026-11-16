extends TestCase

func _session() -> SessionModel:
	var model := SessionModel.new()
	model.add_player(1)
	model.add_player(2)
	model.begin({})
	return model

func test_unresolved_until_both_pick() -> void:
	var model := _session()
	model.submit(1, 2)
	assert_eq(model.resolved(), false, "one of two")

func test_two_simultaneous_picks_resolve_once() -> void:
	var model := _session()
	model.submit(1, 0)
	model.submit(2, 1)
	assert_eq(model.resolved(), true, "resolved")
	assert_eq(model.take_picks().size(), 2, "both picks")
	assert_eq(model.take_picks().size(), 0, "consumed once")

func test_disconnect_resolves_the_pause() -> void:
	var model := _session()
	model.submit(1, 0)
	model.remove_player(2)
	assert_eq(model.resolved(), true, "host not stranded")

func test_duplicate_submit_is_ignored() -> void:
	var model := _session()
	model.submit(1, 0)
	model.submit(1, 1)
	assert_eq(model.picks[1], 0, "first pick wins")
	assert_eq(model.take_picks(), {}, "still waiting on player 2")
	model.submit(2, 2)
	assert_eq(model.take_picks()[1], 0, "first pick survives resolution")
