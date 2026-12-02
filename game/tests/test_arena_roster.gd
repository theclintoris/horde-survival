extends TestCase

func test_all_twelve_archetypes_build_distinct_animated_rigs() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var root := tree.root
	var meshes := {}
	for kind in Enemy.Archetype.size():
		var body := Main.ENEMY_SCENE.instantiate() as Enemy
		body.configure(kind)
		body.set_physics_process(false)
		root.add_child(body)
		assert_eq(int(body.rig.model), int(ActorVisual.Model.BONE_RAIDER) + kind, "matches the wire id")
		assert_true(body.rig._parts.size() >= 6, "all moving parts are present")
		var mesh := body.rig._parts[&"body"] as MeshInstance3D
		meshes[mesh.mesh] = true
		body.rig.pose(Vector3.BACK, 3.0, 0.1, 0.2)
		assert_true(absf(body.rig._leg_left.rotation.x) > 0.05, "moves its legs")
		body.free()
	assert_eq(meshes.size(), 12, "no two types share a silhouette mesh")

func test_every_map_unlocks_all_twelve_types_with_different_weights() -> void:
	var mixes: Array = []
	for map in ArenaCatalog.Map.size():
		var observed := {}
		for sample in 1000:
			var roll := float(sample) / 1000.0
			assert_eq(ArenaCatalog.archetype(map, 0.25, roll), Enemy.Archetype.BONE_RAIDER, "readable opener")
			var kind := ArenaCatalog.archetype(map, 9.0, roll)
			observed[kind] = int(observed.get(kind, 0)) + 1
		assert_eq(observed.size(), 12, "complete late roster")
		mixes.append(observed)
	assert_true(mixes[1][Enemy.Archetype.MIRE_SKITTER] > mixes[0][Enemy.Archetype.MIRE_SKITTER], "fen favours flankers")
	assert_true(mixes[2][Enemy.Archetype.GRANITE_SENTINEL] > mixes[0][Enemy.Archetype.GRANITE_SENTINEL], "caldera favours tanks")

func test_moonfen_slows_walking_in_the_waters_visible_basin() -> void:
	var main := Main.new()
	var body := Wizard.new()
	var pool := ArenaCatalog.FEN_POOL
	var point := Vector3(pool.x, 0, pool.y)
	main.set_arena(ArenaCatalog.Map.FEN)
	body.position = point - Vector3(Torus.SPAN, 0, Torus.SPAN)
	var before := body.position
	main.move_hero(body, Vector2.RIGHT, 0.1)
	assert_almost_eq(body.position.x - before.x, Wizard.SPEED * 0.065, 0.001, "pool wraps with scenery and slows the body")
	body.position = Vector3.ZERO
	main.move_hero(body, Vector2.RIGHT, 0.1)
	assert_almost_eq(body.position.x, Wizard.SPEED * 0.1, 0.001, "dry land is normal speed")
	body.free()
	main.free()

func test_caldera_vent_warns_then_hits_once_per_cycle() -> void:
	var main := Main.new()
	main.profile_path = "user://test_arena_vent.json"
	main.set_arena(ArenaCatalog.Map.CALDERA)
	main.start_run()
	var vent := ArenaCatalog.VENT
	main.player.position = Vector3(vent.x, 0, vent.y)
	main.map_time = ArenaCatalog.VENT_WARNING
	var before := main.player.health
	main._tick_arena(0.2)
	assert_eq(main.player.health, before, "warning time is safe")
	main.map_time = ArenaCatalog.VENT_ERUPTION
	main._tick_arena(0.1)
	assert_eq(main.player.health, before - 14.0, "the eruption hits inside the ring")
	main._tick_arena(0.1)
	assert_eq(main.player.health, before - 14.0, "no per-frame damage inside one eruption")
	main.map_time += ArenaCatalog.VENT_PERIOD
	main._tick_arena(0.1)
	assert_eq(main.player.health, before - 28.0, "a later eruption can hit again")
	main.free()

func test_coop_snapshot_carries_the_arena_specialist_and_visible_shot() -> void:
	var host := Main.new()
	host.profile_path = "user://test_arena_host.json"
	host.set_arena(ArenaCatalog.Map.CALDERA)
	host.start_run()
	host.map_time = 7.4
	host.coop_host = CoopHost.new()
	host.coop_host.attach(Transport.new())
	var enemy := Main.ENEMY_SCENE.instantiate() as Enemy
	enemy.configure(Enemy.Archetype.CINDER_IMP)
	enemy.health = enemy.base_health
	enemy.max_health = enemy.base_health
	enemy._attack_elapsed = 0.12
	host.spawner.add_child(enemy)
	host._report_enemy_shot(Vector3(2, 1.2, 0), Vector3.ZERO, "ember")
	var guest := Main.new()
	guest.profile_path = "user://test_arena_guest.json"
	guest.remote = true
	guest.start_run()
	guest.guest = CoopGuest.new()
	guest.guest.attach(guest, null)
	guest.guest.on_bytes(CoopProtocol.encode(host.coop_host.state_for(host)))
	guest._apply_remote_clock()
	assert_eq(guest.map_id, ArenaCatalog.Map.CALDERA, "host chooses the arena")
	assert_almost_eq(guest.map_time, 7.4, 0.001, "vent timing matches")
	var replica := guest.guest.actors.values()[0] as Enemy
	assert_eq(replica.archetype, Enemy.Archetype.CINDER_IMP, "new ids travel on the existing enemy row")
	assert_true(replica.remote_attack >= 0.0, "attack progress reaches the guest")
	var found_shot := false
	for node in guest.get_children():
		if node is Boulder and node.cosmetic and node.style == "ember":
			found_shot = true
	assert_true(found_shot, "the guest receives a visual-only shot")
	guest.free()
	host.free()

func test_the_mender_heals_only_nearby_living_non_bosses() -> void:
	var group := Node3D.new()
	var mender := Enemy.new()
	mender.configure(Enemy.Archetype.ROOTBOUND_MENDER)
	group.add_child(mender)
	var wounded := Enemy.new()
	wounded.health = 7.0
	wounded.position.x = 2.0
	group.add_child(wounded)
	var far := Enemy.new()
	far.health = 7.0
	far.position.x = 9.0
	group.add_child(far)
	var boss := Enemy.new()
	boss.make_boss("Probe Boss", 3.0, "Fire")
	boss.health = 7.0
	group.add_child(boss)
	mender._mend_pack()
	assert_eq(wounded.health, 17.0, "heals a nearby ally")
	assert_eq(far.health, 7.0, "does not heal outside its radius")
	assert_eq(boss.health, 7.0, "no endless boss healing")
	group.free()



func test_guest_cannot_join_a_locked_host_arena() -> void:
	var main := Main.new()
	main.coop = CoopSession.new()
	main.add_child(main.coop)
	main.meta = MetaProgress.new()
	# This fixture only checks admission. A live rejection also closes the lobby
	# and displays the prerequisite after the current network callback completes.
	main._finished = true
	assert_true(main.allow_guest_arena(ArenaCatalog.Map.MEADOW), "starter arena admitted")
	assert_true(not main.allow_guest_arena(ArenaCatalog.Map.FEN), "locked arena rejected")
	main.meta.clear_arena(ArenaCatalog.Map.MEADOW)
	assert_true(main.allow_guest_arena(ArenaCatalog.Map.FEN), "unlocked arena admitted")
	assert_true(not main.allow_guest_arena(ArenaCatalog.Map.CALDERA), "no skipping ahead")
	main.free()
