extends TestCase

func _target(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	return node

func test_waits_for_the_interval() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var inside := _target(Vector3(0, 0, -2.0))
	assert_eq(aura.tick(0.5, Vector3.ZERO, [inside]).size(), 0, "half an interval, no pulse")
	assert_eq(aura.pulses(), 0, "nothing pulsed")
	assert_eq(aura.tick(0.4, Vector3.ZERO, [inside]).size(), 0, "still short")
	assert_eq(aura.tick(0.2, Vector3.ZERO, [inside]).size(), 1, "past the interval, one pulse")
	inside.free()

func test_pulses_inside_targets_only() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var near := _target(Vector3(0, 0, -5.9))
	var far := _target(Vector3(0, 0, -6.5))
	var high := _target(Vector3(0, 40.0, -1.0))
	var r := aura.tick(1.0, Vector3.ZERO, [near, far, high])
	assert_eq(r.size(), 2, "near and directly above are inside the flat radius")
	assert_true(r.has(near) and r.has(high), "inside the flat radius")
	assert_true(not r.has(far), "outside the radius")
	near.free()
	far.free()
	high.free()

func test_a_new_target_is_picked_up_next_pulse() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var late := _target(Vector3(2.0, 0, 0))
	assert_eq(aura.tick(1.0, Vector3.ZERO, []).size(), 0, "nobody to pulse")
	assert_eq(aura.tick(1.0, Vector3.ZERO, [late]).size(), 1, "late arrival caught")
	late.free()

func test_one_pulse_per_tick_even_on_a_long_frame() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var inside := _target(Vector3(0, 0, -1.0))
	assert_eq(aura.tick(2.5, Vector3.ZERO, [inside]).size(), 1, "a long frame pulses once, not twice")
	assert_eq(aura.pulses(), 1, "one pulse recorded")
	assert_eq(aura.tick(0.6, Vector3.ZERO, [inside]).size(), 1, "the remainder carries")
	inside.free()
