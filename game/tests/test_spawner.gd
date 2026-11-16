extends TestCase

func test_idle_floor_keeps_a_trickle() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(0.0, 1.0), 4, "four per second idle floor")
	spawner.free()

func test_kill_rate_raises_pressure() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(10.0, 1.0), 12, "1.2x kill rate")
	spawner.free()

func test_burst_is_bounded_per_frame() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(100.0, 1.0), 30, "clamped to 30 per call")
	spawner.free()

func test_cap_and_pause_block_spawning() -> void:
	var spawner := Spawner.new()
	spawner.alive_cap = 60
	assert_eq(spawner.should_spawn(100.0, 60, 1.0), false, "at cap")
	assert_eq(spawner.should_spawn(100.0, 59, 1.0), true, "below cap")
	assert_eq(spawner.tick(1.0, 10.0, true, 1.0, null), 0, "paused")
	assert_eq(spawner.tick(1.0, 10.0, false, 1.0, null), 0, "no scene, no spawn")

	# The spawn loop itself: a real scene, a real target, no tree.
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	var spawned: int = spawner.tick(1.0, 0.0, false, 1.5, target)
	assert_eq(spawned, 4, "idle trickle spawns")
	assert_eq(spawner.get_child_count(), 4, "children added")
	var first: CharacterBody3D = spawner.get_child(0)
	assert_almost_eq(first.max_health, 45.0, 0.001, "hp multiplier applied")
	assert_almost_eq(Vector2(first.position.x, first.position.z).length(), 22.0, 0.5, "spawned on the ring")
	assert_eq(spawner.tick(0.1, 0.0, false, 1.0, target), 0, "interval gates the next batch")
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()
