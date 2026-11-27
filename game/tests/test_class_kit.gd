extends TestCase
class_name TestClassKit

func test_the_mace_row_becomes_a_weapon_definition() -> void:
	var def := ClassKit.definition_for("cleric", "mace")
	assert_eq(def.emitter, "weapon", "mace is a weapon")
	assert_eq(def.id, "mace", "id travels")
	assert_eq(def.display_name, "Mace", "name travels")
	assert_almost_eq(def.base_1, 9.0, 0.001, "base travels")
	assert_almost_eq(def.cadence, 1.1, 0.001, "cooldown becomes cadence")
	assert_almost_eq(def.area, 2.6, 0.001, "radius becomes area")
	assert_almost_eq(def.arc_degrees, 110.0, 0.001, "arc travels")

func test_a_row_without_a_weapon_is_still_loaded() -> void:
	var def := ClassKit.definition_for("cleric", "zeal")
	assert_eq(def.emitter, "blessing", "zeal is a blessing")
	assert_almost_eq(def.cadence, 12.0, 0.001, "the renewal timer becomes the cadence")

func test_an_unknown_row_falls_back_to_the_opener() -> void:
	var def := ClassKit.definition_for("cleric", "not_a_spell")
	assert_eq(def.id, "arcane_bolt", "fallback id")
	assert_eq(def.emitter, "projectile", "fallback emitter")
