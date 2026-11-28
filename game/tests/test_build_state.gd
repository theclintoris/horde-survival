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

func test_ability_card_raises_level_without_a_ceiling() -> void:
	var build := BuildState.new()
	build.add_ranks("arcane_bolt", Aspects.STRENGTH, 12)
	build.apply({"kind": "ability", "ability_id": "arcane_bolt", "rarity": 3})
	assert_eq(build.level_of("arcane_bolt"), 13 + Rarity.ability_levels(3), "the rarity's steps land")
	build.apply({"kind": "ability", "ability_id": "arcane_bolt", "rarity": 4})
	assert_eq(build.level_of("arcane_bolt"), 13 + Rarity.ability_levels(3) + Rarity.ability_levels(4),
			"ranks have no ceiling")

	# The shipped deck, not a hand-written dict, is what AutoPick and BuildState
	# actually see; the real offer must carry both upgrade fields.
	var fresh := BuildState.new()
	fresh.add_ranks("arcane_bolt", Aspects.STRENGTH, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ability_offer: Dictionary = {}
	for offer in CardDeck.offers(fresh.as_context(), rng):
		if str(offer.get("kind", "")) == "ability":
			ability_offer = offer
			break
	assert_true(not ability_offer.is_empty(), "the deck offers the ability upgrade")
	assert_eq(str(ability_offer.get("replaces", "")), "arcane_bolt", "upgrade names the ability it replaces")
	assert_eq(int(ability_offer.get("new_level", 0)), 3 + Rarity.ability_levels(int(ability_offer["rarity"])), "new level is the current level plus the rolled rarity step")
	fresh.apply(ability_offer)
	assert_true(fresh.ability_level > 3, "applying the real offer raises the level")
	fresh.set_ranks("arcane_bolt", Aspects.STRENGTH, 13)
	var last_upgrade := CardDeck.offers(fresh.as_context(), rng)[0]
	assert_eq(last_upgrade["new_level"], 15, "the deck also caps upgrades")
	assert_eq(CardText.face(last_upgrade), "Arcane Bolt +1 level", "the card prints the actual increase")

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
		for card in CardDeck.offers(fresh.as_context(), rng):
			if card["kind"] == "imbue":
				seen[card["element"]] = true
	assert_eq(seen.size(), 8, "all eight Arcane Bolt imbues can be drafted")
	fresh.set_ranks("arcane_bolt", Aspects.STRENGTH, 8)
	for card in CardDeck.offers(fresh.as_context(), rng):
		assert_true(card["kind"] != "imbue", "imbues unlock at ten")

func test_context_reports_current_totals() -> void:
	var build := BuildState.new()
	build.apply({"kind": "stat", "stat": "Damage", "rarity": 0, "base": 6.0, "damage_typed": true})
	assert_almost_eq(build.as_context()["stat_total"], 7.5, 0.001, "common damage in context")
	assert_almost_eq(build.as_context()["totals"]["Damage"], 7.5, 0.001, "totals carry Damage")
	assert_eq(build.as_context()["luck"], 0, "context carries luck at zero")
	build.apply({"kind": "stat", "stat": "Luck", "rarity": 0, "base": 1.0, "damage_typed": false})
	assert_eq(build.as_context()["luck"], 1, "context carries luck for the rarity roll")
	assert_almost_eq(build.as_context()["totals"]["Luck"], 1.0, 0.001, "totals carry non-damage stats")
