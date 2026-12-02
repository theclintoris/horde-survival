extends TestCase

func _band() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_bard_profile.json"
	main.start_run("bard")
	main.spawn_guest_body(2, "wizard")
	return main

func _song(main: Main, id: String) -> Ability:
	var song := Ability.new()
	song.definition = ClassKit.definition_for("bard", id)
	main.add_child(song)
	return song

func _perform(main: Main, id: String) -> void:
	main.resolve_cast_for(main.party.member(1), _song(main, id), main.player.position, Vector3.ZERO, 0.0)

func test_bard_starts_unlocked_with_ten_non_damaging_abilities() -> void:
	var meta := MetaProgress.new()
	assert_true(meta.hero_unlocked("bard"), "unlocked for new profiles")
	var main := _band()
	assert_eq(main.ability.definition.id, "pied_piper", "Pied Piper is the opener")
	assert_eq(main.player.body_model, ActorVisual.Model.BARD, "own animated body")
	var kit := ClassKit.rows_for("bard")
	assert_eq(kit.size(), 10, "one charm and nine songs")
	for row in kit:
		var def := ClassKit.definition_for("bard", row["id"])
		assert_eq(def.base_1, 0.0, "no damaging spell")
		assert_true(def.event_kinds.is_empty(), "no attack imbues")
	main.free()

func test_piper_uses_exact_cooldown_and_charms_nearby_enemies_in_order() -> void:
	var main := _band()
	var close := Enemy.new()
	var far := Enemy.new()
	var outside := Enemy.new()
	close.position = Vector3(2.0, 0.0, 0.0)
	far.position = Vector3(4.0, 0.0, 0.0)
	outside.position = Vector3(9.0, 0.0, 0.0)
	for enemy in [far, close, outside]:
		main.spawner.add_child(enemy)
	main.ability.cast_speed_multiplier = 2.0
	main.ability.origin = main.player.position
	var aim := main._bard_cast_target(main.party.member(1), main.ability)
	main.ability.tick(0.1, [], {"support_target": aim})
	assert_eq(main.ability._cooldown, 15.0, "unmodified fifteen-second cooldown")
	assert_eq(close.piper_leader, main.player, "nearest follows the Bard")
	assert_eq(far.piper_leader, close, "second follows the first")
	assert_true(not outside.is_piped(), "outside range remains hostile")
	assert_eq(close.health, Enemy.BASE_HEALTH, "charm does not damage")
	assert_true(close.statuses.has("charmed"), "visible charm debuff")
	main.bard_music.tick(4.9, main.party)
	assert_true(far.is_piped(), "train still follows just before five seconds")
	main.bard_music.tick(0.1, main.party)
	assert_true(not far.is_piped() and not close.is_piped(), "released after five seconds")
	assert_true(not close.statuses.has("charmed"), "badge clears on release")
	main.free()

func test_songs_apply_to_teammates_and_expire() -> void:
	var main := _band()
	var caster := main.party.member(1)
	var ally := main.party.member(2)
	ally.wizard.position = main.player.position + Vector3.RIGHT
	var old_damage: float = ally.abilities[0].damage_bonus
	var old_armour := ally.wizard.armour
	_perform(main, "battle_ballad")
	_perform(main, "quickstep_reel")
	_perform(main, "iron_chorus")
	_perform(main, "falcon_fanfare")
	_perform(main, "grand_crescendo")
	assert_almost_eq(ally.abilities[0].damage_bonus, old_damage + 0.25, 0.001, "teammate attack is stronger")
	assert_almost_eq(caster.abilities[0].damage_bonus, 0.0, 0.001, "the singer is not a recipient")
	assert_almost_eq(ally.abilities[0].cast_speed_multiplier, 1.30, 0.001, "Wizard's base plus 25 points")
	assert_almost_eq(ally.abilities[0].crit_chance, 0.17, 0.001, "crit chance")
	assert_almost_eq(ally.abilities[0].crit_damage, 0.35, 0.001, "critical damage")
	assert_almost_eq(ally.wizard.armour, old_armour + 12, 0.001, "armour")
	for expired in main.bard_music.tick(8.0, main.party):
		main._sync_build_stats_for(expired)
	assert_almost_eq(ally.abilities[0].damage_bonus, old_damage, 0.001, "damage returns to normal")
	assert_almost_eq(ally.wizard.armour, old_armour, 0.001, "armour returns to normal")
	main.free()

func test_support_songs_shield_cleanse_and_credit_actual_healing() -> void:
	var main := _band()
	var ally := main.party.member(2)
	ally.wizard.position = main.player.position + Vector3.RIGHT * 10.0
	var original := ally.wizard.health
	ally.wizard.health -= 40.0
	_perform(main, "mending_melody")
	assert_eq(ally.wizard.health, original - 40.0, "heals only in range")
	ally.wizard.position = main.player.position + Vector3.RIGHT
	ally.wizard.apply_status("poison")
	_perform(main, "cleansing_canticle")
	assert_true(ally.wizard.statuses.is_empty(), "cleanse landed")
	assert_almost_eq(ally.wizard.damage_scale, 0.80, 0.001, "damage mitigation landed")
	_perform(main, "warding_refrain")
	assert_eq(ally.wizard.shield, 32.0, "shield landed")
	_perform(main, "mending_melody")
	_perform(main, "renewal_nocturne")
	main.bard_music.tick(2.0, main.party)
	assert_almost_eq(ally.wizard.health, original - 6.0, 0.001, "26 instant and 8 regeneration")
	assert_almost_eq(main.run_score.row_for(1)[&"healing_given"], 34.0, 0.001, "healing credited to Bard")
	main.free()
