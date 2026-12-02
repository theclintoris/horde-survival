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
	main.clock.time = 120.0
	main._minibosses = 1
	main._boss_spawned = true
	var banked := main.bank_gold()
	assert_eq(banked, 430, "20 survival + 10 kills + 250 + 150")
	assert_eq(main.bank_gold(), 430, "the same reward is returned on retry")
	var reloaded := MetaProgress.new()
	assert_true(reloaded.load_from(main.profile_path), "the reward is saved")
	assert_eq(reloaded.gold, 430, "the reward is banked once")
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
	assert_almost_eq(main.run_score.row_for(1)["abilities"]["mace"], 12.0, 0.001, "the mace credits its caster and weapon")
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

func test_duration_ranks_stretch_a_blessing() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("cleric")
	var who: Ability = track(Ability.new())
	who.definition = ClassKit.definition_for("cleric", "zeal")
	who.ranks = {Aspects.DURATION: 2}
	var member: PartyMember = main.party.members[0]
	main.resolve_cast_for(member, who, Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 1.0)
	assert_true(main.blessing.has("zeal"), "zeal is live")
	assert_almost_eq(main.blessing.remaining("zeal"), 7.2, 0.001, "6.0 s x 1.2, not the row's 6.0")
	main.free()
	who.free()

func test_the_wizard_kit_lists_ten_abilities() -> void:
	var rows := ClassKit.rows_for("wizard")
	assert_eq(rows.size(), 10, "the wizard has ten")
	assert_eq(str(rows[0]["id"]), "arcane_bolt", "the opener leads")

func test_a_blessing_reaches_the_ability_modifiers() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("cleric")
	main.kit_row = ClassKit.row("cleric", "zeal")
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 1.0)
	assert_almost_eq(main.effective_mods().mult("cast_speed_mult"), 1.15, 0.001, "zeal speeds the cast")
	main.free()

func test_a_scroll_event_offers_three_and_the_pick_lands() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	main.handle_event({"at": 180.0, "kind": "scroll", "payload": {"tier": 1}})
	assert_eq(main._offers.size(), 0, "the screen does not open by itself")
	assert_eq(main.scroll_pickups.size(), 1, "a scroll lies in the meadow")
	var pickup: ScrollPickup = main.scroll_pickups[0]
	var reach := Torus.wrap_point(pickup.position - main.player.position).length()
	assert_true(reach >= Main.SCROLL_DROP_MIN - 0.001, "dropped outside the fight")
	assert_true(reach <= Main.SCROLL_DROP_MAX + 0.001, "and inside a walk")
	main.player.position = pickup.position
	main.tick(0.05)
	assert_eq(main._offers.size(), 3, "walking onto it opens three to choose from")
	var chosen: Dictionary = main._offers[0]
	assert_true(main.pick_scroll(0), "the pick lands")
	assert_eq(main.scrolls.size(), 1, "and is recorded")
	assert_true(main.mods.has(str(chosen["id"])), "the chosen scroll is live")
	assert_eq(main._offers.size(), 0, "the offer closes")
	main.free()

func test_the_miniboss_event_summons_a_counted_boss() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	main.handle_event({"at": 300.0, "kind": "miniboss", "payload": {"tier": 2}})
	assert_true(main._boss is Enemy, "a miniboss stands")
	assert_true(main._boss.is_boss, "and is a boss")
	main._boss.take_damage(99999.0)
	assert_eq(main._minibosses, 1, "its death is counted")
	main.free()

func test_the_clock_does_not_end_the_run_while_the_boss_lives() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	main.handle_event({"at": 900.0, "kind": "boss", "payload": {}})
	main.clock.time = 899.95
	main.tick(0.1)
	assert_true(not main._finished, "the boss owns the ending")
	main.free()

func test_killing_the_boss_wins_the_run() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	main.handle_event({"at": 900.0, "kind": "boss", "payload": {}})
	main._boss.take_damage(999999.0)
	assert_true(main._finished, "the boss dies and the run ends")
	main.free()

func test_a_miniboss_leaves_the_better_scroll_where_it_fell() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_run_wiring.json"
	main.start_run("wizard")
	main.handle_event({"at": 300.0, "kind": "miniboss", "payload": {"tier": 2}})
	var where: Vector3 = main._boss.position
	main._boss.take_damage(99999.0)
	assert_eq(main.scroll_pickups.size(), 1, "a scroll is left behind")
	assert_eq(main.scroll_pickups[0].tier, 2, "and it is the better tier")
	assert_almost_eq(main.scroll_pickups[0].position.distance_to(where), 0.0, 0.001, "on the corpse")
	main.free()
