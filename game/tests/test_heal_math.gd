extends TestCase

func _def(heal: float) -> AbilityDef:
	var def := AbilityDef.new()
	def.base_heal = heal
	return def

func test_strength_ranks_grow_the_multiplier_on_the_damage_curve() -> void:
	# Strength is the same 8% curve the base uses, so 14 ranks read exactly the
	# number the old level-15 band read: 1 + 0.08 * 14.
	var mods := RunModifiers.new()
	assert_almost_eq(HealMath.mult(1.2, 0, mods), 1.2, 0.001, "no ranks is the affinity")
	assert_almost_eq(HealMath.mult(1.2, 14, mods), 2.544, 0.001, "14 ranks sit in the crossover band")
	assert_almost_eq(HealMath.mult(1.2, -3, mods), 1.2, 0.001, "negative ranks clamp at zero")

func test_a_heal_scroll_multiplies_on_top() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("heal_mult", 1.5)
	assert_almost_eq(HealMath.mult(1.0, 0, mods), 1.5, 0.001, "the drafted multiplier is visible")

func test_solo_targeted_heals_land_at_half() -> void:
	assert_almost_eq(HealMath.landing(_def(30.0), 1.0, 100.0, false, 0), 15.0, 0.001, "50% alone")

func test_a_zone_heals_in_full() -> void:
	assert_almost_eq(HealMath.landing(_def(6.0), 1.0, 100.0, true, 0), 6.0, 0.001, "standing in your own ground")

func test_with_allies_present_a_targeted_heal_skips_the_caster() -> void:
	assert_almost_eq(HealMath.landing(_def(30.0), 1.0, 100.0, false, 1), 0.0, 0.001, "no self-heal in a party")

func test_a_heal_never_exceeds_the_missing_health() -> void:
	assert_almost_eq(HealMath.landing(_def(30.0), 1.0, 4.0, true, 0), 4.0, 0.001, "clamped to the gap")

func test_potential_is_the_amount_before_the_gap_caps_it() -> void:
	# The heal trigger compares missing health against what the cast *would*
	# land. That number cannot be the capped one, or "missing >= landing" is
	# true at every gap and the cooldown is burnt on a one-point heal.
	assert_almost_eq(HealMath.potential(_def(30.0), 1.0, false, 0), 15.0, 0.001,
			"solo targeted heals are half")
	assert_almost_eq(HealMath.potential(_def(30.0), 1.2, true, 0), 36.0, 0.001,
			"a zone heal is full")
	assert_almost_eq(HealMath.potential(_def(30.0), 1.0, false, 1), 0.0, 0.001,
			"a party member present means no self-heal")
	assert_almost_eq(HealMath.potential(_def(0.0), 1.0, true, 0), 0.0, 0.001,
			"a damaging cast heals nothing")

func test_landing_is_the_potential_limited_by_the_gap() -> void:
	var def := _def(30.0)
	assert_almost_eq(HealMath.potential(def, 1.0, true, 0), 30.0, 0.001,
			"the potential ignores the gap")
	assert_almost_eq(HealMath.landing(def, 1.0, 4.0, true, 0), 4.0, 0.001,
			"the landing does not")
	assert_almost_eq(HealMath.landing(def, 1.0, 100.0, true, 0), 30.0, 0.001,
			"the full amount when the gap is wide")
	assert_almost_eq(HealMath.landing(def, 1.0, -5.0, true, 0), 0.0, 0.001,
			"never negative")

func test_the_cleanse_list_uses_the_enemy_spelling() -> void:
	assert_eq(Healing.CLEANSED, ["burn", "poison", "chilled"], "chilled is what enemies apply")
