extends TestCase

func test_every_arena_returns_to_its_start_after_a_lap_on_either_axis() -> void:
	var main := Main.new()
	main.profile_path = "user://test_arena_laps.json"
	main.start_run()
	for map_id in ArenaCatalog.Map.size():
		main.set_arena(map_id)
		var meters := [360, 480, 600][map_id] as int
		assert_eq(int(main.arena_span), meters, "each arena has its intended width")
		for axis in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
			main.player.position = Vector3.ZERO
			for step in meters * 2:
				main.move_hero(main.player, axis, 0.1)
				main._wrap_world()
			assert_almost_eq(main.player.position.length(), 0.0, 0.002, "walking a full lap returns to the start")
		var tile := Vector2i(-2, 3)
		var tiles_per_lap := Torus.cells_per_lap(main.arena_span)
		assert_eq(Torus.cell_seed(tile, main.arena_span),
			Torus.cell_seed(tile + Vector2i(tiles_per_lap, -tiles_per_lap), main.arena_span), "scenery repeats at the same lap")
	main.free()

func test_a_seam_preserves_the_projectile_path_and_the_horde_gap() -> void:
	var main := Main.new()
	main.profile_path = "user://test_arena_seam.json"
	main.set_arena(ArenaCatalog.Map.CALDERA)
	main.start_run()
	main.player.position = Vector3(300.5, 0.0, 12.0)
	var trailing := Enemy.new()
	trailing.position = Vector3(298.5, 0.0, 12.0)
	main.spawner.add_child(trailing)
	var bolt := Boulder.new()
	bolt.arena_span = main.arena_span
	main.add_child(bolt)
	bolt.launch(Vector3(297, 1.0, 12.0), Vector3(302.2, 0.0, 12.0), 10.0)
	var velocity := bolt._velocity
	main._wrap_world()
	assert_eq(main.player.position, Vector3(-299.5, 0, 12), "the player wraps at the Caldera boundary")
	assert_eq(trailing.position - main.player.position, Vector3(-2, 0, 0), "an enemy behind the seam stays behind the player")
	assert_eq(bolt._landing, Vector3(-297.8, 0, 12), "the same ground target is translated")
	assert_eq(bolt._velocity, velocity, "rebasing never changes aim or flight speed")
	main.free()

func test_projectiles_hit_their_fixed_path_and_allow_a_sidestep() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var area := Node3D.new()
	tree.root.add_child(area)
	var target := Main.WIZARD_SCENE.instantiate() as Wizard
	area.add_child(target)
	for style in ["rock", "arrow", "glob", "ember", "shard", "root"]:
		for dodge in [false, true]:
			target.position = Vector3.ZERO
			target.health = 100.0
			var shot := Boulder.new()
			shot.style = style
			area.add_child(shot)
			var aim := Vector3(0, 0.8, 0) if style in ["arrow", "shard"] else Vector3.ZERO
			assert_true(shot.launch(Vector3(0, 1, 4) if style != "root" else aim, aim, 12.0), "shot launches")
			await tree.physics_frame
			await tree.physics_frame
			if dodge:
				target.position.x = 3.0
			for frame in (125 if style == "glob" else 66):
				await tree.physics_frame
			assert_almost_eq(target.health, 100.0 if dodge else 88.0, 0.01, style + " follows the original trajectory")
			if is_instance_valid(shot):
				shot.free()
	area.free()

func test_sentinel_fissure_stays_on_the_warned_lane() -> void:
	var enemy := Enemy.new()
	enemy.configure(Enemy.Archetype.GRANITE_SENTINEL)
	var bait := Wizard.new()
	bait.position = Vector3(0.0, 0.0, 2.5)
	enemy.target = bait
	enemy._begin_swing()
	var lane := enemy.attack_warning()
	assert_eq(int(lane[5]), EnemyFootprint.Shape.LANE)
	bait.position.x = 3.0
	var ally := Wizard.new()
	ally.position = Vector3(0.0, 0.0, 3.1)
	enemy.targets.assign([bait, ally])
	enemy._advance_swing(bait.position, enemy._windup, 1.0)
	assert_eq(bait.health, 100.0, "the player stepped out of the warned lane")
	assert_eq(ally.health, 84.0, "an ally in the warned lane is hit")
	enemy.free()
	bait.free()
	ally.free()

func test_wisp_ring_has_a_safe_centre_and_skitter_checks_each_swipe() -> void:
	var ring := EnemyFootprint.make(Vector3.ZERO, Vector3.BACK, 4.0, 4.0, EnemyFootprint.Shape.RING)
	assert_true(not EnemyFootprint.contains(ring, Vector3(0.6, 0, 0), Wizard.BODY_RADIUS), "space inside the ring")
	assert_true(EnemyFootprint.contains(ring, Vector3(1.7, 0, 0), Wizard.BODY_RADIUS), "the ring itself hits")
	var skitter := Enemy.new()
	skitter.configure(Enemy.Archetype.MIRE_SKITTER)
	var target := Wizard.new()
	target.position = Vector3(0, 0, 1.1)
	skitter.target = target
	skitter._begin_swing()
	skitter._advance_swing(target.position, skitter._windup, 1.0)
	assert_almost_eq(target.health, 97.21, 0.001, "the first swipe lands")
	target.position.x = 2.1
	skitter._advance_swing(target.position, 0.18, 1.0)
	assert_almost_eq(target.health, 97.21, 0.001, "the second swipe independently checks position")
	skitter.free()
	target.free()

func test_a_guests_advertised_warning_matches_across_the_larger_seam() -> void:
	var guest := Main.new()
	guest.profile_path = "user://test_specialist_guest.json"
	guest.remote = true
	guest.start_run()
	guest.set_arena(ArenaCatalog.Map.CALDERA)
	guest.player.position = Vector3(-298, 0, 0)
	guest.guest = CoopGuest.new()
	guest.guest.attach(guest, null)
	var enemy_row := CoopProtocol.enemy_row(4, Enemy.Archetype.GRANITE_SENTINEL, Vector3(299, 0, 0), 1.0, false, 0)
	var lane := EnemyFootprint.make(Vector3(301, 0, 0), Vector3.RIGHT, 1.65, 4.2, EnemyFootprint.Shape.LANE)
	enemy_row.append_array([0, 20, 64, lane])
	var state := CoopProtocol.state_message(50.0, [], [enemy_row], [], [], {}, [], false, "")
	state["arena"] = ArenaCatalog.Map.CALDERA
	guest.guest.on_bytes(CoopProtocol.encode(state))
	var replica: Enemy = guest.guest.actors[4]
	assert_eq(replica.position, Vector3(-301, 0, 0), "the enemy is placed beside the guest rather than a map away")
	assert_eq(replica.remote_warning, lane, "the host's fixed footprint survives the wire")
	assert_eq(replica._nearby_point(Vector3(301, 0, 0)), Vector3(-299, 0, 0), "the area is drawn beside it")
	guest.free()
