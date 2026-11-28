extends TestCase

## Task 7: a replacement keeps 80% of each aspect, the replace card shows the
## level the build will really deliver, and the shared Finalise button becomes
## the spell lock-in at four held spells.

func _wizard_pool() -> Array:
	var ids: Array = []
	for row in ClassKit.rows_for("wizard"):
		ids.append(str(row["id"]))
	return ids

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _full_build() -> BuildState:
	var build := BuildState.new()
	for id in ["arcane_blast", "mana_lance", "gravity_well"]:
		build.add_ability(id)
	return build

func test_replacement_keeps_eighty_percent_of_ranks() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 5)
	build.add_ranks("arcane_bolt", Aspects.SPEED, 3)
	build.add_ranks("arcane_bolt", Aspects.REACH, 1)
	build.add_ability("arcane_blast")
	build.add_ability("mana_lance")
	build.add_ability("gravity_well")
	# `replace_ability` returns the arriving level rather than the slot, so the
	# card can print it without redoing the 80% arithmetic in the UI.
	assert_eq(build.replace_ability("arcane_bolt", "nova"), 7, "1 + floor(4) + floor(2.4) + floor(0.8)")
	assert_eq(build.slot_of("nova"), 0, "the slot is reused")
	assert_eq(build.rank_of("nova", Aspects.STRENGTH), 4, "5 * 0.8 floors to 4")
	assert_eq(build.rank_of("nova", Aspects.SPEED), 2, "3 * 0.8 floors to 2")
	assert_eq(build.rank_of("nova", Aspects.REACH), 0, "1 * 0.8 floors to 0")

func test_a_locked_build_refuses_replacement() -> void:
	var build := _full_build()
	build.finalise()
	assert_eq(build.replace_ability("arcane_bolt", "nova"), -1, "refused")
	assert_eq(build.slot_of("nova"), -1, "nothing arrived")

func test_the_replace_card_prices_the_level_the_build_delivers() -> void:
	var build := _full_build()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 5)
	build.add_ranks("arcane_bolt", Aspects.SPEED, 3)
	var found: Dictionary = {}
	for seed_value in range(0, 80):
		for card in CardDeck.level_up(build.as_context(), _rng(seed_value), ["hit"], _wizard_pool(), "wizard"):
			if str(card.get("kind", "")) == "replace":
				found = card
				break
		if not found.is_empty():
			break
	assert_true(not found.is_empty(), "a replace card turns up")
	var leaving_slot := build.slot_of(str(found.get("replaces", "")))
	assert_true(leaving_slot >= 0, "the card names a held spell")
	assert_eq(int(found["new_level"]), BuildState.arriving_level(build.abilities[leaving_slot]), "the card prints the shared arrival")
	var arrival := str(found["ability_id"])
	build.apply(found)
	assert_eq(build.level_of(arrival), int(found["new_level"]), "the build delivers what the card printed")

func test_the_lock_button_shows_only_at_four_open_spells() -> void:
	var screen := CardScreenModel.new()
	var build := BuildState.new()
	var view: CardScreen = load("res://ui/card_screen.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	screen.open([], build.as_context(), 20.0)
	view.bind(screen)
	var button: Button = view.get_node("Actions/Finalise")
	assert_eq(view.lock_visible(), false, "hidden at one spell")
	assert_eq(button.visible, false, "the button is hidden at one spell")
	assert_eq(button.text, "Lock in spells", "the button offers the lock-in")
	build.add_ability("arcane_blast")
	build.add_ability("mana_lance")
	build.add_ability("gravity_well")
	screen.open([], build.as_context(), 20.0)
	view.bind(screen)
	assert_eq(view.lock_visible(), true, "shown at four")
	assert_eq(button.visible, true, "the button shows at four")
	build.finalise()
	screen.open([], build.as_context(), 20.0)
	view.bind(screen)
	assert_eq(view.lock_visible(), false, "hidden once locked")
	assert_eq(button.visible, false, "the button hides once locked")
	view.free()

func test_a_rebind_neither_stacks_views_nor_leaves_the_lock_stale() -> void:
	var view: CardScreen = load("res://ui/card_screen.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	var screen := CardScreenModel.new()
	var build := _full_build()
	var offers: Array[Dictionary] = [{"id": "stat_Damage", "kind": "stat", "stat": "Damage", "base": 6.0, "rarity": 0}]
	screen.open(offers, build.as_context(), 20.0)
	view.bind(screen)
	view.bind(screen)
	assert_eq(view.get_node("Offers").get_child_count(), 1, "a rebind replaces the offer views")
	assert_eq((view.get_node("Actions/Finalise") as Button).visible, true, "shown at four")
	build.finalise()
	screen.open(offers, build.as_context(), 20.0)
	view.bind(screen)
	view.refresh_actions()
	assert_eq(view.get_node("Offers").get_child_count(), 1, "a post-finalise rebind still does not stack")
	assert_eq((view.get_node("Actions/Finalise") as Button).visible, false, "hidden once locked")
	view.free()

func test_a_finalised_deck_never_draws_learn_or_replace() -> void:
	var build := _full_build()
	build.finalise()
	for seed_value in range(0, 80):
		for card in CardDeck.level_up(build.as_context(), _rng(seed_value), ["hit"], _wizard_pool(), "wizard"):
			assert_true(not ["learn", "replace"].has(str(card.get("kind", ""))), "no new spell after finalising")
