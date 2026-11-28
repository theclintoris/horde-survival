extends TestCase

func _ability(display_name: String, level: int, id := "", emitter := "weapon") -> Ability:
	var def := AbilityDef.new()
	def.display_name = display_name
	def.id = id if id != "" else IconSet.slug(display_name)
	def.emitter = emitter
	def.cadence = 1.2
	var ability: Ability = track(Ability.new())
	ability.definition = def
	ability.level = level
	return ability

func _bar(abilities: Array, imbue := "") -> SpellBar:
	var bar := SpellBar.new()
	bar.refresh(abilities, imbue)
	return bar

func test_each_equipped_spell_gets_an_icon_slot() -> void:
	var mace := _ability("Mace", 3)
	var mend := _ability("Mend", 1, "", "nova")
	var bar := _bar([mace, mend], "Fire")
	assert_eq(bar.slot_count(), 2, "two spells, two slots")
	assert_eq(bar.slot_id(0), "mace", "the weapon first")
	assert_eq(bar.slot_id(1), "mend", "then the heal")
	assert_true(bar.slot_icon(0) != null, "the weapon has art")
	assert_true(bar.slot_icon(1) != null, "so does the heal")
	assert_true(bar.slot_icon(0) == IconSet.ability_icon("mace"), "and it is the mace art")
	assert_eq(bar.slot_level(0), 3, "the level rides along without a caption")
	assert_eq(bar.slot_imbue(0), "Fire", "the weapon slot carries the imbue")
	assert_eq(bar.slot_imbue(1), "", "later slots do not")
	bar.free()

func test_an_empty_bar_draws_nothing() -> void:
	var bar := _bar([])
	assert_eq(bar.slot_count(), 0, "no spells, no slots")
	bar.free()

func test_a_ready_spell_reads_full() -> void:
	var mace := _ability("Mace", 1)
	var bar := _bar([mace])
	assert_almost_eq(bar.slot_fraction(0), 1.0, 0.001, "ready reads full")
	assert_true((bar.get_child(0) as SpellSlot).is_ready(), "and the slot knows it")
	bar.free()

func test_a_cooling_spell_drains_its_arc_and_dims() -> void:
	var mace := _ability("Mace", 1)
	mace._cooldown = 1.8
	mace._rearm = 3.6
	var bar := _bar([mace])
	bar.tick(0.1)
	assert_almost_eq(bar.slot_fraction(0), 0.5, 0.01, "half the wait spent")
	assert_true(not (bar.get_child(0) as SpellSlot).is_ready(), "so it is not ready")
	bar.free()

func test_a_refresh_replaces_the_slots() -> void:
	var mace := _ability("Mace", 1)
	var mend := _ability("Mend", 1)
	var bar := _bar([mace, mend])
	assert_eq(bar.slot_count(), 2, "two before")
	bar.refresh([mace])
	assert_eq(bar.slot_count(), 1, "one after")
	bar.free()

## The point of the change: the words are still one gesture away.
func test_hovering_a_slot_shows_that_spell_in_words() -> void:
	var mace := _ability("Mace", 3)
	var bar := _bar([mace], "Fire")
	var slot := bar.get_child(0) as SpellSlot
	var tip: PanelContainer = slot.get_node("Tip")
	assert_true(not tip.visible, "the tip waits for the pointer")
	slot.mouse_entered.emit()
	assert_true(tip.visible, "hovering opens it")
	var row: HBoxContainer = tip.get_child(0)
	var text: VBoxContainer = row.get_child(1)
	var head: HBoxContainer = text.get_child(0)
	var name_label: Label = head.get_child(0)
	assert_eq(name_label.text, "Mace", "the spell's own name")
	var note: Label = text.get_child(text.get_child_count() - 1)
	assert_true(note.text.contains("Burn"), "and what the imbue does: %s" % note.text)
	slot.mouse_exited.emit()
	assert_true(not tip.visible, "leaving closes it")
	bar.free()
