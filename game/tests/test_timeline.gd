extends TestCase

const PATH := "res://run/timeline.json"

func _run(clock: RunClock, seconds: float) -> void:
	for i in int(round(seconds / RunClock.MAX_STEP)):
		clock.advance(RunClock.MAX_STEP)

func test_data_has_seven_events() -> void:
	var events := Timeline.load_events(PATH)
	assert_eq(events.size(), 7, "seven events")
	var at := []
	var kinds := []
	for event in events:
		at.append(event["at"])
		kinds.append(event["kind"])
	assert_eq(at, [180.0, 300.0, 360.0, 540.0, 600.0, 720.0, 900.0], "times in order")
	assert_eq(kinds, ["scroll", "miniboss", "scroll", "scroll", "miniboss", "scroll", "boss"], "kinds in order")

func test_a_scroll_fires_once_at_three_minutes() -> void:
	var clock := RunClock.new()
	var events := Timeline.load_events(PATH)
	_run(clock, 170.0)
	assert_eq(clock.due_events(events).size(), 0, "nothing yet")
	_run(clock, 10.0)
	var due := clock.due_events(events)
	assert_eq(due.size(), 1, "one event")
	assert_eq(due[0]["kind"], "scroll", "the scroll")
	assert_eq(clock.due_events(events).size(), 0, "never twice")

func test_every_crossed_event_is_returned_in_order() -> void:
	var clock := RunClock.new()
	var events := Timeline.load_events(PATH)
	_run(clock, 610.0)
	var due := clock.due_events(events)
	assert_eq(due.size(), 5, "180, 300, 360, 540 and 600 all crossed")
	assert_almost_eq(due[0]["at"], 180.0, 0.001, "first crossed")
	assert_almost_eq(due[4]["at"], 600.0, 0.001, "last crossed")

func test_the_clock_stops_at_the_run_end() -> void:
	assert_almost_eq(Timeline.RUN_END, 900.0, 0.001, "fifteen minutes")
	var clock := RunClock.new()
	clock.time = 899.95
	clock.advance(0.10)
	assert_almost_eq(clock.time, 900.0, 0.001, "clamped at the end")

func test_events_between_is_half_open() -> void:
	var events := Timeline.load_events(PATH)
	assert_eq(Timeline.events_between(events, 180.0, 360.0).size(), 2, "includes 180, excludes 360")
	assert_eq(Timeline.events_between(events, 0.0, 180.0).size(), 0, "excludes the upper bound")
