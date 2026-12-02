extends TestCase

func _host() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_coop_host.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	return main

func test_a_second_body_is_spawned_and_registered() -> void:
	var main := _host()
	var enemy := Enemy.new()
	main.spawner.add_child(enemy)
	enemy.position = Vector3(1.0, 0, 0)
	enemy.set_targets([main.player])
	var guest: Wizard = main.spawn_guest_body(2, "cleric")
	assert_eq(enemy.target, guest, "spawn re-aims existing enemies")
	assert_true(guest != null, "guest body exists")
	assert_eq(main.party.members.size(), 2, "two members")
	assert_eq(main.party.member(2).wizard, guest, "registered")
	assert_eq(main.members_alive(), 2, "both alive")
	main.free()

func test_each_body_carries_its_own_class_health() -> void:
	var main := _host()
	var guest: Wizard = main.spawn_guest_body(2, "cleric")
	assert_almost_eq(guest.max_health, 110.0, 0.0001, "cleric max health")
	# The wizard row's max_hp is 90, which `test_hero_select` already pins.
	assert_almost_eq(main.player.max_health, 90.0, 0.0001, "wizard max health")
	main.free()

func test_enemies_target_the_nearest_living_body() -> void:
	var main := _host()
	var guest: Wizard = main.spawn_guest_body(2, "cleric")
	var enemy := Enemy.new()
	main.add_child(enemy)
	enemy.position = Vector3(9.0, 0, 0)
	main.player.position = Vector3(0, 0, 0)
	guest.position = Vector3(10.0, 0, 0)
	enemy.set_targets([main.player, guest])
	enemy._pick_target()
	assert_eq(enemy.target, guest, "chases the closer body")
	main.free()

func test_a_downed_body_is_skipped_by_targeting() -> void:
	var main := _host()
	var guest: Wizard = main.spawn_guest_body(2, "cleric")
	main.party.on_defeated(2)
	# Main zeroes a downed body's health when it applies a death (Task 9); the
	# targeting rule only ever looks at health, so the fixture has to model that.
	guest.health = 0.0
	var enemy := Enemy.new()
	main.add_child(enemy)
	main.player.position = Vector3(0, 0, 0)
	guest.position = Vector3(1.0, 0, 0)
	enemy.set_targets([main.player, guest])
	enemy._pick_target()
	assert_eq(enemy.target, main.player, "downed body is not chased")
	main.free()

func test_the_spawn_ring_follows_the_centroid() -> void:
	var main := _host()
	var guest: Wizard = main.spawn_guest_body(2, "cleric")
	# An off-tree Main measures local positions; the centroid reads the same.
	main.player.position = Vector3(-10.0, 0, 0)
	guest.position = Vector3(10.0, 0, 0)
	assert_almost_eq(main.party.centroid().x, 0.0, 0.0001, "midpoint")
	main.free()

func test_a_drafted_card_reaches_only_the_picking_body() -> void:
	var main := _host()
	main.spawn_guest_body(2, "cleric")
	main._apply_and_resume({"kind": "learn", "ability_id": "mend", "aspect": Aspects.STRENGTH, "ranks": 0, "rarity": 0})
	assert_true(main.build.level_of("mend") >= 1, "host took mend")
	assert_eq(main.party.member(2).build.level_of("mend"), -1, "guest did not")
	main.free()

func test_a_guest_barrier_expires_on_its_own_clock() -> void:
	var main := _host()
	var guest: Wizard = main.spawn_guest_body(2, "cleric")
	var def := ClassKit.definition_for("cleric", "warding_light")
	main._cast_barrier(def, main.party.member(2))
	assert_almost_eq(guest.shield, 40.0, 0.001, "guest shield up")
	assert_almost_eq(main.player.shield, 0.0, 0.001, "host shield was never granted")
	for i in int(round(8.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(guest.shield, 0.0, 0.001, "guest shield expires")
	assert_almost_eq(main.player.shield, 0.0, 0.001, "host shield still untouched")
	main.free()

func test_a_guest_barrier_does_not_restart_the_host_clock() -> void:
	var main := _host()
	var guest: Wizard = main.spawn_guest_body(2, "cleric")
	var def := ClassKit.definition_for("cleric", "warding_light")
	main._cast_barrier(def)
	for i in 79:
		main.tick(RunClock.MAX_STEP)
	main._cast_barrier(def, main.party.member(2))
	for i in 5:
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.player.shield, 0.0, 0.001, "host clock still expired")
	assert_almost_eq(guest.shield, 40.0, 0.001, "guest shield still up")
	main.free()

func test_actual_healing_and_damage_are_scored_for_each_member() -> void:
	var main := _host()
	var other := main.spawn_guest_body(2, "cleric")
	other.health -= 15.0
	other.heal(30.0, 1)
	assert_almost_eq(main.run_score.row_for(1)[&"healing_given"], 15.0, 0.001, "only restored HP")
	assert_almost_eq(main.run_score.row_for(2)[&"healing_received"], 15.0, 0.001, "recipient is credited")
	other.health = 4.0
	other.take_damage(500.0)
	assert_almost_eq(main.run_score.row_for(2)[&"damage_received"], 4.0, 0.001, "overkill is excluded")
	assert_eq(main.run_score.row_for(1)[&"damage_received"], 0.0, "host did not take damage")
	main.free()

func test_guest_gems_level_up_the_whole_party() -> void:
	var main := _host()
	var guest := main.spawn_guest_body(2, "bard")
	guest.position = Vector3(15.0, 0.0, 0.0)
	main.gems.drop(guest.position, main.xp.next_threshold())
	main._collect_experience(0.1)
	assert_true(main.gems.gems.is_empty(), "guest can collect far from the host")
	assert_eq(main.xp.level, 2, "guest pickup feeds shared XP")
	assert_true(main._offers_by_member.has(1) and main._offers_by_member.has(2), "both heroes get a draft")
	var players: Array = CoopHost.new().state_for(main)["players"]
	assert_eq(players[0][7], 2, "host gets level two")
	assert_eq(players[1][7], 2, "guest gets level two")
	main.free()

func test_downed_guest_cannot_collect_but_can_after_revival() -> void:
	var main := _host()
	var guest := main.spawn_guest_body(2, "bard")
	guest.position = Vector3(15.0, 0.0, 0.0)
	main.party.on_defeated(2)
	guest.health = 0.0
	main.gems.drop(guest.position, 1.0)
	main._collect_experience(0.1)
	assert_eq(main.gems.gems.size(), 1, "the gem stays beside the downed body")
	main.party.member(2).state = PartyMember.State.ALIVE
	guest.health = guest.max_health * 0.5
	main._collect_experience(0.1)
	assert_eq(main.gems.gems.size(), 0, "the same hero can collect again after revival")
	assert_almost_eq(main.xp.experience, 1.0, 0.001, "one shared XP award")
	main.free()
