extends TestCase

func _ability(display_name: String, level: int, emitter := "weapon") -> Ability:
	var def := AbilityDef.new()
	def.display_name = display_name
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

func test_each_equipped_spell_gets_a_slot() -> void:
	var mace := _ability("Mace", 3)
	var mend := _ability("Mend", 1, "nova")
	var bar := _bar([mace, mend], "Fire")
	assert_eq(bar.slot_count(), 2, "two spells, two slots")
	assert_eq(bar.slot_text(0), "Mace 3 · Fire", "the weapon slot carries the imbue")
	assert_eq(bar.slot_text(1), "Mend 1", "later slots do not")
	mace.free()
	mend.free()
	bar.free()

func test_an_empty_bar_draws_nothing() -> void:
	var bar := _bar([])
	assert_eq(bar.slot_count(), 0, "no spells, no slots")
	bar.free()

func test_a_ready_spell_fills_its_meter() -> void:
	var mace := _ability("Mace", 1)
	var bar := _bar([mace])
	assert_almost_eq(bar.slot_fraction(0), 1.0, 0.001, "ready reads full")
	mace.free()
	bar.free()

func test_a_cooling_spell_drains_its_meter_and_dims() -> void:
	var mace := _ability("Mace", 1)
	mace._cooldown = 1.8
	mace._rearm = 3.6
	var bar := _bar([mace])
	bar.tick(0.1)
	assert_almost_eq(bar.slot_fraction(0), 0.5, 0.01, "half the wait spent")
	assert_true((bar.get_child(0) as VBoxContainer).get_child(0).modulate.a < 1.0, "the name dims while cooling")
	mace.free()
	bar.free()

func test_a_refresh_replaces_the_slots() -> void:
	var mace := _ability("Mace", 1)
	var mend := _ability("Mend", 1)
	var bar := _bar([mace, mend])
	assert_eq(bar.slot_count(), 2, "two before")
	bar.refresh([mace])
	assert_eq(bar.slot_count(), 1, "one after")
	mace.free()
	mend.free()
	bar.free()
