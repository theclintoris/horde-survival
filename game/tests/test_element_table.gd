extends TestCase

func test_damage_ability_offers_all_eight() -> void:
	var table := ElementTable.load_default()
	assert_eq(table.offered_elements(["hit"]).size(), 8, "all elements for hit")

func test_heal_ability_never_offers_fire() -> void:
	var table := ElementTable.load_default()
	var offered := table.offered_elements(["heal"])
	assert_eq(offered.has("Fire"), false, "no fire on a heal")
	assert_eq(offered.has("Water"), true, "water on a heal")
	assert_eq(offered.has("Death"), true, "death on a heal")

func test_summon_ability_offers_four() -> void:
	var table := ElementTable.load_default()
	assert_eq(table.offered_elements(["summon"]).size(), 4, "summon elements")

func test_effect_lookup_is_exact() -> void:
	var table := ElementTable.load_default()
	assert_eq(table.effect("Fire", "hit")["status"], "burn", "fire burn")
	assert_eq(table.effect("Fire", "heal"), {}, "no fire heal rule")

func test_unknown_element_is_empty() -> void:
	assert_eq(ElementTable.load_default().effect("Nope", "hit"), {}, "unknown element")
