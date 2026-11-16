extends TestCase

func _state() -> Dictionary:
	return {"ability_level": 3, "ability_count": 1, "slots": 4}

func test_prefers_ability_upgrade_over_stat() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 4},
		{"id": "a1", "kind": "ability", "ability_id": "arcane_bolt", "rarity": 0, "replaces": "arcane_bolt", "new_level": 5, "current_level": 3},
		{"id": "n1", "kind": "ability", "ability_id": "ward", "rarity": 4, "new_level": 1},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "a1", "upgrade wins even with a free slot")

func test_never_returns_a_downgrade() -> void:
	var offers: Array[Dictionary] = [{"id": "a1", "kind": "ability", "ability_id": "arcane_bolt", "rarity": 0, "replaces": "arcane_bolt", "new_level": 2, "current_level": 3}]
	assert_eq(str(AutoPick.choose(offers, _state()).get("id", "")), "", "no pick")
	# The card claims its own current_level so 1 -> 2 looks like an upgrade,
	# but the build is already at 3. The build's level decides.
	var lying: Array[Dictionary] = [{"id": "a2", "kind": "ability", "ability_id": "arcane_bolt", "rarity": 4, "replaces": "arcane_bolt", "new_level": 2, "current_level": 1}]
	assert_eq(str(AutoPick.choose(lying, _state()).get("id", "")), "", "card cannot smuggle a downgrade")

func test_never_returns_a_replacement() -> void:
	var offers: Array[Dictionary] = [{"id": "r1", "kind": "ability", "ability_id": "other", "rarity": 4, "replaces": "arcane_bolt", "new_level": 1, "current_level": 3}]
	var state := {"ability_level": 3, "ability_count": 1, "slots": 1}
	assert_eq(str(AutoPick.choose(offers, state).get("id", "")), "", "replacement refused")
	# A card naming an ability the build does not own must never be picked,
	# even when it looks like a level-up of itself.
	var foreign: Array[Dictionary] = [{"id": "r2", "kind": "ability", "ability_id": "frost_nova", "rarity": 4, "replaces": "frost_nova", "new_level": 4, "current_level": 1}]
	assert_eq(str(AutoPick.choose(foreign, state).get("id", "")), "", "unowned ability is not auto-picked")

func test_takes_new_ability_when_a_slot_is_free() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 4},
		{"id": "n1", "kind": "ability", "ability_id": "ward", "rarity": 1, "new_level": 1},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "n1", "new ability")
	var full := {"ability_level": 3, "ability_count": 4, "slots": 4}
	var at_full: Array[Dictionary] = [
		{"id": "n2", "kind": "ability", "ability_id": "blink", "rarity": 4, "new_level": 1},
		{"id": "s3", "kind": "stat", "stat": "Max HP", "rarity": 1},
	]
	assert_eq(AutoPick.choose(at_full, full)["id"], "s3", "no new ability at 4/4")

func test_falls_back_to_the_highest_rarity_stat() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 1},
		{"id": "s2", "kind": "stat", "stat": "Max HP", "rarity": 3},
		{"id": "s3", "kind": "stat", "stat": "Cast Speed", "rarity": 3},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "s2", "rarest stat")
	assert_eq(AutoPick.choose(offers, _state())["id"], "s2", "first offer wins the rarity tie")
	var picked := AutoPick.choose(offers, _state())
	picked["rarity"] = 99
	assert_eq(int(offers[1]["rarity"]), 3, "returned card is a copy")

func test_imbue_is_ignored_by_auto_pick() -> void:
	var offers: Array[Dictionary] = [{"id": "i1", "kind": "imbue", "element": "Fire", "rarity": 4}]
	assert_eq(str(AutoPick.choose(offers, _state()).get("id", "")), "", "imbue skipped")
