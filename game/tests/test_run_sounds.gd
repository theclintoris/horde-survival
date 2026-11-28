extends TestCase

## The run's sound: the bed starts with a run, every cast is heard, a hit and a
## crit differ, damage taken has its own voice, a level-up and a pick are
## announced, and the end of a run says which end it was.
##
## The director records the cue ids it plays, which is what these tests read: a
## headless run has no speakers, but it still has the decision to make a sound.

const PROFILE := "user://test_meta_sounds.json"

func _director() -> AudioDirector:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Audio") as AudioDirector

func _history() -> Array[String]:
	return _director().history

func _clear() -> void:
	_director().history.clear()

func _run(class_id: String = "cleric") -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := Main.new()
	main.profile_path = PROFILE
	tree.root.add_child(main)
	main.start_run(class_id)
	_clear()
	return main

func _done(main: Main) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	tree.paused = false
	if is_instance_valid(main):
		tree.root.remove_child(main)
		main.free()
	if FileAccess.file_exists(PROFILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE))

func _has(ids: Array[String], id: String) -> bool:
	return ids.has(id)

func test_a_run_asks_for_the_bed() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main := Main.new()
	main.profile_path = PROFILE
	tree.root.add_child(main)
	_clear()
	main.start_run("cleric")
	assert_true(_has(_history(), "ambient_bed"), "a run starts the bed")
	_done(main)

func test_a_cast_plays_the_ability_cue() -> void:
	var main := _run("cleric")
	main.kit_row = ClassKit.row("cleric", "mace")
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 5.0)
	assert_true(_has(_history(), "mace"), "the mace is heard")
	_done(main)

func test_a_hit_and_a_crit_have_different_cues() -> void:
	var main := _run("cleric")
	main._report_dealt(Vector3.ZERO, 12.0, false)
	assert_true(_has(_history(), "hit"), "a hit clacks")
	_clear()
	main._report_dealt(Vector3.ZERO, 12.0, true)
	assert_true(_has(_history(), "crit"), "a crit rings")
	_done(main)

func test_damage_taken_has_its_own_voice() -> void:
	var main := _run("cleric")
	main.player.take_damage(10.0)
	assert_true(_has(_history(), "player_hurt"), "the hero hurt sound fires")
	_done(main)

func test_a_level_up_and_a_pick_are_announced() -> void:
	var main := _run("cleric")
	main.grant_xp(14.0)
	assert_true(_has(_history(), "level_up"), "the level-up stinger fires")
	_clear()
	main._apply_and_resume({"kind": "aspect", "ability_id": "mace", "aspect": Aspects.STRENGTH, "ranks": 1, "rarity": 0})
	assert_true(_has(_history(), "card_pick"), "taking a card clicks")
	_done(main)

func test_the_end_of_a_run_says_which_end() -> void:
	var survived := _run("cleric")
	survived._finish(true)
	assert_true(_has(_history(), "run_survived"), "surviving is its own cue")
	_done(survived)
	var fell := _run("cleric")
	fell._finish(false)
	assert_true(_has(_history(), "run_fell"), "falling is its own cue")
	_done(fell)

func test_a_gem_pickup_chirps() -> void:
	var main := _run("cleric")
	main.gems.drop(main.player.position, 5.0)
	main.tick(0.05)
	assert_true(_has(_history(), "gem_pickup"), "a gem is heard")
	_done(main)
