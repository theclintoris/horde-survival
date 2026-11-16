extends TestCase

func test_damage_ability_offers_all_eight() -> void:
	var table := ElementTable.load_default()
	assert_eq(table.offered_elements(["hit"]).size(), 8, "all elements for hit")

func test_heal_offers_exactly_water_light_death() -> void:
	var table := ElementTable.load_default()
	var expected: Array[String] = ["Death", "Light", "Water"]
	assert_eq(table.offered_elements(["heal"]), expected, "heal elements")

func test_summon_offers_exactly_four() -> void:
	var table := ElementTable.load_default()
	var expected: Array[String] = ["Death", "Fire", "Ice", "Poison"]
	assert_eq(table.offered_elements(["summon"]), expected, "summon elements")

func test_effect_lookup_is_exact() -> void:
	var table := ElementTable.load_default()
	assert_eq(table.effect("Fire", "hit")["status"], "burn", "fire burn")
	var copy := table.effect("Fire", "hit")
	copy["status"] = "mutated"
	assert_eq(table.effect("Fire", "hit")["status"], "burn", "effect hands back a copy")
	assert_eq(table.effect("Fire", "heal"), {}, "no fire heal rule")

func test_unknown_element_is_empty() -> void:
	assert_eq(ElementTable.load_default().effect("Nope", "hit"), {}, "unknown element")
