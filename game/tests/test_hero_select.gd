extends TestCase

const SCREEN := preload("res://ui/hero_select.tscn")

func _rows() -> Dictionary:
	return ClassRegistry.load_all("res://classes/classes.json")

func _screen() -> HeroSelect:
	var screen: HeroSelect = SCREEN.instantiate()
	return screen

func test_the_screen_offers_one_row_per_class() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var rows: Node = screen.get_node("Rows")
	assert_eq(rows.get_child_count(), 10, "the whole launch roster")
	assert_eq(str((rows.get_child(0) as Button).text), "Wizard", "roster order")
	assert_eq(str((rows.get_child(1) as Button).text), "Cleric", "the second row")
	assert_eq(str((rows.get_child(9) as Button).text), "Warlock", "the last row")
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
	screen.choose(9)
	assert_eq(seen, ["warlock"], "index nine is the warlock")
	screen.free()

func test_an_out_of_range_choice_emits_nothing() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var seen: Array = []
	screen.hero_chosen.connect(func(id: String) -> void: seen.append(id))
	screen.choose(10)
	assert_eq(seen.size(), 0, "nothing emitted")
	screen.free()

func test_rows_is_a_two_column_grid_of_ten() -> void:
	var screen := _screen()
	screen.bind(_rows())
	var rows: GridContainer = screen.get_node("Rows")
	assert_true(rows != null, "rows is a grid")
	assert_eq(rows.columns, 2, "two columns")
	assert_eq(rows.get_child_count(), 10, "ten buttons")
	screen.free()

func test_detail_panel_names_the_selected_class_with_its_stat_line() -> void:
	var screen := _screen()
	screen.bind(_rows())
	screen.choose(9)
	assert_eq((screen.get_node("Detail/DetailName") as Label).text, "Warlock")
	var line := (screen.get_node("Detail/DetailStats") as Label).text
	assert_true(line.contains("HP 100"), line)
	assert_true(line.contains("Cast 95"), line)
	assert_true(line.contains("Crit 5%"), line)
	assert_true(not line.contains("Armour"), line)
	screen.free()

func test_deferred_innates_are_marked_soon_and_live_ones_are_not() -> void:
	var screen := _screen()
	screen.bind(_rows())
	screen.choose(2)
	var labels := screen.get_node("Detail/DetailInnates")
	assert_eq(labels.get_child_count(), 3, "three innates")
	for label in labels.get_children():
		assert_true((label as Label).text.ends_with("(soon)"), (label as Label).text)
	screen.choose(0)
	for label in screen.get_node("Detail/DetailInnates").get_children():
		assert_true(not (label as Label).text.ends_with("(soon)"), (label as Label).text)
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
