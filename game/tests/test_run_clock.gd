extends TestCase

func test_time_advances_when_running() -> void:
	var clock := RunClock.new()
	clock.advance(0.05)
	clock.advance(0.05)
	assert_almost_eq(clock.time, 0.10, 0.001, "time")

func test_time_frozen_while_paused() -> void:
	var clock := RunClock.new()
	clock.advance(0.10)
	clock.advance(0.10)
	clock.pause()
	clock.advance(0.10)
	clock.advance(5.0)
	assert_almost_eq(clock.time, 0.20, 0.001, "paused time")
	clock.resume()
	clock.advance(0.10)
	assert_almost_eq(clock.time, 0.30, 0.001, "resumed time")

func test_long_frame_is_clamped() -> void:
	var clock := RunClock.new()
	clock.advance(2.0)
	assert_almost_eq(clock.time, 0.10, 0.001, "clamped frame")

func test_time_never_passes_run_length() -> void:
	var clock := RunClock.new()
	for i in 9001:
		clock.advance(0.1)
	assert_almost_eq(clock.time, RunClock.RUN_LENGTH, 0.001, "run cap")

func test_target_ttk_drifts_down() -> void:
	var clock := RunClock.new()
	assert_almost_eq(clock.target_ttk(), 1.80, 0.001, "t=0")
	clock.time = 300.0
	assert_almost_eq(clock.target_ttk(), 1.50, 0.001, "t=5min")
	clock.time = 900.0
	assert_almost_eq(clock.target_ttk(), 0.90, 0.001, "t=15min")
