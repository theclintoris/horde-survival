extends TestCase

func _run() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_king_fight.json"
	main.start_run()
	return main

func test_the_meadow_final_event_starts_the_fourfold_king() -> void:
	var main := _run()
	main.handle_event({"at": 900.0, "kind": "boss", "payload": {}})
	var king := main._boss as HollowKing
	assert_true(king != null, "the timeline uses the boss encounter")
	if king != null:
		assert_eq(king.visual_model(), ActorVisual.Model.HOLLOW_KING)
		assert_almost_eq(king.visual_scale(), 4.0, 0.001)
		assert_eq(king.fight_phase(), 1)
		assert_true(king.max_health >= 2000.0, "has an encounter health pool")
	main.free()

func test_health_thresholds_change_the_live_attack_rotation() -> void:
	var main := _run()
	var king := main.summon_boss(main.boss_defs["boss"]) as HollowKing
	king.position = Vector3(0, 0, -3)
	var health := king.max_health
	var name := ["death_grasp", "hollow_crown", "soul_harvest"]
	for i in 3:
		king.health = health * [1.0, 0.66, 0.33][i]
		king.current_attack = ""
		king._cast_left = 0.0
		king._pursue(0.1, 0.0, 1.0)
		assert_eq(king.fight_phase(), i + 1, "threshold starts its next phase")
		assert_eq(king.current_attack, name[i], "uses the next signature")
		assert_true(not king.attack_warning().is_empty(), "windup has a fixed footprint")
	king.health += 40.0
	assert_eq(king.fight_phase(), 3, "healing across a threshold does not reverse a phase")
	main.free()

func test_harvest_checks_the_original_mark_and_heals_only_on_a_hit() -> void:
	var main := _run()
	var king := main.summon_boss(main.boss_defs["boss"]) as HollowKing
	var health := king.max_health * 0.25
	king.health = health
	king._start_attack("soul_harvest", main.player.position)
	var player_health := main.player.health
	main.player.position.x += 5.0
	king._advance_attack(1.30)
	assert_eq(main.player.health, player_health, "stepping off the mark works")
	assert_eq(king.health, health, "dodged harvest is no healing")
	king._start_attack("soul_harvest", main.player.position)
	king._advance_attack(1.30)
	assert_eq(main.player.health, player_health - 20.0, "standing in it takes damage")
	assert_true(king.health > health, "a hit adds health")
	main.free()

func test_crown_has_a_safe_centre_and_wave_caps_reinforcements() -> void:
	var main := _run()
	var king := main.summon_boss(main.boss_defs["boss"]) as HollowKing
	king.position = Vector3.ZERO
	main.player.position = Vector3(1.7, 0, 0)
	var before := main.player.health
	king._start_attack("hollow_crown", main.player.position)
	king._advance_attack(1.4)
	assert_eq(main.player.health, before, "inner circle is safe")
	main.player.position.x = 4.3
	king._start_attack("hollow_crown", main.player.position)
	king._advance_attack(1.4)
	assert_eq(main.player.health, before - 22.0, "ring hits")
	for i in 4:
		king._start_attack("summon_wave", main.player.position)
		king._advance_attack(1.2)
	assert_eq(main.spawner.get_child_count(), 9, "eight guards and the King")
	main.free()

func test_the_guest_gets_the_king_and_his_locked_warning() -> void:
	var host := _run()
	var king := host.summon_boss(host.boss_defs["boss"]) as HollowKing
	king._start_attack("death_grasp", host.player.position)
	var guest := Main.new()
	guest.remote = true
	guest.start_run()
	guest.guest = CoopGuest.new()
	guest.guest.attach(guest, null)
	var packet := CoopHost.new().state_for(host)
	guest.guest.on_bytes(CoopProtocol.encode(packet))
	var replica := guest.guest.king_body()
	assert_true(replica != null, "recognises the dedicated encounter")
	if replica != null:
		assert_eq(replica.visual_scale(), 4.0)
		assert_eq(replica.remote_attack_id, "death_grasp")
		assert_eq(replica.remote_warning, king.attack_warning(), "warning geometry travels")
	guest._sync_remote_boss()
	assert_eq(guest.hud.boss_name, "The Hollow King")
	host.free()
	guest.free()
