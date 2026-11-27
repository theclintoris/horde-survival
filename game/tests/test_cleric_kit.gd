extends TestCase

const ALLOWED := ["weapon", "blessing", "aura", "barrier", "placed_rune", "nova"]

func _rows() -> Array:
	var text := FileAccess.get_file_as_string("res://classes/cleric.json")
	return JSON.parse_string(text) as Array

func test_the_cleric_has_exactly_nine_abilities() -> void:
	var rows := _rows()
	assert_eq(rows.size(), 9, "nine buildable abilities")

func test_rally_is_not_in_the_kit() -> void:
	for row in _rows():
		assert_true(str(row["id"]) != "rally", "Rally is co-op only and out of scope")

func test_every_emitter_is_shared() -> void:
	for row in _rows():
		assert_true(ALLOWED.has(str(row["emitter"])), str(row["id"]) + " uses a shared emitter")

func test_the_mace_is_a_weapon_and_mends() -> void:
	var rows := _rows()
	assert_eq(str(rows[0]["id"]), "mace", "the mace leads")
	assert_eq(str(rows[0]["emitter"]), "weapon", "a weapon, not a spell")
	assert_true(float(rows[1]["base_heal"]) > 0.0, "Mend heals")
	assert_eq(str(rows[7]["emitter"]), "placed_rune", "Consecration is ground")
	assert_eq(str(rows[8]["emitter"]), "nova", "Absolution is a burst")

func test_every_ability_has_a_cooldown() -> void:
	for row in _rows():
		assert_true(row.has("cooldown"), str(row["id"]) + " has a cooldown")
