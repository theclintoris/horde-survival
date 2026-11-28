extends TestCase

func _main() -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := Main.new()
	tree.root.add_child(main)
	main.start_run()
	await tree.process_frame
	return main

func test_level_up_pauses_and_opens_a_screen() -> void:
	var main := await _main()
	main.grant_xp(14.0)
	var tree := main.get_tree()
	assert_eq(tree.paused, true, "tree paused")
	assert_eq(main.clock.paused, true, "run clock paused")
	var view: CardScreen
	for child in main.get_children():
		if child is CardScreen:
			view = child
			break
	assert_true(view != null and view.model == main.screen, "the real screen is bound")
	if view != null:
		var before := main.clock.time
		main.tick(0.05)
		assert_eq(main.clock.time, before, "paused tick does not advance")
		var first := main.screen
		view._process(30.0)
		assert_true(first.resolved and main.screen != first and main.screen != null, "auto-pick advances to the second earned draft")
		assert_eq(tree.paused, true, "remains paused for the second draft")
		main.screen.choose(0)
		assert_eq(tree.paused, false, "resumes after both drafts")
	tree.paused = false
	main.free()

func test_pick_applies_and_resumes_once() -> void:
	var main := await _main()
	# Narrow the pool to the owned spell so this test is about apply-then-resume,
	# not about which ability the draft happens to roll (see test_ability_pool).
	main.ability_pool = ["arcane_bolt"]
	var before := main.build.ability_level
	main.grant_xp(5.0)
	var model := main.screen
	assert_eq(str(model.offers[0].get("kind", "")), "aspect", "an aspect of the owned spell is first")
	var expected := before + int(model.offers[0]["ranks"])
	var view := main.get_children().filter(func(child): return child is CardScreen)[0] as CardScreen
	var card := view.get_node("Offers").get_child(0) as CardView
	card.pressed.emit()
	assert_true(expected > before, "an aspect always grows a rank")
	assert_eq(main.build.ability_level, expected, "the displayed card applies")
	assert_eq(main.get_tree().paused, false, "resumed")
	assert_eq(main.clock.paused, false, "clock resumed")
	assert_eq(main.screen, null, "screen cleared")
	assert_eq(model.choose(1), false, "stale pick ignored")
	main.free()
