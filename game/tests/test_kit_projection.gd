extends TestCase

func test_mend_carries_its_heal_and_duration_fields() -> void:
	var def := ClassKit.definition_for("cleric", "mend")
	assert_almost_eq(def.base_heal, 30.0, 0.001, "base_heal projects")
	assert_true(def.instant, "instant projects")

func test_warding_light_carries_its_shield() -> void:
	var def := ClassKit.definition_for("cleric", "warding_light")
	assert_almost_eq(def.shield, 40.0, 0.001, "shield projects")
	assert_almost_eq(def.duration, 8.0, 0.001, "duration projects")

func test_sanctuary_carries_its_reduction() -> void:
	var def := ClassKit.definition_for("cleric", "sanctuary")
	assert_almost_eq(def.reduction, 0.15, 0.001, "reduction projects")

func test_absolution_carries_its_cleanse() -> void:
	var def := ClassKit.definition_for("cleric", "absolution")
	assert_eq(def.cleanse, ["burn", "poison", "chilled"], "cleanse projects")

func test_a_row_without_base_deals_no_damage() -> void:
	var def := ClassKit.definition_for("cleric", "mend")
	assert_almost_eq(def.base_1, 0.0, 0.001, "no base key means no damage")

func test_a_weapon_only_commits_inside_its_reach() -> void:
	var def := ClassKit.definition_for("cleric", "mace")
	assert_almost_eq(def.range_m, 2.6, 0.001, "reach equals the arc radius")

func test_a_spell_keeps_the_default_range() -> void:
	var def := ClassKit.definition_for("wizard", "arcane_bolt")
	assert_almost_eq(def.range_m, 14.0, 0.001, "non-weapons keep 14 m")
