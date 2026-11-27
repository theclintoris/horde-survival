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
