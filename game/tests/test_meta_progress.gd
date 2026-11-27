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
