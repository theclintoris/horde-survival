extends TestCase

func _model() -> CardScreenModel:
	var model := CardScreenModel.new()
	var offers: Array[Dictionary] = [{"id": "a"}, {"id": "b"}, {"id": "c"}]
	model.open(offers, {"ability_level": 3, "ability_count": 1, "slots": 4})
	return model

func test_choose_resolves_once() -> void:
	var model := _model()
	var picked := []
	model.picked.connect(func(card): picked.append(card))
	assert_eq(model.choose(1), true, "first pick")
	assert_eq(model.choose(2), false, "second pick ignored")
	assert_eq(picked.size(), 1, "one signal")
	assert_eq(picked[0]["id"], "b", "correct card")

	# The screen must actually render the offers and wire them. A bind that
	# draws nothing still auto-picks after 30 s, so every model test above
	# would stay green on a screen the player cannot use. The scene is
	# instantiated, not `CardScreen.new()`: the plain class carries no
	# children, so `bind` would find no "Offers" node.
	var screen: CardScreen = load("res://ui/card_screen.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(screen)
	var rendered := CardScreenModel.new()
	var three: Array[Dictionary] = [{"id": "a"}, {"id": "b"}, {"id": "c"}]
	rendered.open(three, {"ability_level": 3, "ability_count": 1, "slots": 4})
	screen.bind(rendered)
	var offers: HBoxContainer = screen.get_node("Offers")
	assert_eq(offers.get_child_count(), 3, "one view per offer")
	var first: CardView = offers.get_child(0)
	assert_true(first.pressed.get_connections().size() > 0, "a view press is wired")
	screen.free()

func test_timer_autopicks_at_thirty_seconds() -> void:
	var model := _model()
	var auto := []
	model.timed_out.connect(func(card): auto.append(card))
	model.tick(29.9)
	assert_eq(auto.size(), 0, "not yet")
	model.tick(0.2)
	assert_eq(auto.size(), 1, "auto-picked")
	assert_true(model.resolved, "resolved")

func test_autopick_uses_the_safe_chooser() -> void:
	var model := CardScreenModel.new()
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 0},
		{"id": "i1", "kind": "imbue", "element": "Fire", "rarity": 4},
	]
	model.open(offers, {"ability_level": 3, "ability_count": 1, "slots": 4}, 1.0)
	var auto := []
	model.timed_out.connect(func(card): auto.append(card))
	model.tick(2.0)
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
