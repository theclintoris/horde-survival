extends TestCase

func _ability(emitter: String, cadence: float, duration := 0.0) -> Ability:
	var def := AbilityDef.new()
	def.emitter = emitter
	def.cadence = cadence
	def.duration = duration
	def.base_1 = 10.0
	var ability := Ability.new()
	ability.definition = def
	return ability

func test_an_empty_context_keeps_the_old_behaviour() -> void:
	var ability := _ability("projectile", 1.0)
	ability.tick(0.1, [])
	assert_eq(ability.casts, 0, "no enemy, no cast")
	ability.free()

func test_a_heal_casts_with_no_enemy_present() -> void:
	var ability := _ability("nova", 8.0)
	ability.definition.base_heal = 30.0
	var fired := []
	ability.cast_fired.connect(func(o, t, d): fired.append([o, t, d]))
	ability.tick(0.1, [], {"missing_hp": 40.0, "landing_heal": 15.0})
	assert_eq(ability.casts, 1, "the heal fired")
	assert_eq(fired.size(), 1, "and emitted")
	assert_almost_eq(fired[0][2], 0.0, 0.001, "a heal carries no damage payload")
	ability.free()

func test_a_heal_holds_while_the_gap_is_too_small() -> void:
	var ability := _ability("nova", 8.0)
	ability.definition.base_heal = 30.0
	ability.tick(0.1, [], {"missing_hp": 5.0, "landing_heal": 15.0})
	assert_eq(ability.casts, 0, "not yet")
	ability.free()

func test_a_barrier_casts_without_an_enemy() -> void:
	var ability := _ability("barrier", 16.0, 8.0)
	ability.tick(0.1, [])
	assert_eq(ability.casts, 1, "barriers are self-cast")
	ability.free()

func test_a_zero_cooldown_aura_rearms_after_its_duration() -> void:
	var ability := _ability("aura", 0.0, 8.0)
	ability.tick(0.1, [])
	assert_eq(ability.casts, 1, "first pulse")
	ability.tick(0.1, [])
	assert_eq(ability.casts, 1, "does not re-fire every frame")
	for i in 80:
		ability.tick(0.1, [])
	assert_eq(ability.casts, 2, "re-arms when the aura would have expired")
	ability.free()

func test_a_heal_only_nova_does_not_wound_an_enemy_in_range() -> void:
	# The DPS term belongs to weapons. A heal row that has an enemy inside its
	# detection range must still carry no damage payload, or Mend becomes a
	# 3 m nova every time it heals.
	var ability := _ability("nova", 8.0)
	ability.definition.base_1 = 0.0
	ability.definition.base_heal = 30.0
	ability.character_dps = 5.0
	var foe := Enemy.new()
	foe.position = Vector3(2.0, 0.0, 0.0)
	ability.cast_fired.connect(func(_origin, _target, damage):
		CombatWiring.resolve_hit(foe, damage, "", "hit"))
	ability.tick(0.1, [foe], {"missing_hp": 40.0, "landing_heal": 15.0})
	assert_eq(ability.casts, 1, "the heal fired")
	assert_almost_eq(ability.last_damage, 0.0, 0.001, "a heal carries no damage payload")
	assert_almost_eq(foe.health, foe.max_health, 0.001, "the enemy in range is unharmed")
	foe.free()
	ability.free()

func test_absolution_deals_exactly_its_base_to_a_surviving_guard() -> void:
	# A nova resolves its own `base`, never the character DPS. A guard (53 HP)
	# outlives the real 30, while the inflated DPS term would one-shot it.
	var main := Main.new()
	main.profile_path = "user://test_meta_ability_context.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main.build.abilities[0]["ability_id"] = "absolution"
	main._sync_abilities()
	main.abilities[0].character_dps = 5.0
	main.abilities[0].crit_chance = 0.0
	var foe := Enemy.new()
	foe.configure(Enemy.Archetype.BRIAR_GUARD)
	foe.max_health = foe.base_health
	foe.health = foe.max_health
	foe.position = Vector3(2.0, 0.0, 0.0)
	main.spawner.add_child(foe)
	var before := foe.health
	main.tick(0.1)
	assert_almost_eq(before - foe.health, 30.0, 0.001, "a nova deals its base, not the DPS term")
	assert_true(foe.health > 0.0, "the guard survives the burst")
	main.free()
