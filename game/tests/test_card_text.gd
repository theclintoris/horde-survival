extends TestCase

func test_face_uses_the_coarse_unit() -> void:
	var card := {"kind": "stat", "stat": "Damage", "rarity": 2, "base": 6.0, "damage_typed": true}
	assert_eq(CardText.face(card), "Damage +22.5%")

func test_face_for_an_aspect_names_the_spell_and_the_aspect() -> void:
	var card := {"kind": "aspect", "ability_id": "arcane_bolt", "ability_name": "Arcane Bolt", "aspect": Aspects.STRENGTH, "ranks": 2}
	assert_eq(CardText.face(card), "Arcane Bolt · Strength +2")

func test_face_for_learn_names_the_spell() -> void:
	assert_eq(CardText.face({"kind": "learn", "ability_id": "meteor", "ability_name": "Meteor"}), "Learn Meteor")

func test_face_for_replace_names_both_spells() -> void:
	var card := {"kind": "replace", "ability_id": "meteor", "ability_name": "Meteor", "replaces": "mace", "replaces_name": "Mace"}
	assert_eq(CardText.face(card), "Replace Mace with Meteor")

func test_detail_for_an_aspect_prints_the_field_change() -> void:
	var card := {"kind": "aspect", "ability_id": "arcane_bolt", "ability_name": "Arcane Bolt", "aspect": Aspects.STRENGTH, "ranks": 2, "rarity": 0, "field": "base", "before": 18.0, "after": 20.88, "scope": "self"}
	assert_eq(CardText.detail(card, {}), "Damage 18 → 20.9 · applies to you")

func test_detail_for_learn_prints_its_ranks() -> void:
	var card := {"kind": "learn", "ability_id": "meteor", "ability_name": "Meteor", "aspect": Aspects.STRENGTH, "ranks": 2, "rarity": 3, "scope": "self"}
	assert_eq(CardText.detail(card, {}), "Calls down a delayed strike · 2 ranks")

func test_detail_for_a_learn_with_no_ranks_drops_the_rank_clause() -> void:
	var card := {"kind": "learn", "ability_id": "meteor", "ability_name": "Meteor", "ranks": 0, "rarity": 0, "scope": "self"}
	assert_eq(CardText.detail(card, {}), "Calls down a delayed strike")
	var ranked := {"kind": "learn", "ability_id": "meteor", "ability_name": "Meteor", "ranks": 3, "rarity": 0, "scope": "self"}
	assert_eq(CardText.detail(ranked, {}), "Calls down a delayed strike · 3 ranks")

func test_detail_for_replace_prints_the_real_arrival() -> void:
	var card := {"kind": "replace", "ability_id": "meteor", "ability_name": "Meteor", "replaces": "mace", "replaces_name": "Mace", "new_level": 9, "rarity": 2, "scope": "self"}
	assert_eq(CardText.detail(card, {}), "Calls down a delayed strike\nLevel 9 · keeps 8 ranks (80%)")

func test_face_for_imbue_names_the_element() -> void:
	assert_eq(CardText.face({"kind": "imbue", "element": "Fire"}), "Imbue: Fire")
	assert_eq(CardText.face({"kind": "imbue"}), "Imbue: Unknown")

func test_discrete_stat_face_is_whole_points() -> void:
	var card := {"kind": "stat", "stat": "Reroll", "rarity": 4, "base": 1.0, "damage_typed": false}
	assert_eq(CardText.face(card), "Reroll +3")
	assert_eq(CardText.detail(card, {"stat_total": 4.0}), "Reroll +3 · 4 → 7 · applies to you")

func test_detail_prints_before_and_after() -> void:
	var card := {"kind": "stat", "stat": "Damage", "rarity": 2, "base": 6.0, "damage_typed": true, "scope": "self"}
	assert_eq(CardText.detail(card, {"stat_total": 118.0}), "Damage +22.5% · 118% → 140.5% · applies to you")
	var context := {"stat_total": 118.0, "totals": {"Damage": 118.0, "Exp Gain": 3.0}}
	assert_eq(CardText.detail(card, context), "Damage +22.5% · 118% → 140.5% · applies to you")
	var party_card := {"kind": "stat", "stat": "Exp Gain", "rarity": 1, "base": 5.0, "damage_typed": false, "scope": "party"}
	assert_eq(CardText.detail(party_card, context), "Exp Gain +10% · 3% → 13% · party-wide")
	# A stat the build does not hold yet must read from zero, not inherit
	# `stat_total` (one hardcoded stat). This printed "7.5% -> 13.5%" for Max HP.
	var held := {"stat_total": 7.5, "totals": {"Damage": 7.5}}
	var hp_card := {"kind": "stat", "stat": "Max HP", "rarity": 0, "base": 6.0, "damage_typed": false, "scope": "self"}
	assert_eq(CardText.detail(hp_card, held), "Max HP +6% · 0% → 6% · applies to you")

func test_detail_marks_party_scope() -> void:
	var card := {"kind": "stat", "stat": "Exp Gain", "rarity": 1, "base": 5.0, "damage_typed": false, "scope": "party"}
	assert_eq(CardText.detail(card, {"stat_total": 0.0}), "Exp Gain +10% · 0% → 10% · party-wide")

func test_fmt_strips_trailing_zeroes() -> void:
	assert_eq(CardText.fmt(22.0), "22")
	assert_eq(CardText.fmt(22.5), "22.5")
	assert_eq(CardText.fmt(0.0), "0")

func test_detail_prints_reduction_as_a_percentage_and_seconds_to_one_decimal() -> void:
	var reduction := {"kind": "aspect", "field": "reduction", "before": 0.15, "after": 0.17, "scope": "self"}
	assert_eq(CardText.detail(reduction, {}), "Damage reduced 15% → 17% · applies to you")
	var duration := {"kind": "aspect", "field": "duration", "before": 6.0, "after": 7.2, "scope": "self"}
	assert_eq(CardText.detail(duration, {}), "Duration (s) 6.0 → 7.2 · applies to you")
	var cooldown := {"kind": "aspect", "field": "cooldown", "before": 1.1, "after": 1.0, "scope": "self"}
	assert_eq(CardText.detail(cooldown, {}), "Cooldown (s) 1.1 → 1.0 · applies to you")
