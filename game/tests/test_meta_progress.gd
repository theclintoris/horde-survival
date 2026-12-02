extends TestCase

const PATH := "user://test_meta.json"

func _fresh() -> MetaProgress:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var meta := MetaProgress.new()
	meta.load_from(PATH)
	return meta

func test_a_won_run_banks_every_bonus() -> void:
	var meta := _fresh()
	assert_eq(meta.run_payout(100, 1.5, 1, true, true), 950, "150 kills + 250 + 150 + 400")
	assert_eq(meta.run_payout(0, 1.0, 0, false, false), 0, "an empty run pays nothing")

func test_a_loss_after_the_boss_appears_never_pays_the_kill_bonus() -> void:
	var meta := _fresh()
	assert_eq(meta.run_payout(100, 1.5, 1, true, false), 550, "150 + 250 + 150")
	assert_eq(meta.run_payout(100, 1.5, 0, false, false), 150, "kills only")

func test_buying_deducts_the_cost_and_raises_the_level() -> void:
	var meta := _fresh()
	meta.gold = 1000
	var price := meta.cost("Damage")
	assert_eq(price, 130, "offence tier base")
	assert_true(meta.buy("Damage"), "bought")
	assert_eq(meta.level("Damage"), 1, "one level")
	assert_eq(meta.gold, 1000 - 130, "paid exactly")
	assert_eq(meta.cost("Damage"), 195, "130 x 1.5 is exactly 195")
	assert_true(meta.buy("Damage"), "the second level")
	assert_eq(meta.gold, 870 - 195, "paid the second price")

func test_a_maxed_stat_cannot_be_bought() -> void:
	var meta := _fresh()
	meta.gold = 1000000
	for i in MetaProgress.MAX_LEVEL:
		assert_true(meta.buy("Max HP"), "level %d" % i)
	assert_eq(meta.level("Max HP"), 10, "capped")
	assert_true(not meta.buy("Max HP"), "refused at the cap")
	assert_eq(meta.level("Max HP"), 10, "still ten")

func test_a_corrupt_or_missing_file_loads_a_fresh_profile() -> void:
	var meta := _fresh()
	assert_eq(meta.gold, 0, "fresh gold")
	assert_eq(meta.level("Damage"), 0, "fresh levels")
	meta.gold = 500
	meta.levels["Luck"] = 3
	assert_true(meta.save_to(PATH), "saved")
	var reloaded := MetaProgress.new()
	assert_true(reloaded.load_from(PATH), "loaded")
	assert_eq(reloaded.gold, 500, "gold survived")
	assert_eq(reloaded.level("Luck"), 3, "levels survived")
	var broken := FileAccess.open(PATH, FileAccess.WRITE)
	broken.store_string("{ this is not json")
	broken.close()
	var recovered := MetaProgress.new()
	assert_true(not recovered.load_from(PATH), "reports the failure")
	assert_eq(recovered.gold, 0, "fresh gold, no crash")
	assert_eq(recovered.level("Luck"), 0, "fresh levels")
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

func test_survival_gold_caps_at_fifteen_minutes_and_bounty_only_scales_kills() -> void:
	var meta := _fresh()
	assert_eq(meta.run_payout(5, 1.5, 0, false, false, 9.0), 9, "floor after combining 7.5 kill and 1.5 survival Gold")
	assert_eq(meta.run_payout(0, 2.0, 0, false, false, 1200.0), 150, "no more survival Gold after 15:00")

func test_starter_heroes_are_available_and_unlocks_persist() -> void:
	var meta := _fresh()
	var roster := ClassRegistry.load_all(ClassRegistry.ROSTER_PATH)
	var starters: Array[String] = []
	for id in roster:
		if meta.hero_unlocked(id):
			starters.append(id)
	assert_eq(starters, ["wizard", "cleric", "knight", "ranger", "bard"], "only the starter classes")
	meta.gold = 499
	assert_true(not meta.buy_hero("assassin"), "insufficient Gold")
	meta.gold = 999
	assert_true(not meta.buy_hero("wizard"), "starters are already available")
	assert_true(not meta.buy_hero("invalid"), "unknown class cannot take Gold")
	assert_true(meta.buy_hero("assassin"), "buy a locked hero")
	assert_eq(meta.gold, 499, "costs 500 Gold")
	assert_true(not meta.buy_hero("assassin"), "cannot buy the same hero twice")
	assert_true(meta.save_to(PATH), "persist unlock")
	var reopened := MetaProgress.new()
	assert_true(reopened.load_from(PATH), "read saved profile")
	assert_true(reopened.hero_unlocked("assassin"), "unlocked after reload")
	assert_true(not reopened.hero_unlocked("warlock"), "other heroes still locked")
	assert_eq(reopened.gold, 499, "Gold and unlock are kept together")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

func test_arena_victories_unlock_exactly_the_next_map_and_survive_reload() -> void:
	var meta := _fresh()
	assert_true(meta.arena_unlocked(ArenaCatalog.Map.MEADOW), "starts in Briar Meadow")
	assert_true(not meta.arena_unlocked(ArenaCatalog.Map.FEN), "Moonfen starts locked")
	assert_true(not meta.clear_arena(ArenaCatalog.Map.FEN), "cannot skip the meadow")
	assert_true(meta.clear_arena(ArenaCatalog.Map.MEADOW), "first win")
	assert_true(meta.arena_unlocked(ArenaCatalog.Map.FEN), "Moonfen opens after the first win")
	assert_true(not meta.clear_arena(ArenaCatalog.Map.MEADOW), "repeat wins cannot advance the route")
	assert_true(not meta.arena_unlocked(ArenaCatalog.Map.CALDERA), "Caldera waits for Moonfen")
	assert_true(meta.clear_arena(ArenaCatalog.Map.FEN), "second win")
	assert_true(meta.save_to(PATH), "save route")
	var reopened := MetaProgress.new()
	assert_true(reopened.load_from(PATH), "load route")
	assert_true(reopened.arena_unlocked(ArenaCatalog.Map.CALDERA), "the third arena stays unlocked")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
