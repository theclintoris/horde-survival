extends TestCase
class_name TestRunWiring

func test_the_timeline_covers_every_scripted_moment() -> void:
	var events := Timeline.load_events("res://run/timeline.json")
	var ats := []
	for event in events:
		ats.append(int(event["at"]))
	assert_eq(ats, [180, 300, 360, 540, 600, 720, 900], "four scrolls, two minibosses, the boss")
	var kinds := []
	for event in events:
		kinds.append(str(event["kind"]))
	assert_eq(kinds, ["scroll", "miniboss", "scroll", "scroll", "miniboss", "scroll", "boss"], "kinds in order")

func test_a_scroll_lands_in_the_run_modifiers() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	assert_eq(main.scrolls.size(), 0, "no scrolls yet")
	main.apply_scroll({"id": "cinder_trail", "entries": [{"kind": "damage_mult", "value": 1.25}]})
	assert_almost_eq(main.mods.mult("damage_mult"), 1.25, 0.001, "the scroll is live")
	assert_eq(main.scrolls.size(), 1, "and recorded")
	assert_almost_eq(main.mods.mult("damage_mult"), 1.25, 0.001, "applying again is the caller's job, not a stack")
	main.free()

func test_finishing_banks_the_gold_it_earned() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	var f := FileAccess.open(main.profile_path, FileAccess.WRITE)
	if f != null:
		f.close()
	main.start_run("wizard")
	main._kills = 10
	main._minibosses = 1
	main._boss_spawned = true
	var banked := main.bank_gold()
	assert_eq(banked, 410, "10 kills x bounty 1 + 250 + 150")
	assert_eq(main.meta.gold, 410, "and it is recorded on the profile")
	main.free()

func test_the_mace_swing_hits_without_a_projectile() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("cleric")
	var foe := Enemy.new()
	foe.position = Vector3(0.0, 0.0, -1.5)
	main.spawner.add_child(foe)
	var before := foe.health
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -1.5), 12.0)
	assert_almost_eq(foe.health, before - 12.0, 0.001, "the mace lands")
	var projectiles := 0
	for child in main.get_children():
		if child is Projectile:
			projectiles += 1
	assert_eq(projectiles, 0, "a weapon never spawns a projectile")
	main.free()

func test_zeal_blesses_until_its_duration_runs_out() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("cleric")
	main.kit_row = ClassKit.row("cleric", "zeal")
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 1.0)
	assert_true(main.blessing.has("zeal"), "zeal is live")
	assert_almost_eq(main.blessing.mods().mult("damage_mult"), 1.30, 0.001, "a +30% blessing is 1.30, not 0.30")
	main.blessing.tick(6.1)
	assert_true(not main.blessing.has("zeal"), "and it expires")
	main.free()
