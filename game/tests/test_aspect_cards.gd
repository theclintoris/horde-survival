extends TestCase

## The level-up deck: four cards, two of them spells and two distinct stats.
## Spell cards name the spell they grow, and a new spell only arrives on a 25%
## roll - as a learn while the build has room, or a replace once it is full.

const SPELL_KINDS := ["aspect", "learn", "replace"]

func _rng(seed_value := 7) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _pool_for(class_id := "wizard") -> Array:
	var ids: Array = []
	for row in ClassKit.rows_for(class_id):
		ids.append(str(row["id"]))
	return ids

func _pool() -> Array:
	return _pool_for("wizard")

func _state(ids: Array = ["arcane_bolt"]) -> Dictionary:
	var held: Array = []
	for id in ids:
		held.append({"ability_id": str(id), "aspects": {}, "imbue": "", "second_imbue": ""})
	return {"stat_total": 0.0, "totals": {}, "luck": 0, "ability_id": "arcane_bolt",
		"ability_level": 1, "ability_count": held.size(), "slots": 4, "imbue": "",
		"abilities": held, "finalised": false}

func _cards(state: Dictionary, seed_value: int, banished: Array = []) -> Array[Dictionary]:
	return CardDeck.level_up(state, _rng(seed_value), ["hit"], _pool(), "wizard", banished)

func test_a_screen_is_always_four_cards() -> void:
	var cards := _cards(_state(), 7)
	assert_eq(cards.size(), 4, "four cards per level-up")

func test_two_cards_are_spells_and_two_are_stat() -> void:
	var cards := _cards(_state(), 7)
	var spells := 0
	var stats := 0
	for card in cards:
		if SPELL_KINDS.has(str(card.get("kind", ""))):
			spells += 1
		else:
			assert_eq(str(card.get("kind", "")), "stat", "the other cards are stat cards")
			stats += 1
	assert_eq(spells, 2, "two spell cards")
	assert_eq(stats, 2, "two stat cards")

func test_no_card_id_repeats() -> void:
	var seen := {}
	for card in _cards(_state(), 7):
		var id := str(card.get("id", ""))
		assert_true(not seen.has(id), "distinct id " + id)
		seen[id] = true

func test_an_aspect_card_names_the_spell_it_grows() -> void:
	var cards := _cards(_state(), 7)
	var found := false
	for card in cards:
		if str(card.get("kind", "")) != "aspect":
			continue
		found = true
		var spell_id := str(card.get("ability_id", ""))
		var row := ClassKit.row("wizard", spell_id)
		assert_true(not row.is_empty(), "the aspect names a held wizard spell")
		assert_eq(str(card.get("ability_name", "")), str(row["name"]), "the spell's name")
		assert_true(Aspects.list_for(row).has(str(card.get("aspect", ""))), "the row authors the aspect")
		assert_true(int(card.get("ranks", 0)) >= 1, "an aspect card always grows a rank")
	assert_true(found, "an aspect card turns up")

func test_multicast_only_arrives_legendary() -> void:
	# Luck leans the rarity table towards legendary; the fixed seed range is
	# deterministic, and the final assertion keeps the claim non-vacuous.
	var state := _state()
	state["luck"] = 20
	var seen := 0
	for seed_value in range(0, 200):
		for card in _cards(state, seed_value):
			if str(card.get("aspect", "")) == Aspects.MULTICAST:
				seen += 1
				assert_eq(int(card.get("rarity", -1)), 4, "multicast is legendary-only")
	assert_true(seen > 0, "a legendary multicast turns up")

func test_banished_cards_never_come_back() -> void:
	var banished := ["aspect_arcane_bolt_speed", "stat_Damage"]
	for seed_value in range(0, 60):
		var cards := _cards(_state(), seed_value, banished)
		assert_eq(cards.size(), 4, "a banish still leaves four cards")
		for card in cards:
			assert_true(not banished.has(str(card.get("id", ""))), "banished id never offered")

func test_a_full_open_build_gets_a_replace() -> void:
	var state := _state(["arcane_bolt", "arcane_blast", "mana_lance", "gravity_well"])
	var seen := false
	for seed_value in range(0, 80):
		for card in _cards(state, seed_value):
			if str(card.get("kind", "")) == "replace":
				seen = true
				assert_true(str(card.get("replaces", "")) != "", "the leaving spell is named")
				assert_true(state["abilities"].any(func(entry): return entry["ability_id"] == card["replaces"]), "the leaving spell is held")
				assert_true(not state["abilities"].any(func(entry): return entry["ability_id"] == card["ability_id"]), "the arrival is not held")
	assert_true(seen, "a replace card turns up")

func test_a_finalised_build_is_never_offered_a_new_spell() -> void:
	var state := _state(["arcane_bolt", "arcane_blast", "mana_lance", "gravity_well"])
	state["finalised"] = true
	for seed_value in range(0, 80):
		for card in _cards(state, seed_value):
			assert_true(not ["learn", "replace"].has(str(card.get("kind", ""))), "no new spell after finalising")

func test_two_banished_stats_still_fill_the_screen() -> void:
	# Four stat candidates remain after two banishes, so the screen still pads
	# to four with two spell cards and two distinct stats.
	var banished := ["stat_Damage", "stat_Max HP"]
	for seed_value in range(0, 20):
		var cards := _cards(_state(), seed_value, banished)
		assert_eq(cards.size(), 4, "four cards remain")
		var spells := 0
		var stats := 0
		var stat_ids := {}
		for card in cards:
			assert_true(not banished.has(str(card.get("id", ""))), "banished stays out")
			if SPELL_KINDS.has(str(card.get("kind", ""))):
				spells += 1
			else:
				stats += 1
				stat_ids[str(card.get("id", ""))] = true
		assert_eq(spells, 2, "two spell cards")
		assert_eq(stats, 2, "two stat cards")
		assert_eq(stat_ids.size(), 2, "the two stats are distinct")

func test_a_banished_out_stat_pool_shrinks_the_screen() -> void:
	# All six stats banned: the screen shrinks to the spell cards rather than
	# duplicating one or resurrecting a banished id.
	var all_stats := [
		"stat_Damage", "stat_Cast Speed", "stat_Critical Damage",
		"stat_Critical Chance", "stat_Max HP", "stat_Move Speed",
	]
	for seed_value in range(0, 20):
		var cards := _cards(_state(), seed_value, all_stats)
		assert_eq(cards.size(), 2, "two spell cards and no stat padding")
		var ids := {}
		for card in cards:
			assert_true(SPELL_KINDS.has(str(card.get("kind", ""))), "only spell cards remain")
			ids[str(card.get("id", ""))] = true
		assert_eq(ids.size(), 2, "two distinct cards")

func test_at_ten_the_screen_is_one_imbue_and_three_stats() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 9)
	assert_eq(build.ability_level, 10, "the imbue unlocks at ten")
	var seen := false
	for seed_value in range(0, 20):
		var cards := CardDeck.level_up(build.as_context(), _rng(seed_value), ["hit"], _pool(), "wizard")
		assert_eq(cards.size(), 4, "four cards")
		var imbues := 0
		var stats := 0
		var ids := {}
		for card in cards:
			var id := str(card.get("id", ""))
			assert_true(not ids.has(id), "distinct ids")
			ids[id] = true
			match str(card.get("kind", "")):
				"imbue":
					imbues += 1
					seen = true
					assert_eq(id, "imbue_" + str(card.get("element", "")).to_lower(), "the elemental id")
				"stat":
					stats += 1
		assert_eq(imbues, 1, "exactly one imbue")
		assert_eq(stats, 3, "three distinct stats")
	assert_true(seen, "an imbue screen turns up")

func test_a_banished_imbue_element_is_never_offered() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 9)
	var saw_other := false
	for seed_value in range(0, 40):
		var cards := CardDeck.level_up(build.as_context(), _rng(seed_value), ["hit"], _pool(), "wizard", ["imbue_fire"])
		assert_eq(cards.size(), 4, "still four cards")
		for card in cards:
			assert_true(str(card.get("id", "")) != "imbue_fire", "the banished element stays out")
			if str(card.get("kind", "")) == "imbue":
				saw_other = true
	assert_true(saw_other, "another element still imbues")

func _strength_aspect(class_id: String, spell_id: String) -> Dictionary:
	var found: Dictionary = {}
	for seed_value in range(0, 120):
		for card in CardDeck.level_up(_state([spell_id]), _rng(seed_value), ["hit"], _pool_for(class_id), class_id):
			if str(card.get("kind", "")) == "aspect" and str(card.get("ability_id", "")) == spell_id \
					and str(card.get("aspect", "")) == Aspects.STRENGTH:
				found = card
				break
		if not found.is_empty():
			break
	return found

func test_a_heal_row_names_heal_not_base() -> void:
	# Mend and Hymn author only `base_heal`; both must say heal, not base.
	for row in [["mend", 30.0], ["hymn_of_renewal", 4.0]]:
		var spell_id := str(row[0])
		var authored := float(row[1])
		var found := _strength_aspect("cleric", spell_id)
		assert_true(not found.is_empty(), "a %s Strength aspect turns up" % spell_id)
		var ranks := int(found["ranks"])
		assert_eq(str(found["field"]), "heal", "%s is a heal row" % spell_id)
		assert_almost_eq(float(found["before"]), authored, 0.001, "%s's authored heal" % spell_id)
		assert_almost_eq(float(found["after"]), authored * (1.0 + 0.08 * float(ranks)), 0.001, "%s grows with Strength" % spell_id)
	# A row with neither key must not claim to heal zero.
	var void_values := CardDeck._aspect_values({"name": "Void"}, Aspects.STRENGTH, 0, 1)
	assert_eq(str(void_values["field"]), "base", "no base and no base_heal is not heal")
	assert_almost_eq(float(void_values["before"]), 0.0, 0.001, "and it is zero")

func test_a_learn_only_arrives_with_room_and_once_a_screen() -> void:
	var state := _state()
	for seed_value in range(0, 60):
		var learns := 0
		for card in _cards(state, seed_value):
			if str(card.get("kind", "")) == "learn":
				learns += 1
				assert_eq(str(card.get("id", "")), "learn_" + str(card.get("ability_id", "")), "the learn id names the spell")
				assert_true(not ["arcane_bolt"].has(str(card.get("ability_id", ""))), "the learned spell is not held")
		assert_true(learns <= 1, "at most one learn a screen")
	# No room: a full build never learns.
	var full := _state(["arcane_bolt", "arcane_blast", "mana_lance", "gravity_well"])
	for seed_value in range(0, 60):
		for card in _cards(full, seed_value):
			assert_true(str(card.get("kind", "")) != "learn", "no learn without a free slot")

func test_reach_previews_the_field_its_emitter_actually_reads() -> void:
	var bolt := ClassKit.row("wizard", "arcane_bolt")
	var bolt_values := CardDeck._aspect_values(bolt, Aspects.REACH, 0, 1)
	assert_eq(str(bolt_values["field"]), "range", "a projectile grows its flat range, not its radius")
	assert_almost_eq(float(bolt_values["before"]), 14.0, 0.001, "the auto-target reach")
	assert_almost_eq(float(bolt_values["after"]), 15.12, 0.001, "14 x 1.08")
	assert_eq(CardText.detail({"kind": "aspect", "field": bolt_values["field"],
			"before": bolt_values["before"], "after": bolt_values["after"], "scope": "self"}, {}),
			"Range (m) 14 → 15.1 · applies to you", "and the card prints that field")

	var mace := ClassKit.row("cleric", "mace")
	var mace_values := CardDeck._aspect_values(mace, Aspects.REACH, 0, 1)
	assert_eq(str(mace_values["field"]), "area", "a weapon grows its arc area")
	assert_almost_eq(float(mace_values["before"]), 2.6, 0.001, "the authored arc radius")
	assert_almost_eq(float(mace_values["after"]), 2.808, 0.001, "2.6 x 1.08")
	assert_eq(CardText.detail({"kind": "aspect", "field": mace_values["field"],
			"before": mace_values["before"], "after": mace_values["after"], "scope": "self"}, {}),
			"Radius (m) 2.6 → 2.8 · applies to you", "and the card prints that field")
