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
