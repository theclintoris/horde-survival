extends TestCase

const PATH := "user://test_account_history.json"

func test_account_and_character_streaks_follow_their_own_runs() -> void:
	var history := AccountHistory.new()
	var score := {"kills": 5, &"damage_dealt": 100.5, &"healing_given": 9.0}
	history.record("wizard", true, 100.0, 5, 20, score)
	history.record("cleric", true, 120.0, 7, 30, {})
	history.record("cleric", false, 60.0, 3, 10, {})
	history.record("wizard", true, 200.0, 8, 50, score)
	var all := history.totals()
	assert_eq(all["runs"], 4, "four finished runs")
	assert_eq(all["wins"], 3, "three victories")
	assert_eq(all["level_ups"], 19, "starting level is excluded each run")
	assert_eq(all["highest_level"], 8, "best level")
	assert_eq(all["current_streak"], 1, "the loss reset the account streak")
	assert_eq(all["best_streak"], 2, "first two victories set the record")
	assert_eq(all["kills"], 10, "sum of personal kills")
	assert_eq(all["most_kills"], 5, "best single-run kill count")
	assert_eq(all["seconds_played"], 480.0, "total active time")
	assert_eq(all["longest_run"], 200.0, "longest active run")
	assert_eq(all["gold_earned"], 110, "lifetime Gold earned")
	assert_eq(all["damage_dealt"], 201.0, "lifetime personal damage")
	assert_eq(history.totals("wizard")["current_streak"], 2, "both Wizard runs were wins")
	assert_eq(history.totals("cleric")["current_streak"], 0, "Cleric lost their latest run")
	assert_eq(history.totals("cleric")["highest_level"], 7, "Cleric's record is separate")
	assert_eq(history.totals("ranger")["runs"], 0, "unplayed characters start at zero")

func test_finishing_and_purchasing_preserve_history_and_old_profiles() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string('{"gold": 150, "levels": {"Damage": 1}}')
	file.close()
	var main := Main.new()
	main.profile_path = PATH
	main.start_run("wizard")
	assert_eq(main.meta.history.totals()["runs"], 0, "old profile starts with empty history")
	main.clock.time = 120.0
	main.xp.level = 4
	main._kills = 2
	main.run_score.add_damage(1, "arcane_bolt", 40.0, true)
	main.run_score.add_damage(1, "arcane_bolt", 24.0, true)
	main._finish(false)
	main._finish(false)
	main.free()
	var profile := MetaProgress.new()
	assert_true(profile.load_from(PATH), "real finish persisted")
	assert_eq(profile.gold, 172, "run Gold and existing balance")
	assert_eq(profile.level("Damage"), 1, "previous upgrades preserved")
	assert_eq(profile.history.totals("wizard")["runs"], 1, "finishing twice records once")
	assert_true(not profile.arena_unlocked(ArenaCatalog.Map.FEN), "a loss leaves the next arena locked")
	assert_eq(profile.history.totals("wizard")["level_ups"], 3, "final level became three level-ups")
	assert_true(profile.buy("Reroll"), "spend some of the balance")
	assert_true(profile.save_to(PATH), "purchase saved")
	assert_true(profile.load_from(PATH), "reload the spend")
	assert_eq(profile.history.totals()["gold_earned"], 22, "spending does not change lifetime earnings")
	assert_eq(profile.history.totals()["kills"], 2, "personal kills round-trip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

func test_guest_history_uses_its_own_kills_and_the_host_final_level() -> void:
	var main := Main.new()
	main.profile_path = PATH
	main.remote = true
	main.start_run("cleric")
	var result := {
		"kind": "summary", "tick": 900.0, "elapsed": 946.2, "survived": true, "gold": 240, "kills": 21,
		"level": 11, "scores": {1: {"kills": 19, &"damage_dealt": 900.0}, 2: {"kills": 2, &"damage_dealt": 40.0, &"healing_given": 18.0}},
	}
	main._on_summary(result)
	main._on_summary(result)
	var row := main.meta.history.totals("cleric")
	assert_eq(row["runs"], 1, "repeated packet cannot count the run twice")
	assert_eq(row["kills"], 2, "team and host kills are excluded")
	assert_eq(row["highest_level"], 11, "uses the final level in the result packet")
	assert_eq(row["damage_dealt"], 40.0, "personal damage")
	assert_eq(row["healing_given"], 18.0, "personal healing")
	assert_eq(row["gold_earned"], 240, "full shared reward")
	assert_true(main.meta.arena_unlocked(ArenaCatalog.Map.FEN), "co-op victory unlocks the next arena")
	assert_almost_eq(row["longest_run"], 946.2, 0.001, "boss time counts")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
