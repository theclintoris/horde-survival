extends TestCase

func test_a_charge_is_spent_once_then_refused() -> void:
	var draft := DraftActions.new()
	draft.bind(2, 1, 1)
	assert_eq(draft.can("reroll"), true, "two charges")
	assert_eq(draft.spend("reroll"), true, "first")
	assert_eq(draft.spend("reroll"), true, "second")
	assert_eq(draft.spend("reroll"), false, "third refused")
	assert_eq(draft.can("reroll"), false, "none left")
	assert_eq(draft.can("banish"), true, "banish untouched")

func test_a_spend_never_goes_negative() -> void:
	var draft := DraftActions.new()
	draft.bind(0, 0, 0)
	assert_eq(draft.spend("banish"), false, "refused")
	assert_eq(draft.spend("lock"), false, "refused")
	assert_eq(draft.can("nonsense"), false, "unknown kinds have no charge")
	assert_eq(draft.spend("nonsense"), false, "and cannot be spent")

func test_banish_records_the_id_for_the_run() -> void:
	var draft := DraftActions.new()
	draft.bind(0, 1, 0)
	assert_eq(draft.is_banished("stat_Damage"), false, "not yet")
	assert_eq(draft.spend("banish"), true, "spent")
	draft.banish_id("stat_Damage")
	assert_eq(draft.is_banished("stat_Damage"), true, "recorded")
	assert_eq(draft.is_banished("stat_Max HP"), false, "only that id")

func test_a_lock_hands_back_a_copy_once() -> void:
	var draft := DraftActions.new()
	draft.bind(0, 0, 1)
	var offers: Array[Dictionary] = [{"id": "a"}, {"id": "b"}, {"id": "c"}]
	draft.set_locked(offers)
	offers[0]["id"] = "mutated"
	assert_eq(str(draft.locked_offers()[0]["id"]), "a", "stored a copy")
	var taken := draft.take_locked()
	assert_eq(taken.size(), 3, "three offers")
	assert_eq(draft.locked_offers().size(), 0, "the lock is spent")

func test_finalise_flips_the_build() -> void:
	var draft := DraftActions.new()
	var build := BuildState.new()
	assert_eq(build.finalised, false, "open")
	draft.finalise(build)
	assert_eq(build.finalised, true, "closed")

func test_banished_ids_are_a_sorted_snapshot() -> void:
	var draft := DraftActions.new()
	draft.banish_id("stat_Damage")
	draft.banish_id("aspect_arcane_bolt_speed")
	assert_eq(",".join(draft.banished_ids()), "aspect_arcane_bolt_speed,stat_Damage", "sorted, no duplicates")
	draft.banish_id("stat_Damage")
	assert_eq(draft.banished_ids().size(), 2, "banishing twice does not duplicate")

func test_a_finalised_build_is_never_offered_a_new_spell() -> void:
	var build := BuildState.new()
	for id in ["arcane_blast", "mana_lance", "gravity_well"]:
		build.add_ability(id)
	var pool: Array = []
	for row in ClassKit.rows_for("wizard"):
		pool.append(str(row["id"]))
	var offered_replace := false
	for seed_value in range(0, 40):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for card in CardDeck.level_up(build.as_context(), rng, ["hit"], pool, "wizard"):
			if str(card.get("kind", "")) == "replace":
				offered_replace = true
	assert_true(offered_replace, "an open full build can replace")
	build.finalise()
	for seed_value in range(0, 40):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for card in CardDeck.level_up(build.as_context(), rng, ["hit"], pool, "wizard"):
			assert_true(not ["learn", "replace"].has(str(card.get("kind", ""))), "no new spell after finalising")
