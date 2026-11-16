extends TestCase

func _state() -> Dictionary:
	return {"ability_level": 3, "ability_count": 1, "slots": 4}

func test_prefers_ability_upgrade_over_stat() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 4},
		{"id": "a1", "kind": "ability", "ability_id": "arcane_bolt", "rarity": 0, "replaces": "arcane_bolt", "new_level": 5, "current_level": 3},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "a1", "upgrade wins")

func test_never_returns_a_downgrade() -> void:
	var offers: Array[Dictionary] = [{"id": "a1", "kind": "ability", "ability_id": "arcane_bolt", "rarity": 0, "replaces": "arcane_bolt", "new_level": 2, "current_level": 3}]
	assert_eq(str(AutoPick.choose(offers, _state()).get("id", "")), "", "no pick")

func test_never_returns_a_replacement() -> void:
	var offers: Array[Dictionary] = [{"id": "r1", "kind": "ability", "ability_id": "other", "rarity": 4, "replaces": "arcane_bolt", "new_level": 1, "current_level": 3}]
	var state := {"ability_level": 3, "ability_count": 1, "slots": 1}
	assert_eq(str(AutoPick.choose(offers, state).get("id", "")), "", "replacement refused")

func test_takes_new_ability_when_a_slot_is_free() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 4},
		{"id": "n1", "kind": "ability", "ability_id": "ward", "rarity": 1, "new_level": 1},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "n1", "new ability")

func test_falls_back_to_the_highest_rarity_stat() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 1},
		{"id": "s2", "kind": "stat", "stat": "Max HP", "rarity": 3},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "s2", "rarest stat")

func test_imbue_is_ignored_by_auto_pick() -> void:
	var offers: Array[Dictionary] = [{"id": "i1", "kind": "imbue", "element": "Fire", "rarity": 4}]
	assert_eq(str(AutoPick.choose(offers, _state()).get("id", "")), "", "imbue skipped")
