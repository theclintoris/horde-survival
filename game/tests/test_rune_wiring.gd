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
