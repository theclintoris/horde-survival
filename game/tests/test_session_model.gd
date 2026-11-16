extends TestCase

func _session() -> SessionModel:
	var model := SessionModel.new()
	model.add_player(1)
	model.add_player(2)
	model.begin({})
	return model

func test_unresolved_until_both_pick() -> void:
	var before := SessionModel.new()
	before.add_player(1)
	assert_eq(before.submit(1, 0), false, "no pause to submit into")
	var model := _session()
	assert_eq(model.submit(99, 0), false, "unknown player")
	model.submit(1, 2)
	assert_eq(model.resolved(), false, "one of two")

func test_two_simultaneous_picks_resolve_once() -> void:
	assert_eq(SessionModel.new().resolved(), true, "nothing pending resolves")
	var model := _session()
	model.submit(1, 0)
	model.submit(2, 1)
	assert_eq(model.resolved(), true, "resolved")
	assert_eq(model.take_picks().size(), 2, "both picks")
	assert_eq(model.take_picks().size(), 0, "consumed once")
	assert_eq(model.resolved(), true, "resolved stays true after take_picks")
	# A player who joins while the pause is open must also be able to pick, or
	# the pause can never resolve and the host waits forever.
	var late := _session()
	late.submit(1, 0)
	late.submit(2, 2)
	late.add_player(3)
	assert_eq(late.submit(3, 0), true, "late player can pick")
	assert_eq(late.resolved(), true, "late join does not strand the pause")

func test_disconnect_resolves_the_pause() -> void:
	var model := _session()
	model.submit(1, 0)
	model.remove_player(2)
	assert_eq(model.resolved(), true, "host not stranded")
	assert_eq(model.picks.has(2), false, "the disconnected pick is gone")
	assert_eq(model.take_picks(), {1: 0}, "only the live pick reaches the host")

func test_duplicate_submit_is_ignored() -> void:
	var model := _session()
	model.submit(1, 0)
	model.submit(1, 1)
	assert_eq(model.picks[1], 0, "first pick wins")
	# -1 is the "has not picked yet" sentinel, never a valid card index.
	assert_eq(model.submit(2, -1), false, "negative index is not a pick")
	assert_eq(model.picks[2], -1, "a rejected pick leaves the sentinel")
	assert_eq(model.take_picks(), {}, "still waiting on player 2")
	model.submit(2, 2)
	assert_eq(model.take_picks()[1], 0, "first pick survives resolution")
