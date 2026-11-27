extends TestCase

const PROFILE := "user://test_meta_damage_run.json"

func _run(class_id := "wizard") -> Main:
	var main := Main.new()
	main.profile_path = PROFILE
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run(class_id)
	return main

func test_a_run_owns_a_damage_view() -> void:
	var main := _run()
	assert_true(main.numbers != null, "the run draws its own numbers")
	main._report_dealt(Vector3.ZERO, 7.0, false)
	assert_eq(main.numbers.active_count(), 1, "a dealt hit prints")
	main.free()

func test_the_local_body_reports_what_it_lost_and_soaked() -> void:
	var main := _run()
	main.player.shield = 5.0
	main.player.take_damage(20.0)
	assert_eq(main.numbers.active_count(), 2, "fifteen lost and five soaked")
	main.free()

func test_a_fully_soaked_hit_shows_only_the_shield() -> void:
	var main := _run()
	main.player.shield = 100.0
	main.player.take_damage(20.0)
	assert_eq(main.numbers.active_count(), 1, "no zero for the health it never lost")
	assert_eq(main.numbers.label_text(0), "20", "the shield's share")
	main.free()

func test_the_numbers_rise_with_the_run() -> void:
	var main := _run()
	main._report_dealt(Vector3.ZERO, 7.0, false)
	var start := main.numbers.label_position(0).y
	for i in 4:
		main.tick(RunClock.MAX_STEP)
	assert_true(main.numbers.label_position(0).y > start, "the number climbs")
	main.free()
