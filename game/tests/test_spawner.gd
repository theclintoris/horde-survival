extends TestCase

## The room is the ramp clamped by the ceiling, and the feed is the larger of the
## trickle that opens a new room over FILL_SECONDS and the kill-driven refill.
## `tick` spends a fractional credit, so half a body per second really is half a
## body per second instead of a `ceil` wall.

func test_the_first_minute_rooms_ten_and_trickles_slowly() -> void:
	var spawner := Spawner.new()
	spawner.minute = 0.0
	assert_eq(spawner.ramp_room(0.0, 1), 10, "ten bodies in the first minute")
	assert_eq(spawner.ramp_room(2.9, 1), 10, "the room holds until 3:00")
	assert_almost_eq(spawner.fill_rate(0.0, 1), 0.5, 0.0001, "ten bodies over twenty seconds")
	assert_almost_eq(Spawner.FILL_SECONDS, 20.0, 0.0001, "the fill window is twenty seconds")
	spawner.free()

func test_the_ramp_holds_then_doubles() -> void:
	var spawner := Spawner.new()
	assert_eq(spawner.ramp_room(3.0, 1), 20, "doubles at 3:00")
	assert_eq(spawner.ramp_room(4.9, 1), 20, "and holds for two minutes")
	assert_eq(spawner.ramp_room(5.0, 1), 40, "doubles at 5:00")
	assert_eq(spawner.ramp_room(6.9, 1), 40, "holds")
	assert_eq(spawner.ramp_room(7.0, 1), 80, "doubles at 7:00")
	assert_eq(spawner.ramp_room(9.0, 1), 160, "doubles at 9:00")
	assert_eq(spawner.ramp_room(11.0, 1), 320, "the pure ramp runs past the ceiling")
	spawner.minute = 11.0
	assert_eq(spawner.room_now(1), 240, "the ceiling clamps the room at 11:00")
	spawner.free()

func test_a_crowd_doubles_the_room_not_the_feed() -> void:
	var spawner := Spawner.new()
	spawner.minute = 0.0
	assert_eq(spawner.ramp_room(0.0, 2), 20, "two players walk a double room")
	assert_eq(spawner.room_now(2), 20, "and the ceiling does not clamp it")
	assert_almost_eq(spawner.fill_rate(10.0, 2), 12.0, 0.0001,
			"the feed is the kill weight, not twice it")

	# The batch itself is not doubled either: two players walk a double room but
	# the kill-driven interval still buys the same three bodies.
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var a := Node3D.new()
	var b := Node3D.new()
	assert_eq(spawner.tick(0.25, 10.0, false, 1.0, [a, b]), 3,
			"a pair does not double the batch")
	for child in spawner.get_children():
		child.free()
	a.free()
	b.free()
	spawner.free()

func test_kill_pressure_outruns_the_trickle() -> void:
	var spawner := Spawner.new()
	spawner.minute = 0.0
	assert_almost_eq(spawner.fill_rate(10.0, 1), 12.0, 0.0001, "1.2x a kill rate of ten")
	assert_almost_eq(spawner.fill_rate(0.0, 1), 0.5, 0.0001, "no kills leaves the trickle")
	spawner.free()

func test_a_late_room_still_opens_over_twenty_seconds() -> void:
	var spawner := Spawner.new()
	# Past 11:00 the raw ramp runs to 320, 640, ... 2560 while the field's room
	# stays clamped at 240. Dividing that overshoot would open the whole field
	# in under two seconds; the room is 240, so the trickle is 12/s.
	spawner.minute = 20.0
	assert_eq(spawner.room_now(1), Spawner.DEFAULT_CAP, "twenty minutes is the ceiling")
	assert_almost_eq(spawner.fill_rate(0.0, 1), 12.0, 0.0001, "240 bodies over twenty seconds")
	spawner.minute = 11.0
	assert_almost_eq(spawner.fill_rate(0.0, 1), 12.0, 0.0001, "the first ceiling minute too")

	# NO_CAP keeps its meaning: the room is the raw ramp, so the trickle fills
	# that room over the same window (128/s at 20:00 for the 2560-body ramp).
	spawner.alive_cap = Spawner.NO_CAP
	spawner.minute = 20.0
	assert_almost_eq(spawner.fill_rate(0.0, 1), float(spawner.room_now(1)) / Spawner.FILL_SECONDS,
			0.0001, "an uncapped room fills over the same window")
	spawner.alive_cap = Spawner.DEFAULT_CAP

	# The symptom the rate causes: a late interval buys three bodies, not the
	# thirty-body wall the old 128/s trickle sprayed.
	spawner.minute = 20.0
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	assert_eq(spawner.tick(0.25, 0.0, false, 1.0, target), 3,
			"one interval buys a trickle, not a wall")
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()

func test_the_switches_still_work() -> void:
	var spawner := Spawner.new()
	spawner.alive_cap = 0
	spawner.minute = 30.0
	assert_eq(spawner.room_now(1), 0, "zero means no room")
	assert_almost_eq(spawner.fill_rate(10.0, 1), 0.0, 0.0001, "and no feed")
	assert_true(not spawner.should_spawn(10.0, 0, 1.0), "and no spawning")

	spawner.alive_cap = Spawner.NO_CAP
	assert_eq(spawner.room_now(1), spawner.ramp_room(30.0, 1), "NO_CAP removes the ceiling")
	assert_true(spawner.room_now(1) > Spawner.DEFAULT_CAP, "the ramp alone runs past 240")
	assert_true(spawner.should_spawn(0.0, 300, 1.0), "an explicit no-cap lets the field grow")

	spawner.minute = 0.0
	assert_eq(spawner.room_now(1), 10, "but the ramp still bounds an uncapped field")
	spawner.free()

func test_the_field_holds_the_ceiling_at_a_late_minute() -> void:
	var spawner := Spawner.new()
	spawner.minute = 30.0
	assert_eq(spawner.room_now(1), 240, "minute thirty is the ceiling")
	assert_true(not spawner.should_spawn(0.0, 240, 1.0), "a full field holds")
	assert_true(spawner.should_spawn(0.0, 239, 1.0), "one slot left lets the wave in")
	assert_eq(Spawner.DEFAULT_CAP, 240, "the default ceiling is 240")
	assert_eq(spawner.alive_cap, Spawner.DEFAULT_CAP, "and it is the one in force")
	spawner.free()

func test_the_minute_drives_the_elite_roll() -> void:
	var spawner := Spawner.new()
	spawner.minute = 3.0
	assert_almost_eq(spawner._elite_chance(), 0.0, 0.0001, "no elites before six")
	spawner.minute = 7.0
	assert_almost_eq(spawner._elite_chance(), Spawner.ELITE_SHARE, 0.0001,
			"and a share after")
	spawner.free()

func test_a_trickle_fills_the_room_and_stops() -> void:
	var spawner := Spawner.new()
	spawner.minute = 0.0
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	for i in 40:
		spawner.tick(0.25, 0.0, false, 1.0, target)
	assert_true(spawner.get_child_count() < 10,
			"ten seconds of trickle has not filled the room")
	for i in 360:
		spawner.tick(0.25, 0.0, false, 1.0, target)
	assert_eq(spawner.get_child_count(), 10, "the trickle stops at the room of ten")
	for i in 3:
		assert_eq(spawner.tick(0.25, 0.0, false, 1.0, target), 0,
				"a full room spawns nothing")
	for i in 40:
		spawner.tick(0.25, 0.0, false, 1.0, target)
	assert_eq(spawner.get_child_count(), 10, "and a full room never banks a burst")
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()

func test_a_full_room_banks_at_most_one_body() -> void:
	var spawner := Spawner.new()
	spawner.minute = 0.0
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	for i in 400:
		spawner.tick(0.25, 0.0, false, 1.0, target)
	assert_eq(spawner.get_child_count(), 10, "the room is full")
	for i in 40:
		spawner.tick(0.25, 0.0, false, 1.0, target)
	assert_eq(spawner.get_child_count(), 10, "and it stays full")

	# Open the room while the field is empty: the next minute lifts the room to
	# twenty. The full spell must not have banked a burst to cash in here, so the
	# first body after the trickle resumes is one, not a batch of twenty.
	spawner.minute = 3.0
	for child in spawner.get_children():
		child.free()
	assert_eq(spawner.get_child_count(), 0, "the field is empty again")
	var first_after := 0
	for i in 5:
		first_after = spawner.tick(0.25, 0.0, false, 1.0, target)
		if first_after > 0:
			break
	assert_eq(first_after, 1, "a full spell banks one body, not a burst")
	assert_eq(spawner.get_child_count(), 1, "and only one arrives")
	for i in 4:
		spawner.tick(0.25, 0.0, false, 1.0, target)
	assert_eq(spawner.get_child_count(), 1,
			"the trickle resumes slowly instead of cashing in credit")
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()

func test_a_minute_step_spends_no_banked_fill() -> void:
	var spawner := Spawner.new()
	spawner.minute = 0.0
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	# Fill the first room, then keep exactly one slot open: every interval earns
	# three bodies (kill rate ten) but the room only takes one, so a feed that
	# keeps its surplus would bank two bodies a second while the field holds.
	for i in 40:
		spawner.tick(0.1, 10.0, false, 1.0, target)
	assert_eq(spawner.get_child_count(), 10, "the first room is full")
	spawner.get_child(0).free()
	assert_eq(spawner.get_child_count(), 9, "one slot open")
	for i in 12:
		var spawned := 0
		for j in 3:
			spawned += spawner.tick(0.1, 10.0, false, 1.0, target)
		assert_eq(spawned, 1, "the open slot takes a body an interval")
		# The kill that reopens the slot the interval just filled.
		while spawner.get_child_count() > 9:
			spawner.get_child(spawner.get_child_count() - 1).free()
	assert_true(spawner._fill_credit <= 1.0 + 0.0001,
			"no surplus is banked while the room is one short")

	# The 3:00 step doubles the room to twenty, opening eleven slots. They must
	# take the trickle, not cash in a bank: one held body plus the interval's
	# three kill-driven bodies.
	spawner.minute = 3.0
	var opened := 0
	for j in 3:
		opened += spawner.tick(0.1, 10.0, false, 1.0, target)
	assert_eq(opened, 4, "the minute step spends one held body and one interval, not a bank")
	while spawner.get_child_count() > 0:
		spawner.get_child(0).free()
	target.free()
	spawner.free()

func test_a_burst_is_still_bounded_per_call() -> void:
	var spawner := Spawner.new()
	spawner.minute = 30.0
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	assert_eq(spawner.tick(0.25, 1000.0, false, 1.0, target), Spawner.MAX_PER_CALL,
			"no single call floods the field")
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()

func test_pause_interval_and_room_still_gate_the_feed() -> void:
	var spawner := Spawner.new()
	spawner.minute = 20.0
	spawner.alive_cap = 60
	assert_eq(spawner.should_spawn(100.0, 60, 1.0), false, "at cap")
	assert_eq(spawner.should_spawn(100.0, 59, 1.0), true, "below cap")
	assert_eq(spawner.should_spawn(0.0, 10, 1.0), true, "the trickle fills a low field")

	var target := Node3D.new()
	assert_eq(spawner.tick(1.0, 10.0, true, 1.0, null), 0, "paused, no target")
	assert_eq(spawner.tick(1.0, 10.0, false, 1.0, target), 0, "no scene, no spawn")

	# The spawn loop itself: a real scene and target, no tree. The spawner is
	# offset far enough from the origin (50 > 22 + 0.5 + 22) that no point on an
	# origin-centred ring can land inside the 22 m band, so a hard-coded
	# Vector3.ZERO centre always fails rather than sometimes passing.
	spawner.alive_cap = Spawner.DEFAULT_CAP
	spawner.minute = 0.0
	spawner.arena_center = Vector3(50.0, 0.0, 0.0)
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	assert_eq(spawner.tick(1.0, 10.0, true, 1.0, target), 0, "paused with a live scene")
	assert_eq(spawner.get_child_count(), 0, "paused spawned nothing")
	var spawned: int = spawner.tick(1.0, 10.0, false, 1.5, target)
	assert_eq(spawned, 3, "a kill rate of ten buys three bodies an interval")
	assert_eq(spawner.get_child_count(), 3, "children added")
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

	assert_eq(spawner.tick(0.1, 10.0, false, 1.0, target), 0, "interval gates the next batch")
	assert_eq(spawner.tick(0.2, 10.0, false, 1.0, target), 0, "a long frame is clamped, not banked")
	assert_eq(spawner.tick(0.05, 10.0, false, 1.0, target), 3, "the next interval fires")

	# The batch is clamped by the room left under the cap, not just by the cap
	# predicate: at three alive a thirty-strong batch would overshoot.
	var capped := Spawner.new()
	capped.minute = 0.0
	capped.alive_cap = 3
	capped.enemy_scene = spawner.enemy_scene
	assert_eq(capped.tick(1.0, 100.0, false, 1.0, target), 3, "batch clamped to the room left")
	assert_eq(capped.get_child_count(), 3, "never over the room")

	for child in capped.get_children():
		child.free()
	capped.free()
	for child in spawner.get_children():
		child.free()
	target.free()
	spawner.free()

func test_meadow_spawns_near_the_player_at_the_edge() -> void:
	var spawner := Spawner.new()
	# A late minute and a kill rate that buys a batch: this test is about the
	# annulus and the archetypes, not the trickle.
	spawner.minute = 30.0
	spawner.player_relative_radius = 45.0
	spawner.enemy_scene = load("res://combat/enemy.tscn")
	var target := Node3D.new()
	target.position = Vector3(41.5, 0, 0)
	for i in 60:
		spawner.tick(0.1, 10.0, false, 1.0, target)

	var roster := {}
	for enemy: Enemy in spawner.get_children():
		var distance := target.position.distance_to(enemy.position)
		assert_true(distance >= 15.99 and distance <= 22.01, "in the player-relative spawn annulus")
		assert_true(enemy.position.length() <= 45.01, "on the inner side of the treeline")
		roster[enemy.archetype] = true
	assert_true(roster.size() > 3, "a late batch includes specialist enemies")
	assert_true(roster.has(Enemy.Archetype.BONE_RAIDER), "the original opener still spawns")

	var deaths := [0]
	spawner.enemy_died.connect(func(_at, _value): deaths[0] += 1)
	var oldest := spawner.get_child(0)
	oldest.position = Vector3(-41.5, 0, 0)
	spawner.alive_cap = spawner.get_child_count()
	for i in 4:
		spawner.tick(0.1, 10.0, false, 1.0, target)
	assert_true(oldest.is_queued_for_deletion(), "a far-off enemy leaves when at cap")
	assert_eq(spawner.get_child_count(), spawner.alive_cap, "the nearby wave receives the free slot")
	assert_eq(deaths[0], 0, "recycling does not award kills")
	target.free()
	spawner.free()

func test_a_spawned_batch_is_handed_spread_bearings() -> void:
	var spawner := Spawner.new()
	spawner.minute = 20.0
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