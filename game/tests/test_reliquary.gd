extends TestCase

func _hold(reliquary: Reliquary, seconds: float) -> void:
	for i in int(round(seconds / 0.1)):
		reliquary.hold(0.1)

func test_half_a_hold_is_half_progress() -> void:
	var reliquary := Reliquary.new()
	reliquary.begin(Vector3(3.0, 0.0, 4.0))
	assert_eq(reliquary.origin, Vector3(3.0, 0.0, 4.0), "origin kept")
	assert_almost_eq(reliquary.progress(), 0.0, 0.001, "starts empty")
	_hold(reliquary, 10.0)
	assert_almost_eq(reliquary.progress(), 0.5, 0.001, "ten of twenty")

func test_twenty_seconds_opens_once() -> void:
	var reliquary := Reliquary.new()
	var opens := [0]
	reliquary.opened.connect(func() -> void: opens[0] += 1)
	reliquary.begin(Vector3.ZERO)
	_hold(reliquary, 20.0)
	assert_eq(opens[0], 1, "opened")
	assert_true(reliquary.is_open(), "marked open")
	assert_almost_eq(reliquary.progress(), 1.0, 0.001, "full")

func test_holding_an_open_reliquary_never_opens_again() -> void:
	var reliquary := Reliquary.new()
	var opens := [0]
	reliquary.opened.connect(func() -> void: opens[0] += 1)
	reliquary.begin(Vector3.ZERO)
	_hold(reliquary, 40.0)
	assert_eq(opens[0], 1, "still one")

func test_interrupt_resets_the_hold() -> void:
	var reliquary := Reliquary.new()
	reliquary.begin(Vector3.ZERO)
	_hold(reliquary, 15.0)
	assert_almost_eq(reliquary.progress(), 0.75, 0.001, "three quarters")
	reliquary.interrupt()
	assert_almost_eq(reliquary.progress(), 0.0, 0.001, "reset")

func test_a_hold_restarts_from_zero_after_an_interrupt() -> void:
	var reliquary := Reliquary.new()
	var opens := [0]
	reliquary.opened.connect(func() -> void: opens[0] += 1)
	reliquary.begin(Vector3.ZERO)
	_hold(reliquary, 15.0)
	reliquary.interrupt()
	_hold(reliquary, 19.5)
	assert_eq(opens[0], 0, "not yet")
	_hold(reliquary, 0.5)
	assert_eq(opens[0], 1, "opened on the last half second")
