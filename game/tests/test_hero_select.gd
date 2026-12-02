extends TestCase

const SCREEN := preload("res://ui/hero_select.tscn")

func _rows() -> Dictionary:
	return ClassRegistry.load_all("res://classes/classes.json")

func _screen() -> HeroSelect:
	var screen: HeroSelect = SCREEN.instantiate()
	return screen

func test_the_carousel_uses_game_models_and_moves_through_the_roster() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var cards := screen.get_node("Carousel/Cards") as HBoxContainer
	assert_eq(cards.get_child_count(), 3, "previous, current and next preview")
	var selected := cards.get_child(1) as HeroPreview
	assert_eq(selected._body.model, ActorVisual.Model.WIZARD, "uses the wizard's game model")
	var next := screen.get_node("Next") as Button
	for model in [ActorVisual.Model.CLERIC, ActorVisual.Model.KNIGHT, ActorVisual.Model.RANGER]:
		next.pressed.emit()
		assert_eq(selected._body.model, model, "starter models come first in order")
		assert_true(not screen.get_node("Actions/Play").disabled, "starter is playable")
	next.pressed.emit()
	assert_eq(selected._body.model, ActorVisual.Model.BARD, "Bard is the fifth starter")
	assert_true((screen.get_node("Actions/Play") as Button).disabled, "Bard needs a teammate")
	next.pressed.emit()
	assert_eq(selected._body.model, ActorVisual.Model.PALADIN, "first locked hero follows the starters")
	for i in range(5):
		screen.get_node("Previous").pressed.emit()
	screen.get_node("Previous").pressed.emit()
	assert_eq(selected._body.model, ActorVisual.Model.WARLOCK, "scroll wraps across the roster")
	screen.free()

func test_choosing_the_second_row_emits_the_cleric() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var seen: Array = []
	screen.hero_chosen.connect(func(id: String) -> void: seen.append(id))
	screen.choose(1)
	assert_eq(seen, ["cleric"], "one signal, the right class")
	screen.free()

func test_the_last_row_is_the_warlock() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var seen: Array = []
	screen.hero_chosen.connect(func(id: String) -> void: seen.append(id))
	var profile := MetaProgress.new()
	profile.gold = 500
	assert_true(profile.buy_hero("warlock"), "buy Warlock")
	screen.set_profile(profile)
	screen.choose(10)
	assert_eq(seen, ["warlock"], "last hero launches after purchase")
	screen.free()

func test_an_out_of_range_choice_emits_nothing() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var seen: Array = []
	screen.hero_chosen.connect(func(id: String) -> void: seen.append(id))
	screen.choose(11)
	assert_eq(seen.size(), 0, "nothing emitted")
	screen.free()

func test_the_model_hover_shows_stats_and_innates() -> void:
	var screen := _screen()
	screen.bind(_rows())
	screen.choose(10)
	var card := screen.get_node("Carousel/Cards").get_child(1) as HeroPreview
	var tooltip := card.tooltip_text
	for phrase in ["Warlock", "HP 100", "Cast 95", "Crit 5%", "Armour 1"]:
		assert_true(tooltip.contains(phrase), tooltip)
	screen.choose(5)
	assert_true(card.tooltip_text.contains("(soon)"), "deferred innates are labeled")
	screen.choose(0)
	assert_true(not card.tooltip_text.contains("(soon)"), "active innates keep their existing labels")
	screen.free()

func test_locked_model_can_be_previewed_and_blocks_play_host_and_join() -> void:
	var screen := _screen()
	var profile := MetaProgress.new()
	profile.gold = 500
	screen.bind(_rows(), profile)
	var chosen: Array[String] = []
	screen.hero_chosen.connect(func(id): chosen.append(id))
	screen.host_requested.connect(func(id): chosen.append(id))
	screen.join_requested.connect(func(id): chosen.append(id))
	screen.choose(5)
	var card := screen.get_node("Carousel/Cards").get_child(1) as HeroPreview
	assert_eq(card._body.model, ActorVisual.Model.PALADIN, "the locked character remains visible")
	assert_true(card.get_node("Contents/View").material is ShaderMaterial, "the preview has grayscale")
	assert_true(card.tooltip_text.contains("Unlock for 500 Gold"), "the unlock hint is displayed")
	for action in ["Play", "Host", "Join"]:
		var button := screen.get_node("Actions/" + action) as Button
		assert_true(button.disabled, action + " is unavailable")
		button.pressed.emit()
	assert_true(chosen.is_empty(), "no launch signal")
	var purchases: Array[String] = []
	screen.unlock_requested.connect(func(id): purchases.append(id))
	var unlock := screen.get_node("Actions/Unlock") as Button
	assert_true(unlock.visible and not unlock.disabled, "enough Gold to unlock")
	unlock.pressed.emit()
	assert_eq(purchases, ["paladin"], "unlock uses the selected hero")
	assert_true(profile.buy_hero("paladin"), "spend 500 Gold")
	screen.set_profile(profile)
	assert_true(not screen.get_node("Actions/Play").disabled, "the purchased hero can play")
	assert_true(card.get_node("Contents/View").material == null, "purchased hero regains full colour")
	screen.free()

func test_a_paladin_run_wears_the_paladin_body() -> void:
	var main := Main.new()
	main.start_run("paladin")
	assert_eq(main.player.body_model, ActorVisual.Model.PALADIN, "the paladin silhouette")
	assert_almost_eq(main.player.max_health, 125.0, 0.001, "paladin health")
	main.free()

func test_the_cleric_starts_with_a_mace_and_110_health() -> void:
	var main := Main.new()
	main.start_run("cleric")
	assert_eq(str(main.build.abilities[0]["ability_id"]), "mace", "the mace is slot one")
	assert_almost_eq(main.player.max_health, 110.0, 0.001, "cleric health")
	main.free()

func test_the_wizard_still_starts_with_arcane_bolt() -> void:
	var main := Main.new()
	main.start_run("wizard")
	assert_eq(str(main.build.abilities[0]["ability_id"]), "arcane_bolt", "the bolt is slot one")
	assert_almost_eq(main.player.max_health, 90.0, 0.001, "wizard health")
	main.free()

func test_locked_arena_can_be_previewed_but_cannot_be_played_or_hosted() -> void:
	var screen := _screen()
	var profile := MetaProgress.new()
	screen.bind(_rows(), profile)
	var previews: Array[int] = []
	screen.arena_selected.connect(func(id: int): previews.append(id))
	var launches: Array[String] = []
	screen.hero_chosen.connect(func(id): launches.append(id))
	screen.host_requested.connect(func(id): launches.append(id))
	screen.get_node("Detail/Arena").item_selected.emit(ArenaCatalog.Map.FEN)
	assert_eq(previews, [ArenaCatalog.Map.FEN], "the locked map is previewable")
	assert_true(screen.get_node("Detail/ArenaLocked").text.contains("Briar Meadow"), "names the prerequisite")
	assert_true(screen.get_node("Actions/Play").disabled, "solo is blocked")
	assert_true(screen.get_node("Actions/Host").disabled, "hosting is blocked")
	screen.get_node("Actions/Play").pressed.emit()
	screen.get_node("Actions/Host").pressed.emit()
	assert_true(launches.is_empty(), "locked previews cannot launch")
	profile.clear_arena(ArenaCatalog.Map.MEADOW)
	screen.set_profile(profile)
	assert_true(not screen.get_node("Actions/Play").disabled, "winning the previous arena opens play")
	screen.get_node("Actions/Play").pressed.emit()
	assert_eq(launches, ["wizard"], "unlocked map launches")
	screen.free()
