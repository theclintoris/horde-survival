extends TestCase

func test_idle_floor_keeps_a_trickle() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(0.0, 1.0), 4, "four per second idle floor")
	assert_eq(spawner.spawn_count(0.0, 0.5), 2, "half a second, half the trickle")
	assert_eq(spawner.spawn_count(0.0, 0.1), 1, "a tenth of a second still spawns one")
	assert_almost_eq(Spawner.SPAWN_INTERVAL, 0.25, 0.0001, "quarter-second batch interval")
	spawner.free()

func test_kill_rate_raises_pressure() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(10.0, 1.0), 12, "1.2x kill rate")
	assert_eq(spawner.spawn_count(5.0, 1.0), 6, "weighted, not added: 1.2+5 would be 7")
	spawner.free()

func test_burst_is_bounded_per_call() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(100.0, 1.0), 30, "clamped to 30 per call")
	spawner.free()

func test_cap_and_pause_block_spawning() -> void:
	var spawner := Spawner.new()
	spawner.alive_cap = 60
	assert_eq(spawner.should_spawn(100.0, 60, 1.0), false, "at cap")
	assert_eq(spawner.should_spawn(100.0, 59, 1.0), true, "below cap")
	spawner.alive_cap = Spawner.NO_CAP

	var target := Node3D.new()
	assert_eq(spawner.tick(1.0, 10.0, true, 1.0, null), 0, "paused, no target")
	assert_eq(spawner.tick(1.0, 10.0, false, 1.0, target), 0, "no scene, no spawn")

	# The spawn loop itself: a real scene and target, no tree. The spawner is
	# offset far enough from the origin (50 > 22 + 0.5 + 22) that no point on an
	# origin-centred ring can land inside the 22 m band, so a hard-coded
	# Vector3.ZERO centre always fails rather than sometimes passing.
	spawner.arena_center = Vector3(50.0, 0.0, 0.0)
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	assert_eq(spawner.tick(1.0, 10.0, true, 1.0, target), 0, "paused with a live scene")
	assert_eq(spawner.get_child_count(), 0, "paused spawned nothing")
	var spawned: int = spawner.tick(1.0, 0.0, false, 1.5, target)
	assert_eq(spawned, 1, "one enemy per interval at the idle floor")
	assert_eq(spawner.get_child_count(), 1, "child added")
	var first: CharacterBody3D = spawner.get_child(0)
	assert_almost_eq(first.max_health, 45.0, 0.001, "hp multiplier applied")
	assert_almost_eq(first.health, 45.0, 0.001, "health filled to max")
	assert_eq(first.target, target, "target assigned, or the enemy never moves")
	assert_almost_eq(Vector2(first.position.x - 50.0, first.position.z).length(), 22.0, 0.5, "ring around arena_center")
	assert_almost_eq(first.position.y, 0.0, 0.001, "on the ground plane")

	var relayed: Array = []
	spawner.enemy_died.connect(func(at: Vector3, _value: float): relayed.append(at))
	first.died.emit(Vector3(1.0, 2.0, 3.0))
	assert_eq(relayed.size(), 1, "death relayed once")
	if relayed.size() == 1:
		assert_eq(relayed[0], Vector3(1.0, 2.0, 3.0), "position forwarded")

	assert_eq(spawner.tick(0.1, 0.0, false, 1.0, target), 0, "interval gates the next batch")
	assert_eq(spawner.tick(0.2, 0.0, false, 1.0, target), 0, "a long frame is clamped, not banked")
	assert_eq(spawner.tick(0.05, 0.0, false, 1.0, target), 1, "the next interval fires")

	# The batch is clamped by the room left under the cap, not just by the cap
	# predicate: at 59 alive a 30-strong batch would overshoot.
	var capped := Spawner.new()
	capped.alive_cap = 3
	capped.enemy_scene = spawner.enemy_scene
	assert_eq(capped.tick(1.0, 100.0, false, 1.0, target), 3, "batch clamped to the room left")
	assert_eq(capped.get_child_count(), 3, "never over the cap")

	for child in capped.get_children():
		child.free()
	capped.free()
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()

func test_meadow_spawns_near_the_player_at_the_edge() -> void:
	var spawner := Spawner.new()
	spawner.player_relative_radius = 45.0
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	target.position = Vector3(41.5, 0, 0)
	for i in 60:
		spawner.tick(0.1, 0.0, false, 1.0, target)

	var roster := {}
	for enemy: Enemy in spawner.get_children():
		var distance := target.position.distance_to(enemy.position)
		assert_true(distance >= 15.99 and distance <= 22.01, "in the player-relative spawn annulus")
		assert_true(enemy.position.length() <= 45.01, "on the inner side of the treeline")
		roster[enemy.archetype] = true
	assert_eq(roster.size(), 3, "all enemy types arrive during play")

	var deaths := [0]
	spawner.enemy_died.connect(func(_at, _value): deaths[0] += 1)
	var oldest := spawner.get_child(0)
	oldest.position = Vector3(-41.5, 0, 0)
	spawner.alive_cap = spawner.get_child_count()
	for i in 4:
		spawner.tick(0.1, 0.0, false, 1.0, target)
	assert_true(oldest.is_queued_for_deletion(), "a far-off enemy leaves when at cap")
	assert_eq(spawner.get_child_count(), spawner.alive_cap, "the nearby wave receives the free slot")
	assert_eq(deaths[0], 0, "recycling does not award kills")
	target.free()
	spawner.free()

func test_a_crowd_doubles_the_wave() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.spawn_count(0.0, 1.0, 2.0), 8, "two players spawn twice the idle trickle")
	assert_eq(spawner.spawn_count(10.0, 1.0, 2.0), 24, "and twice the kill pressure")
	assert_eq(spawner.spawn_count(0.0, 1.0, 0.5), 4, "a fraction never slows the floor")
	spawner.free()

func test_two_targets_spawn_two_bodies_per_batch() -> void:
	var spawner := Spawner.new()
	spawner.arena_center = Vector3(50.0, 0.0, 0.0)
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var a := Node3D.new()
	var b := Node3D.new()
	assert_eq(spawner.tick(0.25, 0.0, false, 1.0, [a, b]), 2, "a pair walks a double wave")
	assert_eq(spawner.get_child_count(), 2, "both spawned")
	spawner.free()
	a.free()
	b.free()

func test_the_field_holds_two_hundred_and_forty_bodies() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.alive_cap, Spawner.DEFAULT_CAP, "the default ceiling is 240")
	assert_eq(Spawner.DEFAULT_CAP, 240, "and the number is 240")
	assert_true(not spawner.should_spawn(0.0, 240, 1.0), "a full field holds")
	assert_true(spawner.should_spawn(0.0, 239, 1.0), "one slot left lets the wave in")
	spawner.free()

func test_a_ceiling_can_still_be_removed() -> void:
	var spawner := Spawner.new()
	spawner.alive_cap = Spawner.NO_CAP
	assert_true(spawner.should_spawn(0.0, 300, 1.0), "an explicit no-cap lets the field grow")
	spawner.free()

func test_a_cap_of_zero_still_silences_the_horde() -> void:
	var spawner := Spawner.new()
	spawner.alive_cap = 0
	assert_true(not spawner.should_spawn(0.0, 0, 1.0), "zero means no room")
	spawner.free()

func test_a_spawned_batch_is_handed_spread_bearings() -> void:
	var spawner := Spawner.new()
	spawner.arena_center = Vector3(50.0, 0.0, 0.0)
	spawner.player_relative_radius = 45.0
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	var spawned := spawner.tick(0.25, 10.0, false, 1.0, target)
	assert_true(spawned >= 2, "a batch of at least two")
	var first: Enemy = spawner.get_child(0)
	var second: Enemy = spawner.get_child(1)
	assert_true(absf(angle_difference(first.slot_angle, second.slot_angle)) > 1.0, "the batch is spread around the player")
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()
