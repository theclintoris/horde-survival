extends TestCase

func _ability() -> Ability:
	var node: Ability = track(Ability.new())
	node.definition = load("res://ability/arcane_bolt.tres")
	return node

func test_cadence_gates_casts() -> void:
	var ability := _ability()
	var target := Node3D.new()
	target.position = Vector3(1, 0, 0)
	ability.tick(0.02, [target])
	assert_eq(ability.casts, 1, "first cast is immediate")
	for i in 23:
		ability.tick(0.05, [target])
	assert_eq(ability.casts, 1, "not yet one cadence later")
	for i in 2:
		ability.tick(0.05, [target])
	assert_eq(ability.casts, 2, "one cadence later")
	target.free()
	ability.free()

func test_long_frame_fires_once_not_ten_times() -> void:
	var ability := _ability()
	var target := Node3D.new()
	target.position = Vector3(1, 0, 0)
	ability.tick(0.02, [target])
	ability.tick(5.0, [target])
	assert_eq(ability.casts, 1, "one cast per tick")
	target.free()
	ability.free()

func test_no_target_no_cast() -> void:
	var ability := _ability()
	ability.tick(2.0, [])
	assert_eq(ability.casts, 0, "no enemies")
	ability.free()

func test_targets_nearest_enemy_in_range() -> void:
	var ability := _ability()
	var near := Node3D.new()
	near.position = Vector3(3, 0, 0)
	var far := Node3D.new()
	far.position = Vector3(20, 0, 0)
	ability.tick(2.0, [far, near])
	assert_eq(ability.last_target, Vector3(3, 0, 0), "nearest")

	var gated := _ability()
	var outside := Node3D.new()
	outside.position = Vector3(15, 0, 0)
	gated.tick(2.0, [outside])
	assert_eq(gated.casts, 0, "out of range")

	near.free()
	far.free()
	outside.free()
	ability.free()
	gated.free()

func test_damage_matches_the_model() -> void:
	var ability := _ability()
	var target := Node3D.new()
	target.position = Vector3(1, 0, 0)
	ability.level = 1
	ability.tick(2.0, [target])
	assert_almost_eq(ability.last_damage, 18.0, 0.001, "L1 base")

	var bolt := Projectile.new()
	bolt.launch(Vector3.ZERO, Vector3(10, 0, 0), 18.0, 10.0)
	bolt._physics_process(0.5)
	assert_almost_eq(bolt.position.x, 5.0, 0.5, "projectile travels at the speed it was given")
	assert_almost_eq(bolt.damage, 18.0, 0.001, "projectile carries the hit damage")
	bolt.free()
	target.free()
	ability.free()
