extends TestCase

func _host() -> Array:
	var clock := RunClock.new()
	var model := SessionModel.new()
	model.add_player(1)
	model.add_player(2)
	var world := Node3D.new()
	var host := RunHost.new()
	host.attach(world, clock, model)
	host.add_child(world)
	return [host, clock]

func test_pause_freezes_the_clock() -> void:
	var pair := _host()
	var host: RunHost = pair[0]
	var clock: RunClock = pair[1]
	host.begin_level_up({})
	assert_true(clock.paused, "paused")
	clock.advance(1.0)
	assert_almost_eq(clock.time, 0.0, 0.001, "frozen")
	host.handle_pick(1, 0)
	assert_eq(clock.paused, true, "still paused after one pick")
	host.handle_pick(2, 0)
	assert_eq(clock.paused, false, "resumed after both picked")
	host.free()

func test_resolution_happens_exactly_once() -> void:
	var pair := _host()
	var host: RunHost = pair[0]
	var resumes := [0]
	host.level_up_resolved.connect(func(): resumes[0] += 1)
	host.begin_level_up({})
	host.handle_pick(1, 0)
	host.handle_pick(2, 0)
	host.handle_pick(1, 1)
	host.handle_pick(2, 2)
	assert_eq(resumes[0], 1, "one resume")
	host.free()

func test_disconnect_mid_pause_resumes_the_run() -> void:
	var pair := _host()
	var host: RunHost = pair[0]
	var clock: RunClock = pair[1]
	host.begin_level_up({})
	host.handle_pick(1, 0)
	host.handle_player_left(2)
	assert_eq(clock.paused, false, "not stranded")
	host.free()
