extends TestCase

## The timeout fallback must only spend the choice on a card it can take back.
## Aspect cards grow a spell the build already owns, so they are always safe; a
## learn needs a free slot; a replace or an imbue costs a spell and is never
## auto-picked. Rarest-then-first breaks ties inside a bucket.

func _state() -> Dictionary:
	return {"ability_level": 3, "ability_count": 1, "slots": 4}

func test_prefers_an_aspect_over_a_learn_and_a_stat() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 4},
		{"id": "l1", "kind": "learn", "ability_id": "meteor", "rarity": 2},
		{"id": "a1", "kind": "aspect", "ability_id": "arcane_bolt", "aspect": Aspects.STRENGTH, "ranks": 1, "rarity": 0},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "a1", "a safe aspect wins")

func test_takes_a_learn_only_while_a_slot_is_free() -> void:
	var offers: Array[Dictionary] = [
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 4},
		{"id": "l1", "kind": "learn", "ability_id": "meteor", "rarity": 1},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "l1", "room exists")
	var full := {"ability_level": 3, "ability_count": 4, "slots": 4}
	assert_eq(AutoPick.choose(offers, full)["id"], "s1", "no room, no learn")

func test_never_returns_a_replacement_or_an_imbue() -> void:
	var replace: Array[Dictionary] = [{"id": "r1", "kind": "replace", "ability_id": "meteor", "replaces": "mace", "new_level": 9, "rarity": 4}]
	assert_eq(str(AutoPick.choose(replace, _state()).get("id", "")), "", "replace refused")
	var imbue: Array[Dictionary] = [{"id": "i1", "kind": "imbue", "element": "Fire", "rarity": 4}]
	assert_eq(str(AutoPick.choose(imbue, _state()).get("id", "")), "", "imbue refused")

func test_aspect_bucket_takes_the_rarest() -> void:
	var offers: Array[Dictionary] = [
		{"id": "a1", "kind": "aspect", "ability_id": "arcane_bolt", "aspect": Aspects.STRENGTH, "ranks": 1, "rarity": 1},
		{"id": "a2", "kind": "aspect", "ability_id": "arcane_bolt", "aspect": Aspects.SPEED, "ranks": 2, "rarity": 3},
		{"id": "s1", "kind": "stat", "stat": "Damage", "rarity": 4},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "a2", "rarest aspect")

func test_learn_bucket_takes_the_rarest() -> void:
	var offers: Array[Dictionary] = [
		{"id": "l1", "kind": "learn", "ability_id": "meteor", "rarity": 0},
		{"id": "l2", "kind": "learn", "ability_id": "ward", "rarity": 3},
	]
	assert_eq(AutoPick.choose(offers, _state())["id"], "l2", "rarest learn")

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

func test_an_empty_hand_returns_no_pick() -> void:
	assert_eq(str(AutoPick.choose([], _state()).get("id", "")), "", "nothing to take")
