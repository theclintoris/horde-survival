extends TestCase

## Leaving a live run. The tests switch `navigate` off, so the decision to go to
## the title is pinned without replacing the running scene.

const PROFILE := "user://test_meta_leave.json"

func _run() -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := Main.new()
	main.profile_path = PROFILE
	main.navigate = false
	tree.root.add_child(main)
	main.start_run("wizard")
	return main

func _done(main: Main) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	tree.paused = false
	if is_instance_valid(main):
		tree.root.remove_child(main)
		main.free()
	if FileAccess.file_exists(PROFILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE))

func test_escape_asks_before_leaving_and_freezes_the_run() -> void:
	var main := _run()
	assert_eq(main.ask_leave(), true, "esc opens the confirm")
	assert_eq(main.leave_confirm_visible(), true, "the confirm is showing")
	assert_eq((Engine.get_main_loop() as SceneTree).paused, true, "the run is frozen")
	_done(main)

func test_staying_puts_the_run_back_on_its_feet() -> void:
	var main := _run()
	main.ask_leave()
	main.cancel_leave()
	assert_eq(main.leave_confirm_visible(), false, "the confirm is gone")
	assert_eq((Engine.get_main_loop() as SceneTree).paused, false, "the run is live")
	assert_true(main.spawner != null, "the run still exists")
	_done(main)

func test_leaving_lands_on_the_title() -> void:
	var main := _run()
	main.ask_leave()
	main.confirm_leave()
	assert_eq(main.leave_confirm_visible(), false, "the confirm is gone")
	assert_eq(main.target_scene(), "res://scenes/title.tscn", "the title is next")
	assert_eq((Engine.get_main_loop() as SceneTree).paused, false, "the tree is unpaused")
	_done(main)

func test_a_finished_run_has_nothing_to_leave() -> void:
	var main := _run()
	main._finish(true)
	assert_eq(main.ask_leave(), false, "a finished run refuses")
	_done(main)

func test_a_card_pause_is_not_abandoned_by_escape() -> void:
	var main := _run()
	main.grant_xp(14.0)
	main.ask_leave()
	assert_eq(main.leave_confirm_visible(), false, "the confirm stays shut")
	_done(main)

func test_a_guest_whose_host_left_lands_on_the_title() -> void:
	var main := _run()
	main._on_coop_left("host left")
	assert_eq(main.target_scene(), "res://scenes/title.tscn", "the title is next")
	_done(main)
