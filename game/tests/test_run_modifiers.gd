extends TestCase

const CATALOGUE := "res://run/run_modifiers.json"

func test_catalogue_has_eighteen_entries() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	assert_eq(cat.size(), 18, "scroll catalogue size")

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
