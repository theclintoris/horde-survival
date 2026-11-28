extends TestCase

func test_damage_mult_scales_hit() -> void:
	var m := RunModifiers.new()
	m.add("glass_cannon")
	assert_almost_eq(DamageModel.hit(5.25, 1.20, 30.96, 0.825, 0.45, m), 98.599 * 1.25, 0.01, "hit scaled")

func test_crit_add_applies_before_the_cap() -> void:
	assert_almost_eq(DamageModel.crit_multiplier(0.48, 1.0), 1.96, 0.001, "unmodified")
	var m := RunModifiers.new()
	m.add_entry("crit_chance_add", 0.10)
	assert_almost_eq(DamageModel.crit_multiplier(0.48, 1.0, m), 2.0, 0.001, "clamped at 50%")
	var room := RunModifiers.new()
	room.add_entry("crit_chance_add", 0.02)
	assert_almost_eq(DamageModel.crit_multiplier(0.48, 1.0, room), 2.0, 0.001, "48 + 2 = 50")

func test_area_mult_scales_radius() -> void:
	var def := AbilityDef.new()
	def.area = 2.0
	var a: Ability = track(Ability.new())
	a.definition = def
	var m := RunModifiers.new()
	m.add_entry("area_mult", 1.3)
	a.apply_modifiers(m)
	assert_almost_eq(a.area(), 2.6, 0.001, "radius scaled")
	a.free()

func test_cast_speed_mult_scales_cadence() -> void:
	var a: Ability = track(Ability.new())
	assert_almost_eq(a.bonus_cast_speed(), 0.0, 0.0001, "no stack, no bonus")
	var m := RunModifiers.new()
	m.add_entry("cast_speed_mult", 1.25)
	a.apply_modifiers(m)
	assert_almost_eq(a.bonus_cast_speed(), 0.25, 0.0001, "25% faster")
	assert_almost_eq(a.cadence(1.0), 1.0 / 1.25, 0.0001, "cadence follows the bonus")
	a.free()

func test_defaults_are_identity() -> void:
	var def := AbilityDef.new()
	def.area = 2.0
	var a: Ability = track(Ability.new())
	a.definition = def
	assert_almost_eq(a.area(), 2.0, 0.0001, "no modifiers, no change")
	assert_almost_eq(a.cadence(1.2), 1.2, 0.0001, "cadence untouched")
	var empty := RunModifiers.new()
	a.apply_modifiers(empty)
	assert_almost_eq(a.area(), 2.0, 0.0001, "empty stack, no change")
	assert_almost_eq(a.cadence(1.2), 1.2, 0.0001, "empty stack, cadence untouched")
	a.free()

func test_stacked_mults_compose() -> void:
	var def := AbilityDef.new()
	def.area = 2.0
	var a: Ability = track(Ability.new())
	a.definition = def
	var m := RunModifiers.new()
	m.add_entry("area_mult", 1.3)
	m.add_entry("area_mult", 1.2)
	m.add_entry("cast_speed_mult", 1.25)
	a.apply_modifiers(m)
	assert_almost_eq(a.area(), 2.0 * 1.56, 0.001, "area multipliers multiply")
	assert_almost_eq(a.cadence(1.0), 1.0 / 1.25, 0.0001, "cast speed divides")
	a.cast_speed_multiplier = 1.10
	a.apply_modifiers(m)
	assert_almost_eq(a.cadence(1.0), 1.0 / 1.375, 0.0001, "stat and scroll compose")
	a.free()
