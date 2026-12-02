extends TestCase

## The meta shop used to be numbers with no path into a run: nothing read
## `MetaProgress.levels` when a run started. These tests pin the two halves of
## the seam - the per-level bonus table, and the run seeding its stats from the
## profile - plus the Pickup Range tier so the row is actually buyable.

func test_pickup_range_is_a_utility_stat_worth_sixty_gold() -> void:
	var meta := MetaProgress.new()
	assert_eq(meta.cost("Pickup Range"), 60, "tier A utility base")
	meta.gold = 500
	assert_true(meta.buy("Pickup Range"), "it can be bought with gems in the world")
	assert_eq(meta.level("Pickup Range"), 1, "one level")
	assert_eq(meta.cost("Pickup Range"), 90, "the next level costs half again")

func test_every_purchasable_stat_has_a_per_level_bonus() -> void:
	var meta := MetaProgress.new()
	meta.levels = {"Damage": 2, "Pickup Range": 10, "Armour": 3, "Regen": 2}
	assert_almost_eq(meta.bonus("Damage"), 10.0, 0.001, "damage is five a level")
	assert_almost_eq(meta.bonus("Pickup Range"), 60.0, 0.001, "pickup range is six a level")
	assert_almost_eq(meta.bonus("Armour"), 6.0, 0.001, "armour is two a level")
	assert_almost_eq(meta.bonus("Regen"), 1.0, 0.001, "regen is half a point a level")
	assert_almost_eq(meta.bonus("Not A Stat"), 0.0, 0.001, "an unknown stat is worth nothing")

func test_a_run_starts_with_the_purchased_stats_already_applied() -> void:
	var path := "user://test_meta_seed.json"
	var meta := MetaProgress.new()
	meta.levels = {"Pickup Range": 2, "Max HP": 1, "Armour": 3}
	assert_true(meta.save_to(path), "profile written")
	var main := Main.new()
	main.profile_path = path
	main.start_run("wizard")
	assert_almost_eq(main.build.stat_total("Pickup Range"), 12.0, 0.001, "two levels are twelve percent")
	assert_almost_eq(main.build.stat_total("Max HP"), 6.0, 0.001, "one level is six percent")
	assert_almost_eq(main.player.armour, 6.0, 0.001, "profile armour reaches the wizard body")
	# 2.2 m base widened by twelve percent.
	assert_almost_eq(main.pickup_radius(), 2.2 * 1.12, 0.001, "the radius grows with the stat")
	main.free()
	var cleric := Main.new()
	cleric.profile_path = path
	cleric.start_run("cleric")
	assert_almost_eq(cleric.player.armour, 7.0, 0.001, "class and profile armour add")
	cleric.free()
	var assassin := Main.new()
	assassin.profile_path = path
	assassin.start_run("assassin")
	assert_almost_eq(assassin.player.armour, 0.0, 0.001, "assassin cannot use shop armour")
	assassin.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
