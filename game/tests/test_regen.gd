extends TestCase

func _cleric() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_regen.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	return main

func _run_for(main: Main, seconds: float) -> void:
	for i in int(round(seconds / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)

func test_the_cleric_regenerates_at_the_class_rate() -> void:
	var main := _cleric()
	main.player.health = 50.0
	_run_for(main, 1.0)
	assert_almost_eq(main.player.health, 50.3, 0.001, "regen 0.3 per second")
	main.free()

func test_the_wizard_does_not_regenerate() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_regen_wizard.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	main.player.health = 50.0
	_run_for(main, 1.0)
	assert_almost_eq(main.player.health, 50.0, 0.001, "wizard regen is zero")
	main.free()

func test_regen_stops_at_the_cap() -> void:
	var main := _cleric()
	_run_for(main, 10.0)
	assert_almost_eq(main.player.health, main.player.max_health, 0.001, "no overheal from regen")
	main.free()

func test_regen_pauses_with_the_card_screen() -> void:
	var main := _cleric()
	main.player.health = 50.0
	main.clock.pause()
	_run_for(main, 1.0)
	assert_almost_eq(main.player.health, 50.0, 0.001, "paused means paused")
	main.free()

func test_shield_soaks_before_health() -> void:
	var main := _cleric()
	main.player.health = 100.0
	main.player.shield = 40.0
	main.player.take_damage(30.0)
	assert_almost_eq(main.player.health, 100.0, 0.001, "the shield took it")
	assert_almost_eq(main.player.shield, 40.0 - 30.0 * 100.0 / 101.0, 0.001, "shield spends the mitigated hit")
	main.free()

func test_damage_past_the_shield_reaches_health() -> void:
	var main := _cleric()
	main.player.health = 100.0
	main.player.shield = 10.0
	main.player.take_damage(25.0)
	assert_almost_eq(main.player.health, 110.0 - 25.0 * 100.0 / 101.0, 0.001, "mitigated overflow lands")
	assert_almost_eq(main.player.shield, 0.0, 0.001, "the shield is gone")
	main.free()
