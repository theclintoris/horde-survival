extends TestCase

const CATALOGUE := "res://run/run_modifiers.json"

func test_catalogue_has_nineteen_entries() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	assert_eq(cat.size(), 19, "scroll catalogue size")

func test_every_entry_uses_a_known_kind() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	for id in cat:
		assert_true(RunModifiers.KINDS.has(cat[id]["kind"]), id + " kind")

func test_multipliers_multiply_and_additives_add() -> void:
	var m := RunModifiers.new()
	assert_true(m.add("glass_cannon"))
	assert_true(m.add("blood_tithe"))
	assert_almost_eq(m.mult("damage_mult"), 1.25, 0.0001, "damage stacks")
	assert_true(m.add("cinder_trail"))
	assert_almost_eq(m.mult("spread_radius_mult"), 2.0, 0.0001, "spread applied")
	assert_eq(m.count("heal_per_kill"), 1, "hook counted")

func test_missing_kind_is_neutral() -> void:
	var m := RunModifiers.new()
	assert_almost_eq(m.mult("area_mult"), 1.0, 0.0001, "absent multiplier is 1")
	assert_almost_eq(m.add_total("crit_chance_add"), 0.0, 0.0001, "absent add is 0")

func test_duplicate_scroll_is_ignored() -> void:
	var m := RunModifiers.new()
	assert_true(m.add("glass_cannon"))
	assert_true(not m.add("glass_cannon"), "second copy refused")
	assert_almost_eq(m.mult("damage_mult"), 1.25, 0.0001, "applied once")

func test_unknown_id_is_refused() -> void:
	var m := RunModifiers.new()
	assert_true(not m.add("no_such_scroll"), "unknown refused")
	assert_eq(m.ids().size(), 0, "nothing added")

func test_unknown_kind_in_catalogue_is_a_validation_error() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	var bad := cat.duplicate(true)
	bad["broken"] = {"name": "Broken", "kind": "not_a_kind", "value": 1.0}
	assert_eq(RunModifiers.validate(bad).size(), 1, "one problem reported")

func test_missing_catalogue_returns_empty() -> void:
	assert_eq(RunModifiers.load_catalogue("res://run/nope.json").size(), 0, "empty on missing")

func test_extra_fields_are_readable() -> void:
	var m := RunModifiers.new()
	m.add("glass_cannon")
	assert_almost_eq(m.value_of("glass_cannon", "hp_mult", 1.0), 0.8, 0.0001, "hp cost")
	assert_almost_eq(m.value_of("cinder_trail", "hp_mult", 1.0), 1.0, 0.0001, "fallback")

func test_entries_can_be_added_without_a_catalogue_row() -> void:
	var m := RunModifiers.new()
	m.add_entry("crit_chance_add", 0.10)
	assert_almost_eq(m.add_total("crit_chance_add"), 0.10, 0.0001, "synthetic entry")
	assert_eq(m.count("crit_chance_add"), 1, "counted")

func test_multipliers_accumulate_across_entries() -> void:
	var m := RunModifiers.new()
	m.add("glass_cannon")
	m.add_entry("damage_mult", 1.1)
	assert_almost_eq(m.mult("damage_mult"), 1.375, 0.0001, "damage multipliers multiply")
	m.add_entry("crit_chance_add", 0.10)
	m.add_entry("crit_chance_add", 0.05)
	m.add_entry("damage_mult", 2.0)
	assert_almost_eq(m.add_total("crit_chance_add"), 0.15, 0.0001, "crit bonuses sum")
	assert_eq(m.count("crit_chance_add"), 2, "crit bonuses counted")

func test_ids_and_has_ignore_synthetic_entries() -> void:
	var m := RunModifiers.new()
	m.add("glass_cannon")
	m.add("hunger")
	assert_eq(m.ids(), ["glass_cannon", "hunger"], "ids keep add order")
	m.add_entry("crit_chance_add", 0.1)
	assert_eq(m.ids().size(), 2, "synthetic entry has no id")
	assert_true(not m.has(""), "empty id is never held")

func test_catalogue_rows_are_exactly_the_design() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	var ids: Array = cat.keys()
	assert_eq(ids, [
		"cinder_trail", "static_bloom", "last_rites", "creeping_rot", "deep_freeze", "tidecall",
		"reapers_step", "momentum", "bulwark", "second_wind", "glass_cannon", "hunger",
		"magnetised",
		"echo", "overcharged", "overkill_carry", "time_dilation", "blood_tithe", "culling_mark",
	], "catalogue rows and order")
	for i in ids.size():
		var row: Dictionary = cat[ids[i]]
		var tier_value: Variant = row.get("tier")
		assert_eq(tier_value, 1 if i < 13 else 2, ids[i] + " tier")
		assert_true(tier_value == 1 or tier_value == 2, ids[i] + " tier is one or two")
		for field in ["name", "kind", "value", "element", "description", "tier"]:
			assert_true(row.has(field), ids[i] + " has " + field)
		assert_true(typeof(row["value"]) == TYPE_INT or typeof(row["value"]) == TYPE_FLOAT, ids[i] + " numeric value")
	assert_almost_eq(float(cat["overcharged"]["value"]), 1.5, 0.0001, "overcharged value")
	assert_eq(cat["tidecall"]["element"], "Water", "tidecall element")

func test_validate_rejects_malformed_rows() -> void:
	var bad := RunModifiers.load_catalogue(CATALOGUE)
	bad["no_value"] = {"name": "No Value", "kind": "damage_mult", "tier": 1}
	var not_a_row := {"name": "Not A Dict", "kind": "heal_mult", "tier": 1}
	bad["not_a_dict"] = not_a_row
	bad["not_a_dict"] = "oops"
	bad["bad_kind"] = {"name": "Bad Kind", "kind": "nope", "value": 1.0, "tier": 1}
	assert_eq(RunModifiers.validate(bad).size(), 3, "one problem per bad row")
