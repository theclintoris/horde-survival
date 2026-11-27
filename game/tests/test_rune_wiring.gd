extends TestCase

func test_consecration_damages_inside_and_heals_the_owner() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_rune.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main._regen = 0.0
	var foe := Enemy.new()
	foe.position = Vector3(1.0, 0.0, 0.0)
	main.spawner.add_child(foe)
	main.player.health = 60.0
	main.player.position = Vector3.ZERO
	main._place_rune(ClassKit.definition_for("cleric", "consecration"), Vector3.ZERO, 50.0)
	var before := foe.health
	for i in int(round(1.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_true(foe.health < before, "the rune burned the enemy")
	assert_true(main.player.health > 60.0, "and healed the owner")
	main.free()

func test_a_rune_expires() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_rune.json"
	main.start_run("cleric")
	main._place_rune(ClassKit.definition_for("cleric", "consecration"), Vector3.ZERO)
	for i in int(round(8.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_eq(main.runes.size(), 0, "and goes away")
	main.free()

func _silent_cleric() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_rune.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main._regen = 0.0
	main.abilities.clear()
	main.player.position = Vector3.ZERO
	return main

func test_a_rune_burns_across_the_world_seam() -> void:
	var main := _silent_cleric()
	var foe := Enemy.new()
	foe.position = Vector3(1.0, 0.0, 0.0)
	main.spawner.add_child(foe)
	main._place_rune(ClassKit.definition_for("cleric", "consecration"),
			Vector3(Torus.SPAN - 1.0, 0.0, 0.0), 50.0)
	var before := foe.health
	for i in int(round(1.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_true(foe.health < before, "the burn crosses the seam")
	main.free()

func test_a_rune_burns_the_levelled_base() -> void:
	var main := _silent_cleric()
	var foe := Enemy.new()
	foe.position = Vector3(1.0, 0.0, 0.0)
	foe.base_health = 53.0
	foe.max_health = 53.0
	foe.health = 53.0
	main.spawner.add_child(foe)
	main._place_rune(ClassKit.definition_for("cleric", "consecration"), Vector3.ZERO, 0.0, 2)
	for i in int(round(1.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(foe.health, 53.0 - DamageModel.ability_base(5.0, 2), 0.001,
			"a level-2 rune burns the levelled base, not the row's raw value")
	main.free()

## A 53-HP guard outlives one burn, so a test can read the number that landed.
func _guard(main: Main, at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.configure(Enemy.Archetype.BRIAR_GUARD)
	foe.max_health = foe.base_health
	foe.health = foe.max_health
	foe.position = at
	main.spawner.add_child(foe)
	return foe

func _burn_for(main: Main, seconds: float) -> void:
	for i in int(round(seconds / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)

func test_a_rune_burn_scales_with_the_damage_modifiers() -> void:
	# Zeal's +30% (and the glass cannon) has to reach a ground effect, not only
	# the mace: the same 10 burn lands 13 through the run's own modifier stack.
	var plain := _silent_cleric()
	var burned := _guard(plain, Vector3(1.0, 0.0, 0.0))
	plain._place_rune(ClassKit.definition_for("cleric", "consecration"), Vector3.ZERO, 10.0)
	_burn_for(plain, 1.1)
	assert_almost_eq(53.0 - burned.health, 10.0, 0.001, "the unmodified burn")
	plain.free()

	var buffed := _silent_cleric()
	buffed.mods.add_entry("damage_mult", 1.30)
	var scorched := _guard(buffed, Vector3(1.0, 0.0, 0.0))
	buffed._place_rune(ClassKit.definition_for("cleric", "consecration"), Vector3.ZERO, 10.0)
	_burn_for(buffed, 1.1)
	assert_almost_eq(53.0 - scorched.health, 13.0, 0.001, "30% more")
	buffed.free()

func test_a_targetless_rune_cast_carries_the_damage_bonus() -> void:
	# Consecration with nothing inside detection range is still a cast that
	# means something: it has to emit the levelled base with the draft's bonus
	# so the rune burns 7.5, not the raw 5 that `_place_rune` can only reach by
	# re-deriving the base from the row.
	var main := Main.new()
	main.profile_path = "user://test_meta_rune.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main._regen = 0.0
	main.build.abilities[0]["ability_id"] = "consecration"
	main._sync_abilities()
	main.build.stats["Damage"] = 50.0
	main._sync_build_stats()
	main.abilities[0].crit_chance = 0.0
	main.player.position = Vector3.ZERO
	var foe := _guard(main, Vector3(20.0, 0.0, 0.0))
	main.tick(RunClock.MAX_STEP)
	assert_eq(main.abilities[0].casts, 1, "the rune was placed")
	assert_eq(main.runes.size(), 1, "one rune")
	# Step the guard onto the circle for its first pulse; twenty metres is
	# outside the row's fourteen-metre detection range, so the cast was targetless.
	foe.position = Vector3(1.0, 0.0, 0.0)
	_burn_for(main, 1.1)
	assert_almost_eq(53.0 - foe.health, 7.5, 0.001, "5 base x 1.5, not the raw base")
	main.free()
