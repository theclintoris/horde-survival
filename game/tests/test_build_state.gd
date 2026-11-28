extends TestCase

func test_damage_card_moves_the_total_by_the_printed_value() -> void:
	var build := BuildState.new()
	var card := {"kind": "stat", "stat": "Damage", "rarity": 2, "base": 6.0, "damage_typed": true, "scope": "self"}
	var printed := Rarity.value_for(card)
	# Pin the number as well as the agreement: comparing `printed` to `applied`
	# alone is tautological if `value_for` itself regresses. Rare = x3, and
	# damage-typed adds x1.25, so 6 x 3 x 1.25 = 22.5.
	assert_almost_eq(printed, 22.5, 0.001, "rare damage-typed is 22.5")
	build.apply(card)
	assert_almost_eq(build.stat_total("Damage"), 22.5, 0.001, "printed == applied")
	# Two cards of the same stat must add, not replace. Without this the suite
	# stayed green on an implementation that overwrote the previous value.
	build.apply(card)
	assert_almost_eq(build.stat_total("Damage"), 45.0, 0.001, "same stat accumulates")

func _pool() -> Array:
	var ids: Array = []
	for row in ClassKit.rows_for("wizard"):
		ids.append(str(row["id"]))
	return ids

func test_aspect_cards_raise_level_without_a_ceiling() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 12)
	build.apply({"kind": "aspect", "ability_id": "arcane_bolt", "aspect": Aspects.STRENGTH, "ranks": 3, "rarity": 2})
	assert_eq(build.level_of("arcane_bolt"), 16, "the card's ranks land")
	build.apply({"kind": "aspect", "ability_id": "arcane_bolt", "aspect": Aspects.SPEED, "ranks": 2, "rarity": 3})
	assert_eq(build.level_of("arcane_bolt"), 18, "ranks have no ceiling")

	# The shipped deck, not a hand-written dict, is what AutoPick and BuildState
	# actually see; its spell cards must name the held spell and carry its field.
	var fresh := BuildState.new()
	fresh.add_ranks("arcane_bolt", Aspects.STRENGTH, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var aspects: Array[Dictionary] = []
	for card in CardDeck.level_up(fresh.as_context(), rng, ["hit"], ["arcane_bolt"], "wizard"):
		if str(card.get("kind", "")) == "aspect":
			aspects.append(card)
	assert_eq(aspects.size(), 2, "a closed pool still fills both spell slots")
	for card in aspects:
		assert_eq(str(card.get("ability_id", "")), "arcane_bolt", "the offer names the held spell")
		assert_true(int(card.get("ranks", 0)) >= 1, "the offer grows at least one rank")
		assert_true(str(card.get("field", "")) != "", "the offer carries the field it changes")
	fresh.apply(aspects[0])
	assert_true(fresh.level_of("arcane_bolt") > 3, "applying the real offer raises the level")
	assert_eq(CardText.face(aspects[0]), "Arcane Bolt · %s +%d" % [Aspects.label(str(aspects[0]["aspect"])), int(aspects[0]["ranks"])], "the face names the spell and the aspect")

func test_imbue_card_sets_the_element() -> void:
	var build := BuildState.new()
	build.apply({"kind": "imbue", "element": "Death"})
	assert_eq(build.imbue, "Death", "imbue set")
	# First write wins: a second, different imbue must not overwrite. An
	# unconditional assignment stayed green without this line.
	build.apply({"kind": "imbue", "element": "Fire"})
	assert_eq(build.imbue, "Death", "the first imbue survives a second one")

	# Every compatible element can appear in a real draft.
	var fresh := BuildState.new()
	fresh.add_ranks("arcane_bolt", Aspects.STRENGTH, 9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var seen: Dictionary = {}
	for i in 64:
		for card in CardDeck.level_up(fresh.as_context(), rng, ["hit"], _pool(), "wizard"):
			if str(card.get("kind", "")) == "imbue":
				seen[str(card["element"])] = true
	assert_eq(seen.size(), 8, "all eight Arcane Bolt imbues can be drafted")
	fresh.set_ranks("arcane_bolt", Aspects.STRENGTH, 8)
	for i in 20:
		for card in CardDeck.level_up(fresh.as_context(), rng, ["hit"], _pool(), "wizard"):
			assert_true(str(card["kind"]) != "imbue", "imbues unlock at ten")

func test_context_reports_current_totals() -> void:
	var build := BuildState.new()
	build.apply({"kind": "stat", "stat": "Damage", "rarity": 0, "base": 6.0, "damage_typed": true})
	assert_almost_eq(build.as_context()["stat_total"], 7.5, 0.001, "common damage in context")
	assert_almost_eq(build.as_context()["totals"]["Damage"], 7.5, 0.001, "totals carry Damage")
	assert_eq(build.as_context()["luck"], 0, "context carries luck at zero")
	build.apply({"kind": "stat", "stat": "Luck", "rarity": 0, "base": 1.0, "damage_typed": false})
	assert_eq(build.as_context()["luck"], 1, "context carries luck for the rarity roll")
	assert_almost_eq(build.as_context()["totals"]["Luck"], 1.0, 0.001, "totals carry non-damage stats")
