extends TestCase

## A build with two spells, ranks on both and a fire imbue on the opener.
func _context() -> Dictionary:
	var build := BuildState.new()
	build.add_ability("mend", 3)
	build.add_ranks("arcane_bolt", "strength", 4)
	build.imbue = "Fire"
	build.abilities[0]["imbue"] = "Fire"
	return build.as_context()

func _mount() -> SpellHelp:
	var host := Control.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	return SpellHelp.mount(host)

func _free_help(help: SpellHelp) -> void:
	var host := help.get_parent()
	if host != null:
		host.free()

func test_the_button_rides_the_top_right_corner() -> void:
	var help := _mount()
	assert_true(is_instance_valid(help.button), "a button is mounted with the box")
	assert_eq(help.button.text, "?", "so a player can find it")
	assert_eq(help.button.anchor_left, 1.0, "anchored to the right edge")
	assert_true(help.button.offset_left < 0.0, "and inset from it")
	assert_true(help.button.offset_top < 60.0, "in the top band")
	assert_true(help.button.mouse_filter == Control.MOUSE_FILTER_STOP,
			"the HUD root is IGNORE, so the button takes its own clicks")
	_free_help(help)

func test_one_row_per_held_spell_in_slot_order() -> void:
	var help := _mount()
	help.show_context(_context())
	assert_eq(help.row_count(), 2, "one row per held spell")
	var rows := help.get_node("Content/Rows")
	var first: Control = rows.get_child(0)
	var second: Control = rows.get_child(1)
	assert_eq(str(first.name), "Row_arcane_bolt", "slot order, opener first")
	assert_eq(str(second.name), "Row_mend", "then the learned spell")
	_free_help(help)

func test_a_row_names_the_spell_its_level_and_its_effect() -> void:
	var help := _mount()
	help.show_context(_context())
	var rows := help.get_node("Content/Rows")
	var opener: Control = rows.get_child(0)
	var text: VBoxContainer = opener.get_child(1)
	var head: HBoxContainer = text.get_child(0)
	var name_label: Label = head.get_child(0)
	var level_label: Label = head.get_child(2)
	var effect: Label = text.get_child(1)
	assert_eq(name_label.text, "Arcane Bolt", "the row's own name")
	assert_eq(level_label.text, "5", "four ranks read as level five")
	assert_true(effect.text.begins_with("Fires a bolt"), "the emitter's verb: %s" % effect.text)
	assert_true(effect.text.contains("damage"), "and its damage: %s" % effect.text)
	var tags: Label = text.get_child(2)
	assert_true(not effect.text.contains("Str"), "ranks ride their own line: %s" % effect.text)
	assert_true(tags.text.contains("Str 4"), "and the ranks held: %s" % tags.text)
	_free_help(help)

func test_an_imbued_spell_explains_the_element_on_its_own_line() -> void:
	var help := _mount()
	help.show_context(_context())
	var rows := help.get_node("Content/Rows")
	var opener: Control = rows.get_child(0)
	var text: VBoxContainer = opener.get_child(1)
	# head, effect, then one line per imbue: only the opener was imbued.
	assert_eq(text.get_child_count(), 4, "ranks and the imbue each add a line")
	var note: Label = text.get_child(3)
	assert_eq(note.text, SpellText.imbue_note("Fire"), "the element's own explanation")
	assert_true(note.text.to_lower().contains("burn"), "not just a tag: %s" % note.text)
	_free_help(help)

func test_the_button_toggles_the_box() -> void:
	var help := _mount()
	help.show_context(_context())
	assert_true(not help.is_open(), "closed until asked")
	assert_true(not help.visible, "and hidden")
	help.button.pressed.emit()
	assert_true(help.is_open(), "the first press opens")
	assert_true(help.visible, "and shows the box")
	help.button.pressed.emit()
	assert_true(not help.is_open(), "the second closes")
	assert_true(not help.visible, "and hides the box")
	_free_help(help)

func test_an_empty_build_has_nothing_to_open() -> void:
	var help := _mount()
	help.show_context({})
	assert_eq(help.row_count(), 1, "one line saying so")
	assert_true(not help.is_open(), "and it stays shut")
	_free_help(help)

func test_the_hud_mounts_the_box_and_refreshes_it_from_its_build() -> void:
	var hud: Hud = load("res://ui/hud.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	assert_true(is_instance_valid(hud.spell_help), "mounted by the HUD")
	var build := BuildState.new()
	build.add_ability("mend")
	hud.build = build
	hud.refresh_help()
	assert_eq(hud.spell_help.row_count(), 2, "the HUD's own build drives the box")
	hud.free()

func test_the_card_screen_mounts_the_box_and_reads_the_offer_state() -> void:
	var screen: CardScreen = load("res://ui/card_screen.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(screen)
	var model := CardScreenModel.new()
	var offers: Array[Dictionary] = [{"id": "a", "kind": "stat", "stat": "Damage"}]
	model.open(offers, _context())
	screen.bind(model)
	assert_true(is_instance_valid(screen.spell_help), "mounted by the card screen")
	assert_eq(screen.spell_help.row_count(), 2, "the screen's own state drives the box")
	screen.free()

func test_a_spell_without_a_kit_row_still_gets_a_readable_name() -> void:
	var help := _mount()
	help.show_context({"abilities": [{"ability_id": "ghost_bolt", "aspects": {}, "imbue": ""}]})
	var rows := help.get_node("Content/Rows")
	var text: VBoxContainer = (rows.get_child(0) as Control).get_child(1)
	var head: HBoxContainer = text.get_child(0)
	var name_label: Label = head.get_child(0)
	assert_eq(name_label.text, "Ghost Bolt", "the id is read as words, not printed raw")
	_free_help(help)
