extends TestCase

func _model() -> CardScreenModel:
	var model := CardScreenModel.new()
	var offers: Array[Dictionary] = [{"id": "a"}, {"id": "b"}, {"id": "c"}]
	model.open(offers, {"ability_level": 3, "ability_count": 1, "slots": 4})
	return model

func test_the_default_timeout_is_exactly_twenty_seconds() -> void:
	# `open` owns the default; a drifting constant would change both the countdown
	# and the real deadline without any other test noticing.
	var model := CardScreenModel.new()
	model.open([], {})
	assert_eq(model.seconds_left, 20.0, "the default is exactly 20.0 s")

func test_choose_resolves_once() -> void:
	# The screen must render the offers and wire them. A bind that draws
	# nothing still auto-picks after 20 s, so every model assertion below would
	# stay green on a screen the player cannot use. This block runs FIRST: if
	# `bind` crashes, the failure lands before any earlier assertion has
	# counted, so the zero-assertion guard reddens the run instead of letting
	# four passes mask it. The scene is instantiated, not `CardScreen.new()`:
	# the bare class carries no "Offers" child.
	var screen: CardScreen = load("res://ui/card_screen.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(screen)
	var rendered := CardScreenModel.new()
	var three: Array[Dictionary] = [{"id": "a"}, {"id": "b"}, {"id": "c"}]
	rendered.open(three, {"ability_level": 3, "ability_count": 1, "slots": 4})
	screen.bind(rendered)
	var offers: HBoxContainer = screen.get_node("Offers")
	assert_eq(offers.get_child_count(), 3, "one view per offer")
	var first: CardView = offers.get_child(0)
	var second: CardView = offers.get_child(1)
	assert_eq(str(first.card.get("id", "")), "a", "first view bound to the first offer")
	assert_eq(str(second.card.get("id", "")), "b", "second view bound to the second offer")
	assert_true(first.pressed.get_connections().size() > 0, "a view press is wired")
	screen.free()

	var model := _model()
	var picked := []
	model.picked.connect(func(card): picked.append(card))
	assert_eq(model.choose(1), true, "first pick")
	assert_eq(model.choose(2), false, "second pick ignored")
	assert_eq(picked.size(), 1, "one signal")
	assert_eq(picked[0]["id"], "b", "correct card")
	assert_eq(_model().choose(-1), false, "negative index refused")
	assert_eq(_model().choose(3), false, "past the end refused")

func test_timer_autopicks_at_twenty_seconds() -> void:
	# The scene, not just the model, must drive the timer: deleting
	# `model.tick(delta)` from `_process` otherwise leaves every test green
	# because nothing else calls `tick` on a real screen.
	var screen: CardScreen = load("res://ui/card_screen.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(screen)
	var driven := CardScreenModel.new()
	var one: Array[Dictionary] = [{"id": "only"}]
	driven.open(one, {"ability_level": 3, "ability_count": 1, "slots": 4})
	var auto := []
	driven.timed_out.connect(func(card): auto.append(card))
	screen.bind(driven)
	screen._process(20.0)
	assert_eq(auto.size(), 1, "screen drives the timer")
	assert_true(driven.resolved, "resolved by the screen tick")
	screen.free()

	var model := _model()
	var again := []
	model.timed_out.connect(func(card): again.append(card))
	model.tick(19.0)
	assert_eq(again.size(), 0, "not yet")
	# 19.0 and 1.0 are binary-exact, so the countdown lands on exactly 0.0 and
	# pins `<=` against `<`. Do NOT use 19.9 + 0.1: that leaves +1.4e-15 and
	# neither comparison fires, which failed the plan's own test on 4.7.2.
	model.tick(1.0)
	assert_eq(again.size(), 1, "fires at the boundary")
	model.tick(1.0)
	assert_eq(again.size(), 1, "and only once")
	assert_true(model.resolved, "resolved")

func test_autopick_uses_the_safe_chooser() -> void:
	var model := CardScreenModel.new()
	# The imbue is FIRST on purpose: with the safe card first, a guarded
	# `offers[0]` is indistinguishable from the real chooser.
	var offers: Array[Dictionary] = [
		{"id": "i1", "kind": "imbue", "element": "Fire", "rarity": 4},
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 0},
	]
	model.open(offers, {"ability_level": 3, "ability_count": 1, "slots": 4}, 1.0)
	var auto := []
	model.timed_out.connect(func(card): auto.append(card))
	model.tick(1.0)
	assert_eq(auto.size(), 1, "picked something")
	assert_eq(auto[0]["id"], "s1", "never the imbue")

func test_empty_pool_times_out_without_a_card() -> void:
	var model := CardScreenModel.new()
	var none: Array[Dictionary] = []
	model.open(none, {"ability_level": 15, "ability_count": 4, "slots": 4}, 1.0)
	var auto := []
	model.timed_out.connect(func(card): auto.append(card))
	model.tick(2.0)
	assert_eq(auto.size(), 1, "signal still fires")
	assert_eq(auto[0], {}, "with an empty card")
