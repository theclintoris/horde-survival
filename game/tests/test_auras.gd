extends TestCase

func _cleric() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_auras.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main._regen = 0.0
	return main

func test_hymn_heals_the_owner_in_full_each_pulse() -> void:
	var main := _cleric()
	main.player.health = 50.0
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), main.player.position)
	for i in int(round(1.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_true(main.player.health > 50.0, "the pulse healed")
	assert_almost_eq(main.player.health, 50.0 + 4.0 * main.heal_mult(0), 0.01, "zone heals are full")
	main.free()

func test_hymn_does_not_heal_outside_its_radius() -> void:
	var main := _cleric()
	main.player.health = 50.0
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), Vector3(30.0, 0.0, 0.0))
	for i in int(round(1.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.player.health, 50.0, 0.001, "standing outside is not standing in")
	main.free()

func test_a_recast_refreshes_and_does_not_stack() -> void:
	var main := _cleric()
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), main.player.position)
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), main.player.position)
	assert_eq(main.auras.size(), 1, "one record per id")
	main.free()

func test_an_aura_expires() -> void:
	var main := _cleric()
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"), main.player.position)
	for i in int(round(8.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_eq(main.auras.size(), 0, "the hymn ends")
	main.free()

func test_the_zone_answer_matches_the_aura_state() -> void:
	var main := _cleric()
	assert_true(not main._in_own_zone(), "nothing up yet")
	main._apply_aura(ClassKit.definition_for("cleric", "sanctuary"), main.player.position)
	assert_true(main._in_own_zone(), "standing in sanctuary")
	main.free()

func test_a_hymn_pulse_crosses_the_world_seam() -> void:
	var main := _cleric()
	main.player.health = 50.0
	main.player.position = Vector3(1.0, 0.0, 0.0)
	main._apply_aura(ClassKit.definition_for("cleric", "hymn_of_renewal"),
			Vector3(Torus.SPAN - 1.0, 0.0, 0.0))
	for i in int(round(1.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.player.health, 50.0 + 4.0 * main.heal_mult(0), 0.01,
			"two metres apart across the seam are two metres, not a world apart")
	main.free()

func test_sanctuary_reduction_ranks_cut_more_damage() -> void:
	var rank_zero := _cleric()
	rank_zero._apply_aura(ClassKit.definition_for("cleric", "sanctuary"), rank_zero.player.position)
	rank_zero.player.shield = 0.0
	rank_zero.player.health = 100.0
	rank_zero._damage_taken(20.0)
	assert_almost_eq(rank_zero.player.health, 100.0 - 17.0 * 100.0 / 101.0, 0.01, "15% aura stacks with 1 armour")
	rank_zero.free()

	var rank_three := _cleric()
	var who: Ability = track(Ability.new())
	who.definition = ClassKit.definition_for("cleric", "sanctuary")
	who.ranks = {Aspects.REDUCTION: 3}
	rank_three._apply_aura(who.definition, rank_three.player.position,
			who.rank(Aspects.STRENGTH), who.rank(Aspects.MULTICAST), who)
	rank_three.player.shield = 0.0
	rank_three.player.health = 100.0
	rank_three._damage_taken(20.0)
	assert_almost_eq(rank_three.player.health, 100.0 - 15.8 * 100.0 / 101.0, 0.01, "21% aura stacks with 1 armour")
	rank_three.free()
	who.free()
