extends TestCase

## The steering seam exists so a test can ask what a body would do this frame
## without a physics step, a tree, or a rig. Everything below drives it directly.

## A standing target that records what a lunge does to it, so the charge can be
## proven to deal damage without building a Wizard.
class BiteCounter extends Node3D:
	var hits := 0
	var total := 0.0

	func take_damage(amount: float, element: String = "") -> void:
		hits += 1
		total += amount

func _body(kind: int, at: Vector3, slot: int) -> Enemy:
	var enemy := Main.ENEMY_SCENE.instantiate() as Enemy
	enemy.configure(kind)
	enemy.set_slot(slot)
	enemy.position = at
	track(enemy)
	return enemy

func _target(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	track(node)
	return node

func _steer(enemy: Enemy, speed := -1.0) -> Vector3:
	var pace := enemy.move_speed() if speed < 0.0 else speed
	return enemy.steer_velocity(enemy.target.position - enemy.position, 1.0 / 60.0, pace)

func _slot_point(enemy: Enemy, at: Vector3) -> Vector3:
	return at + Vector3(cos(enemy.slot_angle), 0.0, sin(enemy.slot_angle)) * enemy._standoff

## Some tests need a real tree: the throw only releases from inside one, and the
## boulder's parent is the point of the exercise.
func _run() -> Main:
	var main := Main.new()
	_tree().root.add_child(main)
	main.start_run()
	main.spawner.alive_cap = 0
	main.ability._cooldown = 60.0
	await _tree().physics_frame
	return main

func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

## How many rocks the guard has released under this host. The first rock lands
## and frees itself inside a second, so an empty count means "no new release".
func _rocks(under: Node) -> int:
	var count := 0
	for child in under.get_children():
		if child is Boulder:
			count += 1
	return count

func test_a_raider_steers_straight_at_its_target() -> void:
	var enemy := _body(Enemy.Archetype.BONE_RAIDER, Vector3(0.0, 0.0, 10.0), 0)
	enemy.target = _target(Vector3.ZERO)
	var velocity := _steer(enemy, 1.0)
	assert_almost_eq(velocity.x, 0.0, 0.001, "no sideways drift")
	assert_almost_eq(velocity.z, -1.0, 0.001, "one metre per second straight at the target")

func test_a_raider_in_reach_stands_still() -> void:
	var enemy := _body(Enemy.Archetype.BONE_RAIDER, Vector3(0.0, 0.0, 0.70), 0)
	enemy.target = _target(Vector3.ZERO)
	assert_eq(_steer(enemy), Vector3.ZERO, "in reach it holds for the swing")

func test_a_target_on_top_of_a_raider_produces_no_velocity() -> void:
	var enemy := _body(Enemy.Archetype.BONE_RAIDER, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	assert_eq(enemy.steer_velocity(Vector3.ZERO, 1.0 / 60.0, 1.0), Vector3.ZERO, "an overlapping target asks for no movement")

func test_a_guard_waits_on_its_ring_while_the_cooldown_runs() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.position = _slot_point(enemy, Vector3.ZERO)
	enemy._contact_cooldown = 1.0
	assert_eq(_steer(enemy), Vector3.ZERO, "a guard on its ring waits out the cooldown")

func test_a_guard_enters_the_throw_once_its_cooldown_is_ready() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.position = _slot_point(enemy, Vector3.ZERO)
	enemy._phase = Enemy.Phase.HOLD
	enemy._throw_cd_left = 0.0
	var velocity := _steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.THROW, "a guard whose throw clock is ready plants")
	assert_eq(velocity, Vector3.ZERO, "and holds still on its ring")
	assert_almost_eq(enemy._throw_left, enemy._throw_windup, 0.001, "the wind-up starts whole")

func test_a_guard_falls_back_outward_after_a_swing() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(2.0, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._contact_cooldown = 0.5
	var velocity := _steer(enemy)
	assert_almost_eq(velocity.length(), enemy.move_speed() * 0.70, 0.001, "back out at the guard's walk")
	assert_true(velocity.dot(enemy.position) > 0.0, "away from the target, not toward it")

func test_a_guard_falls_back_at_the_slower_speed_it_is_given() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(2.0, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._contact_cooldown = 0.5
	assert_almost_eq(_steer(enemy, 2.0).length(), 2.0 * 0.70, 0.001, "a chilled guard retreats at 0.70 of the speed it was given")

func test_a_guard_in_reach_strikes_instead_of_falling_back() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(0.6, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._contact_cooldown = 0.0
	assert_eq(_steer(enemy), Vector3.ZERO, "the strike wins over the ring")

func test_a_guard_backs_out_even_when_it_is_still_in_reach() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(0.6, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._contact_cooldown = 0.3
	var velocity := _steer(enemy)
	assert_true(velocity.length() > 0.0, "a body mid-swing does not stand in reach")
	assert_true(velocity.dot(enemy.position) > 0.0, "it leaves the pile while the cooldown runs")

## The stop range is measured to the player, not to the ring: at 8.5 m a guard
## with a ready clock is still outside it, so it keeps walking in. The ring is
## not where the throw waits any more — the 6 m stop range is.
func test_a_guard_too_far_to_throw_keeps_walking_with_a_ready_clock() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.position = Vector3(0.0, 0.0, 8.5)
	enemy._phase = Enemy.Phase.CLOSE
	enemy._throw_cd_left = 0.0
	var gap := (enemy._slot_point() - enemy.position).length()
	assert_true(
		gap > Enemy.ARRIVE_RADIUS * 2.0,
		"the guard is %.1f m off its ring, so it is still closing" % gap
	)
	for i in 10:
		var velocity := _steer(enemy)
		assert_eq(enemy._phase, Enemy.Phase.CLOSE, "8.5 m out, a ready clock only walks")
		assert_almost_eq(velocity.length(), enemy.move_speed(), 0.001, "at its own walk, not a dart")
	assert_true(enemy._throw_left <= 0.0, "and it never planted")

func test_a_guard_stops_once_it_is_close_enough_to_throw() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.position = Vector3(0.0, 0.0, 5.5)
	enemy._phase = Enemy.Phase.CLOSE
	enemy._throw_cd_left = 0.0
	assert_true(
		(enemy._slot_point() - enemy.position).length() > Enemy.ARRIVE_RADIUS * 2.0,
		"the guard is off its ring: the plant must not wait for the slot"
	)
	var velocity := _steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.THROW, "inside 6 m a ready guard plants where it stands")
	assert_eq(velocity, Vector3.ZERO, "and holds still")
	assert_almost_eq(enemy._throw_left, enemy._throw_windup, 0.001, "with the whole wind-up owed")

func test_a_guard_with_a_running_clock_keeps_walking_inside_the_stop_range() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.position = Vector3(0.0, 0.0, 5.5)
	enemy._phase = Enemy.Phase.CLOSE
	enemy._throw_cd_left = 0.5
	var velocity := _steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.CLOSE, "a clock still owing time does not plant")
	assert_almost_eq(velocity.length(), enemy.move_speed(), 0.001, "it keeps walking")
	assert_almost_eq(enemy._throw_cd_left, 0.5 - 1.0 / 60.0, 0.001, "and the clock runs down")

## The bug the owner reported: the clock only ticked in HOLD, which a kiting
## player's sliding slot never let the guard reach. It now ticks on every step
## the guard walks, so a ready clock meets the guard when it finally gets close.
func test_the_throw_clock_runs_while_the_guard_walks() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var host := Node3D.new()
	track(host)
	tree.root.add_child(host)
	var target := Node3D.new()
	track(target)
	host.add_child(target)
	await tree.physics_frame
	var guard := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	host.add_child(guard)
	guard.global_position = Vector3(0.0, 0.0, 12.0)
	guard.target = target
	guard._phase = Enemy.Phase.CLOSE
	guard._throw_cd_left = 1.0
	for i in 60:
		await tree.physics_frame
	assert_almost_eq(guard._throw_cd_left, 0.0, 0.0001, "one second of walking drains the 1.0 s clock")
	assert_eq(guard._phase, Enemy.Phase.CLOSE, "12 m out, it is still too far to throw")
	assert_true(guard.velocity.length() > 0.0, "so the guard is still walking")
	host.free()

func test_the_ring_moves_with_the_target() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(4.5, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	var here := enemy._slot_point()
	var elsewhere := _target(Vector3(10.0, 0.0, 0.0))
	enemy.target = elsewhere
	assert_almost_eq(enemy._slot_point().x - 10.0, here.x, 0.001, "the same bearing around the new player")

func test_a_boss_guard_ignores_the_ring() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	enemy.make_boss("Warden", 8.0, "Fire")
	enemy.target = _target(Vector3.ZERO)
	enemy.position = _slot_point(enemy, Vector3.ZERO)
	enemy._contact_cooldown = 1.0
	assert_almost_eq(_steer(enemy).length(), enemy.move_speed(), 0.001, "a boss walks straight in, cooldown or not")

func test_the_guard_holds_a_ring_outside_melee_reach() -> void:
	var guard := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	assert_true(guard._standoff > 2.0, "the guard waits outside melee reach")
	assert_true(guard._surrounds, "and it is the body that owns the ring")

func test_consecutive_bodies_get_far_apart_bearings() -> void:
	var a := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	var b := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 1)
	assert_true(absf(angle_difference(a.slot_angle, b.slot_angle)) > 1.0, "a batch does not share one lane")

func test_a_guard_holds_still_on_its_ring_while_its_throw_cooldown_runs() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.position = _slot_point(enemy, Vector3.ZERO)
	enemy._phase = Enemy.Phase.HOLD
	enemy._throw_cd_left = 0.5
	enemy._contact_cooldown = 0.5
	var velocity := _steer(enemy)
	assert_eq(velocity, Vector3.ZERO, "the hold waits, it does not creep in")
	assert_eq(enemy._phase, Enemy.Phase.HOLD, "still holding")
	assert_almost_eq(enemy._throw_cd_left, 0.5 - 1.0 / 60.0, 0.001, "the throw clock runs")

func test_a_guard_enters_the_throw_when_its_cooldown_expires() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.position = _slot_point(enemy, Vector3.ZERO)
	enemy._phase = Enemy.Phase.HOLD
	enemy._throw_cd_left = 0.001
	var velocity := _steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.THROW, "the last tick of the clock starts the throw")
	assert_eq(velocity, Vector3.ZERO, "planted, not walking")
	assert_almost_eq(enemy._throw_left, enemy._throw_windup, 0.001, "and it owes the whole wind-up")

func test_the_guard_throw_numbers_are_the_spec_numbers() -> void:
	var guard := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	assert_true(guard._throws, "the guard is the body that owns the throw")
	assert_almost_eq(guard._throw_windup, 0.55, 0.0001, "throw wind-up")
	assert_almost_eq(guard._throw_cd, 3.0, 0.0001, "throw cadence")
	assert_almost_eq(guard._throw_stop, 6.0, 0.0001, "stop range")

## The wind-up is real physics time, not just a field on the page: 33 ticks at
## 60 Hz are the 0.55 s plant, and the rock appears on the tick the clock reaches
## zero. One tick more covers double accumulation: 33 subtractions of 1/60 from
## 0.55 leave 4.9e-17, so the `== 0.0` test only holds on the next tick.
func test_a_real_throw_releases_a_boulder_at_the_end_of_the_windup() -> void:
	Boulder.reset_budget()
	var tree := Engine.get_main_loop() as SceneTree
	var host := Node3D.new()
	track(host)
	tree.root.add_child(host)
	var target := Node3D.new()
	track(target)
	host.add_child(target)
	var guard := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	host.add_child(guard)
	guard.target = target
	guard.global_position = guard._slot_point()
	guard._phase = Enemy.Phase.THROW
	guard._throw_left = guard._throw_windup
	assert_almost_eq(guard._throw_left, 0.55, 0.0001, "the plant starts at the spec's 0.55 s")
	# `physics_frame` fires before `_physics_process`, so one await more than the
	# ticks wanted: 35 awaits are 34 ticks.
	for i in 35:
		await tree.physics_frame
	assert_almost_eq(guard._throw_left, 0.0, 0.0001, "the wind-up clock has counted down to zero")
	assert_eq(_rocks(host), 1, "and the planted guard has released a Boulder")
	host.free()

## The cadence is release -> next plant, so a second rock takes `_throw_cd`
## (3.0 s of HOLD) plus another 0.55 s wind-up. 170 ticks (2.83 s) in, the first
## rock has long since landed, so any rock in the host would be a second one.
func test_a_second_rock_waits_out_the_whole_cadence() -> void:
	Boulder.reset_budget()
	var tree := Engine.get_main_loop() as SceneTree
	var host := Node3D.new()
	track(host)
	tree.root.add_child(host)
	var target := Node3D.new()
	track(target)
	host.add_child(target)
	var guard := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	host.add_child(guard)
	guard.target = target
	guard.global_position = guard._slot_point()
	guard._phase = Enemy.Phase.THROW
	guard._throw_left = guard._throw_windup
	for i in 35:
		await tree.physics_frame
	assert_eq(_rocks(host), 1, "the first rock is out")
	# 171 awaits are 170 ticks: 2.83 s after the release, inside the 3.0 s clock.
	for i in 171:
		await tree.physics_frame
	assert_eq(_rocks(host), 0, "no second rock inside the 3.0 s cadence")
	# 181 ticks after the release the clock clamps to zero (180 subtractions land
	# 5.7e-15 short, so `== 0.0` holds one tick later): the guard plants again.
	for i in 12:
		await tree.physics_frame
	assert_eq(guard._phase, Enemy.Phase.THROW, "at 3.0 s the guard plants again")
	assert_eq(_rocks(host), 0, "a plant is not a release")
	for i in 35:
		await tree.physics_frame
	assert_eq(_rocks(host), 1, "the second rock comes at the end of its own 0.55 s wind-up")
	host.free()

## A plant is committed: once THROW starts, only the club can cancel it. The
## player running out of range must not waste the wind-up the guard paid for.
func test_a_planted_guard_throws_even_when_the_player_runs() -> void:
	Boulder.reset_budget()
	var main := await _run()
	track(main)
	var guard := Main.ENEMY_SCENE.instantiate() as Enemy
	guard.configure(Enemy.Archetype.BRIAR_GUARD)
	guard.set_slot(0)
	main.add_child(guard)
	guard.global_position = main.player.global_position + Vector3(0.0, 0.0, 5.5)
	guard.target = main.player
	guard._phase = Enemy.Phase.CLOSE
	guard._throw_cd_left = 0.0
	guard._pursue(1.0 / 60.0, guard.move_speed(), 1.0)
	assert_eq(guard._phase, Enemy.Phase.THROW, "close enough, the guard plants")
	main.player.global_position += Vector3(0.0, 0.0, -8.0)
	for i in 60:
		await _tree().physics_frame
	assert_eq(_rocks(main), 1, "a committed plant still throws after the player runs")
	main.free()

func test_a_guard_walks_again_after_it_throws() -> void:
	Boulder.reset_budget()
	var main := await _run()
	track(main)
	var guard := Main.ENEMY_SCENE.instantiate() as Enemy
	guard.configure(Enemy.Archetype.BRIAR_GUARD)
	guard.set_slot(0)
	main.add_child(guard)
	guard.global_position = main.player.global_position + Vector3(0.0, 0.0, 5.5)
	guard.target = main.player
	guard._phase = Enemy.Phase.CLOSE
	guard._throw_cd_left = 0.0
	guard._pursue(1.0 / 60.0, guard.move_speed(), 1.0)
	var thrown := false
	for i in 60:
		await _tree().physics_frame
		if _rocks(main) > 0:
			thrown = true
			break
	assert_true(thrown, "the guard let its rock go")
	var walked := false
	for i in 10:
		await _tree().physics_frame
		if guard.velocity.length() > 0.0:
			walked = true
			break
	assert_true(guard._throw_cd_left > 0.0, "the 3 s cadence is running")
	assert_true(walked, "and the guard walks again after the throw")
	main.free()

## The player-facing bug, end to end: a 2.0 m/s kite is slower than the guard's
## 2.25 m/s walk, so the guard closes the last of the gap and throws. The first
## cut never did, because the clock was frozen while it was stuck in CLOSE.
func test_a_guard_eventually_throws_at_a_slower_kite() -> void:
	Boulder.reset_budget()
	var main := await _run()
	track(main)
	var guard := Main.ENEMY_SCENE.instantiate() as Enemy
	guard.configure(Enemy.Archetype.BRIAR_GUARD)
	guard.set_slot(0)
	main.add_child(guard)
	guard.global_position = main.player.global_position + Vector3(0.0, 0.0, 5.5)
	guard.target = main.player
	var away := Vector3(0.0, 0.0, -1.0)
	var step := 1.0 / 60.0
	var thrown := false
	for i in 360:
		main.player.global_position += away * 2.0 * step
		await _tree().physics_frame
		if _rocks(main) > 0:
			thrown = true
			break
	assert_true(thrown, "a guard catches a 2.0 m/s kite and throws within 6 s")
	main.free()

func test_a_released_throw_starts_a_three_second_cooldown() -> void:
	Boulder.reset_budget()
	var tree := Engine.get_main_loop() as SceneTree
	var host := Node3D.new()
	track(host)
	tree.root.add_child(host)
	var target := Node3D.new()
	track(target)
	host.add_child(target)
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(0.0, 0.0, 5.0), 0)
	host.add_child(enemy)
	enemy.target = target
	enemy._phase = Enemy.Phase.THROW
	enemy._throw_left = 0.005
	_steer(enemy)
	assert_true(enemy._throw_ready, "the wind-up ends with a rock owed")
	var offset := target.position - enemy.position
	assert_true(enemy._release_throw(offset), "the budget accepts the rock")
	assert_almost_eq(enemy._throw_cd_left, 3.0, 0.001, "a release starts the 3 s cadence")
	host.free()

func test_a_club_swing_cancels_the_windup() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(0.0, 0.0, 0.60), 0)
	var counter := BiteCounter.new()
	counter.position = Vector3.ZERO
	track(counter)
	enemy.target = counter
	enemy._phase = Enemy.Phase.THROW
	enemy._throw_left = enemy._throw_windup
	enemy._contact_cooldown = 0.0
	enemy._pursue(1.0 / 60.0, enemy.move_speed(), 1.0)
	assert_eq(enemy._phase, Enemy.Phase.HOLD, "a target inside the club's reach cancels the throw")
	assert_almost_eq(enemy._attack_elapsed, 0.0, 0.001, "and the swing starts instead")
	assert_almost_eq(enemy._throw_left, 0.0, 0.001, "the wind-up is dropped, not frozen")
	for i in 40:
		enemy._pursue(1.0 / 60.0, enemy.move_speed(), 1.0)
	assert_eq(counter.hits, 1, "the club still lands with a throw clock in the body")

func test_a_guard_with_a_full_budget_waits_half_a_second() -> void:
	var main := await _run()
	track(main)
	Boulder.reset_budget()
	for i in Boulder.MAX_LIVE:
		var rock := Boulder.new()
		main.add_child(rock)
		assert_true(
			rock.launch(Vector3(0.0, 1.2, 10.0 + float(i)), Vector3.ZERO, 1.0),
			"a travelling rock spends a slot"
		)
	var guard := Main.ENEMY_SCENE.instantiate() as Enemy
	guard.configure(Enemy.Archetype.BRIAR_GUARD)
	guard.position = main.player.position + Vector3(0.0, 0.0, 5.0)
	main.add_child(guard)
	guard.target = main.player
	guard._phase = Enemy.Phase.THROW
	guard._throw_left = 0.005
	guard._pursue(1.0 / 60.0, guard.move_speed(), 1.0)
	assert_almost_eq(guard._throw_cd_left, 0.5, 0.001, "a refused throw retries in half a second")
	assert_true(not guard._throw_ready, "the release is spent either way")
	var rocks := 0
	for child in main.get_children():
		if child is Boulder:
			rocks += 1
	assert_eq(rocks, Boulder.MAX_LIVE, "the seventh rock is refused, not created")
	# Leave no guard or Main in the tree: the later physics-driven tests would
	# collide with it.
	main.free()

func test_a_boulder_never_lands_under_the_spawner() -> void:
	var main := await _run()
	track(main)
	Boulder.reset_budget()
	var guard := Main.ENEMY_SCENE.instantiate() as Enemy
	guard.configure(Enemy.Archetype.BRIAR_GUARD)
	main.spawner.add_child(guard)
	guard.global_position = main.player.global_position + Vector3(0.0, 0.0, 5.0)
	guard.target = main.player
	var before := main.spawner.get_child_count()
	var launched := guard._release_throw(main.player.global_position - guard.global_position)
	assert_true(launched, "the guard's rock goes out")
	assert_eq(
		main.spawner.get_child_count(),
		before,
		"the spawner's child count is the living field, not a rock rack"
	)
	var rocks := 0
	for child in main.get_children():
		if child is Boulder:
			rocks += 1
	assert_eq(rocks, 1, "the rock is parented to the player's parent, Main")
	main.free()

## The rock must never land under the Spawner: its child count is the living
## field. A target with no parent would otherwise fall back to the guard's own
## parent, which on the field is the spawner; that release is refused, not
## parked in the population counter.
func test_a_parentless_target_never_lands_its_rock_under_the_spawner() -> void:
	var main := await _run()
	track(main)
	Boulder.reset_budget()
	var guard := Main.ENEMY_SCENE.instantiate() as Enemy
	guard.configure(Enemy.Archetype.BRIAR_GUARD)
	main.spawner.add_child(guard)
	guard.global_position = main.player.global_position + Vector3(0.0, 0.0, 5.0)
	var orphan := Node3D.new()
	track(orphan)
	orphan.position = main.player.position
	guard.target = orphan
	var before := main.spawner.get_child_count()
	var launched := guard._release_throw(orphan.position - guard.position)
	assert_true(not launched, "the spawner is not a legal rock host, so the throw is refused")
	assert_eq(main.spawner.get_child_count(), before, "and nothing joins the living field")
	assert_almost_eq(guard._throw_cd_left, 0.5, 0.001, "the guard retries in half a second")
	assert_eq(Boulder._live, 0, "no rock was launched either")
	main.free()

## The other half of the fallback: with no target parent, a guard whose own
## parent is a plain node still throws, and the rock rides under that node.
func test_a_parentless_target_uses_the_guards_own_parent_for_the_rock() -> void:
	Boulder.reset_budget()
	var tree := Engine.get_main_loop() as SceneTree
	var host := Node3D.new()
	track(host)
	tree.root.add_child(host)
	var guard := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	host.add_child(guard)
	guard.global_position = Vector3(0.0, 0.0, 5.0)
	var orphan := Node3D.new()
	track(orphan)
	orphan.position = Vector3.ZERO
	guard.target = orphan
	assert_true(
		guard._release_throw(orphan.position - guard.position),
		"a plain parent is a legal host, so the throw goes out"
	)
	assert_eq(_rocks(host), 1, "the rock lands under the guard's own parent")
	assert_almost_eq(guard._throw_cd_left, 3.0, 0.001, "and the release starts the cadence")
	host.free()

func test_raiders_hounds_and_bosses_never_throw() -> void:
	var raider := _body(Enemy.Archetype.BONE_RAIDER, Vector3.ZERO, 0)
	var hound := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 1)
	var guard := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 2)
	assert_true(not raider._throws, "a raider never throws")
	assert_true(not hound._throws, "a hound never throws")
	assert_true(guard._throws, "the guard is the thrower")
	guard.make_boss("Warden", 8.0, "Fire")
	assert_true(not guard._throws, "a promoted guard drops the throw")
	var boss_hound := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 3)
	boss_hound.make_boss("Pack Alpha", 8.0, "Fire")
	assert_true(not boss_hound._throws, "and a promoted hound never had one")

func test_the_ring_puts_a_body_on_its_bearing_in_both_axes() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3.ZERO, 0)
	enemy.target = _target(Vector3.ZERO)
	enemy.slot_angle = 0.0
	var east := enemy._slot_point()
	assert_almost_eq(east.x, enemy._standoff, 0.001, "bearing zero sits east of the target")
	assert_almost_eq(east.z, 0.0, 0.001, "and not on the z axis")
	enemy.slot_angle = PI * 0.5
	var south := enemy._slot_point()
	assert_almost_eq(south.x, 0.0, 0.001, "a quarter turn sits on the z axis")
	assert_almost_eq(south.z, enemy._standoff, 0.001, "at the standoff distance")

func test_a_finished_swing_sends_a_guard_back_out_to_its_ring() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(0.6, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._attack_elapsed = enemy._windup + 0.25
	enemy._advance_swing(enemy.target.position - enemy.position, 0.02, 1.0)
	assert_eq(enemy._phase, Enemy.Phase.RECOVER, "a finished swing starts the retreat")
	assert_almost_eq(enemy._contact_cooldown, enemy._cooldown, 0.001, "and arms the cooldown")
	assert_true(_steer(enemy).dot(enemy.position) > 0.0, "the next step points off the pile")

func test_a_guard_retreats_more_slowly_than_it_walks() -> void:
	var guard := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(2.0, 0.0, 0.0), 0)
	guard.target = _target(Vector3.ZERO)
	guard._phase = Enemy.Phase.RECOVER
	guard._contact_cooldown = 0.5
	assert_almost_eq(_steer(guard).length(), guard.move_speed() * 0.70, 0.001, "the guard backs out at a walk")

func test_a_retreating_guard_turns_to_walk_away() -> void:
	var enemy := _body(Enemy.Archetype.BRIAR_GUARD, Vector3(2.0, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._contact_cooldown = 0.5
	var velocity := _steer(enemy)
	assert_almost_eq(enemy.pose_heading().dot(velocity.normalized()), 1.0, 0.01, "the rig faces where it runs")

func test_a_raider_never_gets_the_retreat_heading() -> void:
	var enemy := _body(Enemy.Archetype.BONE_RAIDER, Vector3(2.0, 0.0, 0.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.RECOVER
	enemy._facing = Vector3(1.0, 0.0, 0.0)
	assert_eq(enemy.pose_heading(), Vector3(1.0, 0.0, 0.0), "a raider keeps facing its target")

func test_a_hound_closes_at_charger_speed_out_of_charge_range() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 9.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._contact_cooldown = 0.0
	enemy._charge_cd_left = 0.0
	var velocity := _steer(enemy)
	assert_almost_eq(velocity.length(), 5.4, 0.001, "a hound hunts faster than the player")
	assert_almost_eq(enemy.move_speed(), 5.4, 0.001, "at the charger's speed")
	var to_target := (enemy.target.position - enemy.position).normalized()
	assert_almost_eq(velocity.normalized().dot(to_target), 1.0, 0.01, "straight at the target")
	assert_eq(enemy._phase, Enemy.Phase.CLOSE, "out of range it only closes")

func test_a_hound_winds_up_inside_charge_range() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 5.0), 0)
	enemy.target = _target(Vector3.ZERO)
	# The frame that starts the crouch is the frame it commits to nothing: the
	# crouch itself is next frame onward.
	assert_eq(_steer(enemy), Vector3.ZERO, "the trigger frame only starts the crouch")
	assert_eq(enemy._phase, Enemy.Phase.WINDUP, "inside charge range a hound crouches")
	var velocity := _steer(enemy)
	assert_almost_eq(velocity.length(), enemy.move_speed(), 0.001, "but keeps running the target down while it crouches")
	var to_target := (enemy.target.position - enemy.position).normalized()
	assert_almost_eq(velocity.normalized().dot(to_target), 1.0, 0.01, "straight at the target")
	assert_almost_eq(enemy._charge_left, enemy._charge_windup - 1.0 / 60.0, 0.001, "through the whole wind-up")
	# The crouch closes ground, not the heading: the lunge still locks its line
	# on the commit frame, so a sidestep during the crouch is the dodge window.
	assert_eq(enemy._charge_dir, Vector3.ZERO, "and the heading stays unlocked until the crouch ends")

## The player-facing bug: the crouch used to stand still, so a player holding W
## netted it out of the cycle and the lunge never caught them. This drives the
## real `_pursue` (inside the tree, because `move_and_slide` needs a physics
## space) against a target running directly away at exactly the player's 5.0 m/s.
func test_a_fleeing_target_is_run_down_and_lunged_once() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var hound := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 5.5), 0)
	var runner := BiteCounter.new()
	runner.position = Vector3.ZERO
	track(runner)
	tree.root.add_child(hound)
	tree.root.add_child(runner)
	# The body's transform has to reach the physics server before the first
	# `move_and_slide` or that call works off a stale position and every gap
	# measured after it is wrong.
	await tree.physics_frame
	hound.global_position = Vector3(0.0, 0.0, 5.5)
	runner.global_position = Vector3.ZERO
	hound.target = runner
	var step := 1.0 / 60.0
	var away := Vector3(0.0, 0.0, -1.0)
	var commit_frame := -1
	var lunge_start_gap := -1.0
	var hit_frame := -1
	var hit_gap := -1.0
	for i in 240:
		var gap := (runner.global_position - hound.global_position).length()
		var phase_before := hound._phase
		var hits_before := runner.hits
		hound._pursue(step, hound.move_speed(), 1.0)
		if hound._phase == Enemy.Phase.LUNGE and phase_before != Enemy.Phase.LUNGE:
			commit_frame = i
			lunge_start_gap = gap
		if runner.hits > hits_before:
			hit_frame = i
			hit_gap = gap
		if commit_frame >= 0 and hound._phase != Enemy.Phase.LUNGE:
			break
		runner.global_position += away * 5.0 * step
	var bubble := hound._strike_offset + hound._strike_radius + Wizard.BODY_RADIUS
	# 5.5 m trigger, the crouch closing 5.4 vs 5.0 (0.4 m/s of relative gain)
	# while the trigger frame itself does not move the hound, so the gap at
	# commit measures 5.44 m; the lunge closes 12 - 5 = 7 m/s for 0.6 s, which
	# leaves 1.24 m uncapped: inside the 1.48 m bubble, so the reach ends the
	# pass on the hit rather than running the body through the target.
	assert_almost_eq(lunge_start_gap, 5.44, 0.10, "the crouch closes 0.4 m/s on a 5.0 m/s runner")
	assert_almost_eq(lunge_start_gap - (hound._charge_speed - 5.0) * hound._charge_time, 1.24, 0.10, "the lunge arithmetic ends inside the bubble")
	assert_eq(runner.hits, 1, "the runner is caught exactly once on the charge")
	assert_true(hit_frame - commit_frame >= int(hound._charge_time * 60.0) - 6, "and near the end of the 0.6 s lunge")
	assert_true(hit_gap > bubble - 0.15 and hit_gap <= bubble, "the hit lands inside the %.2f m bubble" % bubble)
	assert_eq(hound._phase, Enemy.Phase.SKID, "the landed pass ends in the skid")

## The dodge window the owner kept: the heading locks at the end of the crouch,
## so a target that steps perpendicular once the lunge is committed is missed by
## that pass even though the hound now closes during the crouch.
func test_a_sidestep_off_the_locked_line_beats_the_lunge() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var hound := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 5.5), 0)
	var dodger := BiteCounter.new()
	dodger.position = Vector3.ZERO
	track(dodger)
	tree.root.add_child(hound)
	tree.root.add_child(dodger)
	await tree.physics_frame
	hound.global_position = Vector3(0.0, 0.0, 5.5)
	dodger.global_position = Vector3.ZERO
	hound.target = dodger
	var step := 1.0 / 60.0
	var sidestep := Vector3(1.0, 0.0, 0.0)
	# Stand still through the crouch, then step out on the commit frame.
	for i in 60:
		hound._pursue(step, hound.move_speed(), 1.0)
		if hound._phase == Enemy.Phase.LUNGE:
			break
	assert_eq(hound._phase, Enemy.Phase.LUNGE, "the crouch commits to a line")
	for i in 60:
		hound._pursue(step, hound.move_speed(), 1.0)
		if hound._phase != Enemy.Phase.LUNGE:
			break
		dodger.global_position += sidestep * 5.0 * step
	assert_eq(dodger.hits, 0, "a perpendicular 5.0 m/s step clears the locked line")
	assert_eq(hound._phase, Enemy.Phase.SKID, "and the missed pass still ends in the skid")

func test_a_wind_up_ends_in_a_lunge_along_the_locked_heading() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 5.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.WINDUP
	enemy._charge_left = 0.005
	var velocity := _steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.LUNGE, "the crouch becomes a lunge")
	assert_almost_eq(velocity.length(), enemy._charge_speed, 0.001, "at the lunge speed")
	var to_target := (enemy.target.position - enemy.position).normalized()
	assert_almost_eq(velocity.normalized().dot(to_target), 1.0, 0.01, "along the way it was pointed")
	assert_almost_eq(enemy._charge_dir.z, to_target.z, 0.001, "and the heading is locked at commit")

func test_a_lunge_does_not_turn_when_the_target_moves() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 0)
	enemy.target = _target(Vector3(0.0, 0.0, -5.0))
	enemy._phase = Enemy.Phase.LUNGE
	enemy._charge_left = enemy._charge_time
	enemy._charge_dir = Vector3(0.0, 0.0, -1.0)
	enemy.target.position = Vector3(6.0, 0.0, -1.0)
	var velocity := _steer(enemy)
	assert_almost_eq(velocity.x, 0.0, 0.001, "no sideways correction toward the moved target")
	assert_almost_eq(velocity.z, -enemy._charge_speed, 0.001, "still down the committed line")

## The early-out that hands a target in bite reach to the bite must not fire
## during a lunge: a body that froze there would stop mid-pass and never reach
## the skid or the cooldown. A sidestepped target sitting beside the committed
## line is exactly that case.
func test_a_lunge_beside_a_target_in_bite_reach_keeps_the_lunge() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 0)
	var counter := BiteCounter.new()
	counter.position = Vector3(1.0, 0.0, 0.2)
	track(counter)
	enemy.target = counter
	enemy._phase = Enemy.Phase.LUNGE
	enemy._charge_dir = Vector3(0.0, 0.0, -1.0)
	enemy._charge_left = enemy._charge_time
	enemy._contact_cooldown = 0.0
	var offset := counter.position - enemy.position
	assert_true(enemy.strike_reaches(offset, offset.normalized()), "the target sits inside bite reach")
	var velocity := enemy.steer_velocity(offset, 1.0 / 60.0, enemy.move_speed())
	assert_almost_eq(velocity.z, -enemy._charge_speed, 0.001, "but the committed lunge keeps its velocity")
	assert_almost_eq(enemy._charge_left, enemy._charge_time - 1.0 / 60.0, 0.0001, "and its clock keeps ticking")

func test_a_lunge_in_reach_hits_once_and_skids() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 0.7), 0)
	var counter := BiteCounter.new()
	counter.position = Vector3.ZERO
	track(counter)
	enemy.target = counter
	enemy._phase = Enemy.Phase.LUNGE
	enemy._charge_left = enemy._charge_time
	enemy._charge_dir = Vector3(0.0, 0.0, -1.0)
	enemy._contact_cooldown = 0.0
	var offset := counter.position - enemy.position
	assert_true(enemy._land_charge(offset), "the lunge lands")
	assert_eq(counter.hits, 1, "exactly one hit")
	assert_almost_eq(counter.total, enemy._damage * 1.5, 0.001, "for one and a half bites")
	assert_almost_eq(counter.total, 8.25, 0.001, "1.5 x the hound's 5.5 bite is the table's 8.25")
	assert_eq(enemy._phase, Enemy.Phase.SKID, "and the hound skids past")
	assert_true(not enemy._land_charge(offset), "the skid cannot land a second time")
	assert_eq(counter.hits, 1, "so the second call deals nothing")

func test_a_missed_lunge_skids_without_damage() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 0.7), 0)
	var counter := BiteCounter.new()
	counter.position = Vector3(6.0, 0.0, 0.0)
	track(counter)
	enemy.target = counter
	enemy._phase = Enemy.Phase.LUNGE
	enemy._charge_left = enemy._charge_time
	enemy._charge_dir = Vector3(0.0, 0.0, -1.0)
	enemy._contact_cooldown = 0.0
	assert_true(not enemy._land_charge(counter.position - enemy.position), "outside reach the lunge misses")
	assert_eq(counter.hits, 0, "and deals nothing")
	assert_eq(enemy._phase, Enemy.Phase.LUNGE, "the lunge runs to its end")
	enemy._charge_left = 0.0
	assert_eq(_steer(enemy), Vector3.ZERO, "the end of the lunge brakes")
	assert_eq(enemy._phase, Enemy.Phase.SKID, "into a skid")
	assert_eq(_steer(enemy), Vector3.ZERO, "and the skid does not chase")

func test_the_charge_waits_out_the_bite_cooldown() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 5.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._contact_cooldown = 0.3
	var velocity := _steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.CLOSE, "a body with a bite on cooldown keeps closing")
	assert_almost_eq(velocity.length(), enemy.move_speed(), 0.001, "at the hunt speed")
	assert_almost_eq(velocity.z, -5.4, 0.001, "and it is the chase, not a crouch")

func test_the_hound_charge_numbers_are_the_spec_numbers() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 0)
	assert_true(enemy._charges, "the hound is the body that owns the charge")
	assert_true(not enemy._surrounds, "and it no longer owns a place on the ring")
	assert_almost_eq(enemy.move_speed(), 5.4, 0.0001, "hunt speed")
	assert_almost_eq(enemy._charge_range, 5.5, 0.0001, "charge range")
	assert_almost_eq(enemy._charge_windup, 0.35, 0.0001, "charge wind-up")
	assert_almost_eq(enemy._charge_time, 0.6, 0.0001, "lunge time")
	assert_almost_eq(enemy._charge_speed, 12.0, 0.0001, "lunge speed")
	assert_almost_eq(enemy._charge_scale, 1.5, 0.0001, "charge damage multiple")
	assert_almost_eq(enemy._skid_time, 0.5, 0.0001, "skid time")
	assert_almost_eq(enemy._charge_cd, 1.2, 0.0001, "cooldown after a charge")

func test_the_charge_starts_at_five_and_a_half_metres_but_not_five_point_five_one() -> void:
	var at_edge := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 5.5), 0)
	at_edge.target = _target(Vector3.ZERO)
	_steer(at_edge)
	assert_eq(at_edge._phase, Enemy.Phase.WINDUP, "5.5 m is inside the trigger")
	var past_edge := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 5.51), 0)
	past_edge.target = _target(Vector3.ZERO)
	var velocity := _steer(past_edge)
	assert_eq(past_edge._phase, Enemy.Phase.CLOSE, "5.51 m is outside it")
	assert_almost_eq(velocity.length(), 5.4, 0.001, "so the hound keeps hunting")

func test_the_charge_cooldown_is_armed_at_commit_and_holds_off_the_next_wind_up() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 5.0), 0)
	enemy.target = _target(Vector3.ZERO)
	enemy._phase = Enemy.Phase.WINDUP
	enemy._charge_left = 0.005
	_steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.LUNGE, "the crouch commits")
	assert_almost_eq(enemy._charge_cd_left, 1.2, 0.001, "the commit frame arms the full 1.2 s cooldown")
	# The lunge (0.6 s) and the skid (0.5 s) take 1.1 s, all of it off the cooldown.
	for i in 66:
		_steer(enemy)
	assert_almost_eq(enemy._charge_cd_left, 0.1, 0.001, "1.1 s after the commit 0.1 s of cooldown is left")
	assert_true(enemy._phase != Enemy.Phase.WINDUP, "so the hound does not crouch again")
	for i in 5:
		_steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.CLOSE, "the skid has ended and the hound chases")
	assert_true(enemy._charge_cd_left > 0.0, "with the last of the cooldown still to burn")
	assert_true(enemy._phase != Enemy.Phase.WINDUP, "and still no crouch")
	for i in 6:
		_steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.WINDUP, "the next crouch waits the full 1.2 s after the commit")

func test_a_landed_charge_arms_the_bite_cooldown() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 0.7), 0)
	var counter := BiteCounter.new()
	counter.position = Vector3.ZERO
	track(counter)
	enemy.target = counter
	enemy._phase = Enemy.Phase.LUNGE
	enemy._charge_left = enemy._charge_time
	enemy._charge_dir = Vector3(0.0, 0.0, -1.0)
	enemy._contact_cooldown = 0.0
	assert_true(enemy._land_charge(counter.position - enemy.position), "the lunge lands")
	assert_almost_eq(enemy._contact_cooldown, enemy._cooldown, 0.001, "and the bite cooldown starts")
	assert_almost_eq(enemy._contact_cooldown, 0.64, 0.001, "for the hound's 0.64 s")

## The bite clock is what lets one body bite twice: without the per-frame tick a
## body takes one bite and then stands in reach forever.
func test_the_bite_cooldown_ticks_down_on_the_frames() -> void:
	var enemy := _body(Enemy.Archetype.BONE_RAIDER, Vector3.ZERO, 0)
	var counter := BiteCounter.new()
	counter.position = Vector3(0.0, 0.0, 10.0)
	track(counter)
	enemy.target = counter
	enemy._contact_cooldown = 0.3
	# A zero pace keeps this body in place: the tick is all this test watches,
	# and the target is out of reach so no swing can swallow the tick.
	for i in 60:
		enemy._pursue(1.0 / 60.0, 0.0, 1.0)
	assert_almost_eq(enemy._contact_cooldown, 0.0, 0.0001, "one second of frames burns the 0.3 s bite cooldown")
	assert_true(enemy._attack_elapsed < 0.0, "out of reach there was nothing to bite")
	# With the clock at zero the very next frame starts the bite.
	counter.position = Vector3.ZERO
	enemy.position = Vector3(0.0, 0.0, 0.7)
	enemy._pursue(1.0 / 60.0, 0.0, 1.0)
	assert_almost_eq(enemy._attack_elapsed, 0.0, 0.001, "the next bite starts as soon as the clock is off")
	for i in 25:
		enemy._pursue(1.0 / 60.0, 0.0, 1.0)
	assert_eq(counter.hits, 1, "and the bite lands")

func test_the_lunge_lands_one_hit_through_pursue() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 0.7), 0)
	var counter := BiteCounter.new()
	counter.position = Vector3(0.3, 0.0, 0.0)
	track(counter)
	enemy.target = counter
	enemy._phase = Enemy.Phase.LUNGE
	enemy._charge_left = enemy._charge_time
	enemy._charge_dir = Vector3(0.0, 0.0, -1.0)
	enemy._contact_cooldown = 0.0
	enemy._pursue(1.0 / 60.0, enemy.move_speed(), 1.0)
	assert_eq(counter.hits, 1, "the lunge through the pursue wiring lands one hit")
	assert_almost_eq(counter.total, enemy._damage * 1.5, 0.001, "for one and a half bites")
	assert_eq(enemy._phase, Enemy.Phase.SKID, "and the pass ends in the skid")
	assert_eq(enemy.velocity, Vector3.ZERO, "the landing frame stops the body")
	assert_true(enemy._facing.is_equal_approx(enemy._charge_dir), "with the rig still on the committed line")

func test_a_target_in_bite_reach_cancels_the_wind_up_and_bites() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 0.7), 0)
	var counter := BiteCounter.new()
	counter.position = Vector3(0.3, 0.0, 0.0)
	track(counter)
	enemy.target = counter
	enemy._phase = Enemy.Phase.WINDUP
	enemy._charge_left = 0.2
	enemy._contact_cooldown = 0.0
	var offset := counter.position - enemy.position
	enemy._pursue(1.0 / 60.0, enemy.move_speed(), 1.0)
	assert_eq(enemy._phase, Enemy.Phase.CLOSE, "a target that walks into the crouch cancels the wind-up")
	assert_almost_eq(enemy._attack_elapsed, 0.0, 0.001, "and the hound bites instead")
	assert_true(enemy._facing.dot(offset.normalized()) > 0.99, "facing the target it now bites")
	for i in 20:
		enemy._pursue(1.0 / 60.0, enemy.move_speed(), 1.0)
	assert_eq(counter.hits, 1, "one bite lands")
	assert_almost_eq(counter.total, enemy._damage, 0.001, "for a plain bite, not a charge")

func test_a_skidding_hound_cannot_begin_a_bite() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 0.7), 0)
	var counter := BiteCounter.new()
	counter.position = Vector3.ZERO
	track(counter)
	enemy.target = counter
	enemy._phase = Enemy.Phase.SKID
	enemy._skid_left = enemy._skid_time
	enemy._contact_cooldown = 0.0
	enemy._charge_left = 0.0
	for i in 6:
		enemy._pursue(1.0 / 60.0, enemy.move_speed(), 1.0)
	assert_almost_eq(enemy._skid_left, enemy._skid_time - 6.0 / 60.0, 0.001, "the skid clock keeps running")
	assert_true(enemy._attack_elapsed < 0.0, "no bite starts during the skid")
	for i in 34:
		enemy._pursue(1.0 / 60.0, enemy.move_speed(), 1.0)
	assert_eq(counter.hits, 0, "a skid cannot bite")
	assert_eq(enemy._phase, Enemy.Phase.CLOSE, "the skid runs its full 0.5 s and returns to the chase")

func test_a_boss_hound_chases_and_never_winds_up() -> void:
	var enemy := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 5.0), 0)
	enemy.make_boss("Pack Alpha", 8.0, "Fire")
	enemy.target = _target(Vector3.ZERO)
	enemy._contact_cooldown = 0.0
	enemy._charge_cd_left = 0.0
	var velocity := _steer(enemy)
	assert_almost_eq(velocity.length(), 5.4, 0.001, "a boss hound keeps the direct chase")
	var to_target := (enemy.target.position - enemy.position).normalized()
	assert_almost_eq(velocity.normalized().dot(to_target), 1.0, 0.01, "straight at the target")
	assert_eq(enemy._phase, Enemy.Phase.CLOSE, "and never crouches")
	for i in 30:
		_steer(enemy)
	assert_eq(enemy._phase, Enemy.Phase.CLOSE, "not even with the target inside charge range")

## A promotion can land on any frame, including the skid. The boss must start
## from a clean cycle: a stale SKID would refuse the bite start forever, because
## a boss never runs the charge branch that would tick the skid out.
func test_a_hound_promoted_mid_skid_starts_clean_and_bites() -> void:
	# Every transient charge field is live on the promotion frame.
	var stale := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3.ZERO, 0)
	stale.target = _target(Vector3.ZERO)
	stale._phase = Enemy.Phase.SKID
	stale._skid_left = 0.4
	stale._charge_left = 0.2
	stale._charge_cd_left = 0.9
	stale._charge_dir = Vector3(0.0, 0.0, -1.0)
	stale._attack_elapsed = 0.1
	# A stale bite cooldown and a stale heading: a promoted body would spend up
	# to 0.64 s unable to bite and would start the fight looking the wrong way.
	stale._contact_cooldown = 0.5
	stale._facing = Vector3(1.0, 0.0, 0.0)
	stale.make_boss("Pack Alpha", 8.0, "Fire")
	assert_eq(stale._phase, Enemy.Phase.CLOSE, "promotion drops the stale skid")
	assert_almost_eq(stale._skid_left, 0.0, 0.001, "and its clock")
	assert_almost_eq(stale._charge_left, 0.0, 0.001, "the charge clock")
	assert_almost_eq(stale._charge_cd_left, 0.0, 0.001, "the charge cooldown")
	assert_eq(stale._charge_dir, Vector3.ZERO, "and the locked heading")
	assert_almost_eq(stale._attack_elapsed, -1.0, 0.001, "a swing in flight is dropped")
	assert_almost_eq(stale._contact_cooldown, 0.0, 0.001, "the bite cooldown is cleared, so the first bite is not delayed")
	assert_eq(stale._facing, Vector3.BACK, "and the rig starts on its default heading")
	# A promoted hound still chases, and bites once it reaches its target.
	var boss := _body(Enemy.Archetype.BRAMBLE_HOUND, Vector3(0.0, 0.0, 4.0), 1)
	var counter := BiteCounter.new()
	counter.position = Vector3.ZERO
	track(counter)
	boss.target = counter
	boss._phase = Enemy.Phase.SKID
	boss._skid_left = boss._skid_time
	boss._contact_cooldown = 0.5
	boss.make_boss("Pack Alpha", 8.0, "Fire")
	var velocity := boss.steer_velocity(counter.position - boss.position, 1.0 / 60.0, boss.move_speed())
	assert_almost_eq(velocity.length(), boss.move_speed(), 0.001, "the promoted hound closes at its hunt speed")
	assert_almost_eq(velocity.z, -boss.move_speed(), 0.001, "straight at the target instead of freezing in the skid")
	boss.position = Vector3(0.0, 0.0, 0.7)
	boss._pursue(1.0 / 60.0, 0.0, 1.0)
	assert_almost_eq(boss._attack_elapsed, 0.0, 0.001, "and in reach it bites again")
	for i in 20:
		boss._pursue(1.0 / 60.0, 0.0, 1.0)
	assert_eq(counter.hits, 1, "the bite lands")
