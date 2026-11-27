extends TestCase

func test_empty_stack_makes_all_three_hooks_no_ops() -> void:
	var mods := RunModifiers.new()
	var hooks := RunHooks.new(mods)
	var position := Vector3(2, 0, 3)
	assert_eq(hooks.on_kill(position, Vector3(10, 0, 10), 1.5), position, "blink is inert")
	assert_true(not hooks.consume_lethal(), "no lethal save")
	hooks.queue_repeat(10.0)
	assert_eq(hooks.tick(1.0), [], "nothing repeats")

func test_reapers_step_blinks_toward_the_cursor() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("on_kill_blink", 1.5)
	var hooks := RunHooks.new(mods)
	assert_eq(hooks.on_kill(Vector3.ZERO, Vector3(10, 0, 0), 1.5), Vector3(1.5, 0, 0), "blinks 1.5 m")

func test_reapers_step_never_overshoots_the_cursor() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("on_kill_blink", 1.5)
	var hooks := RunHooks.new(mods)
	assert_eq(hooks.on_kill(Vector3.ZERO, Vector3(1, 0, 0), 1.5), Vector3(1, 0, 0), "lands on the cursor")

func test_second_wind_survives_one_lethal_hit() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("survive_lethal", 1.0)
	var hooks := RunHooks.new(mods)
	assert_true(hooks.consume_lethal(), "first lethal hit is survived")
	assert_true(not hooks.consume_lethal(), "second lethal hit kills")
	assert_true(not hooks.consume_lethal(), "stays spent")

func test_echo_queues_a_quarter_of_the_hit() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("repeat_damage", 0.25)
	var hooks := RunHooks.new(mods)
	hooks.queue_repeat(40.0)
	assert_eq(hooks.tick(0.5), [10.0], "25% repeat lands after the delay")

func test_echo_repeat_is_not_returned_early() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("repeat_damage", 0.25)
	var hooks := RunHooks.new(mods)
	hooks.queue_repeat(40.0)
	assert_eq(hooks.tick(0.1), [], "not before the delay")
	assert_eq(hooks.tick(0.4), [10.0], "after the full delay")

func test_two_echo_hits_return_together_in_queue_order() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("repeat_damage", 0.25)
	var hooks := RunHooks.new(mods)
	hooks.queue_repeat(40.0)
	hooks.queue_repeat(8.0)
	assert_eq(hooks.tick(0.5), [10.0, 2.0], "both repeats in queue order")
	assert_eq(hooks.tick(1.0), [], "queue is emptied")
