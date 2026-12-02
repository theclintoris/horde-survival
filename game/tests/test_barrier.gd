extends TestCase

func _cleric() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_barrier.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	return main

func test_warding_light_grants_a_shield_that_expires() -> void:
	var main := _cleric()
	main._cast_barrier(ClassKit.definition_for("cleric", "warding_light"))
	assert_almost_eq(main.player.shield, 40.0, 0.001, "the shield is up")
	for i in int(round(8.1 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.player.shield, 0.0, 0.001, "and gone")
	main.free()

func test_a_second_barrier_refreshes_without_stacking() -> void:
	var main := _cleric()
	main._cast_barrier(ClassKit.definition_for("cleric", "warding_light"))
	main.player.take_damage(30.0)
	main._cast_barrier(ClassKit.definition_for("cleric", "warding_light"))
	assert_almost_eq(main.player.shield, 40.0, 0.001, "back to full, never 50")
	main.free()

func test_a_long_frame_does_not_expire_the_barrier_early() -> void:
	var main := _cleric()
	main._cast_barrier(ClassKit.definition_for("cleric", "warding_light"))
	main.tick(9.0)
	assert_almost_eq(main.player.shield, 40.0, 0.001, "one long frame is still one clamped step")
	main.free()

func test_a_recast_restarts_the_barrier_timer() -> void:
	var main := _cleric()
	var def := ClassKit.definition_for("cleric", "warding_light")
	main._cast_barrier(def)
	for i in 79:
		main.tick(RunClock.MAX_STEP)
	main.player.take_damage(30.0)
	main._cast_barrier(def)
	for i in 10:
		main.tick(RunClock.MAX_STEP)
	assert_almost_eq(main.player.shield, 40.0, 0.001, "the timer restarted with the shield")
	main.free()

func test_sanctuary_reduces_damage_only_while_inside() -> void:
	var main := _cleric()
	main._apply_aura(ClassKit.definition_for("cleric", "sanctuary"), main.player.position)
	main.player.shield = 0.0
	main.player.health = 100.0
	main._damage_taken(20.0)
	assert_almost_eq(main.player.health, 100.0 - 17.0 * 100.0 / 101.0, 0.01, "aura and armour inside")
	main.player.position = main.player.position + Vector3(20.0, 0.0, 0.0)
	main._damage_taken(20.0)
	assert_almost_eq(main.player.health, 100.0 - 37.0 * 100.0 / 101.0, 0.01, "armour still applies outside")
	main.free()
