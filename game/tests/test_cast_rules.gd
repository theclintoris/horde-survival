extends TestCase

func _def(emitter: String, heal := 0.0) -> AbilityDef:
	var def := AbilityDef.new()
	def.emitter = emitter
	def.base_heal = heal
	return def

func _ctx(enemy := false, missing := 0.0, landing := 0.0) -> Dictionary:
	return {"enemy_in_range": enemy, "missing_hp": missing, "landing_heal": landing}

func test_a_cooling_ability_never_fires() -> void:
	assert_true(not CastRules.wants(_def("projectile"), false, _ctx(true, 100.0, 10.0)), "cooldown gates everything")

func test_a_projectile_needs_an_enemy() -> void:
	assert_true(not CastRules.wants(_def("projectile"), true, _ctx(false, 100.0, 10.0)), "no enemy, no bolt")
	assert_true(CastRules.wants(_def("projectile"), true, _ctx(true, 0.0, 0.0)), "an enemy is enough")

func test_a_heal_fires_exactly_when_it_would_land_in_full() -> void:
	var mend := _def("nova", 30.0)
	assert_true(not CastRules.wants(mend, true, _ctx(false, 14.0, 15.0)), "below the landing amount, hold")
	assert_true(CastRules.wants(mend, true, _ctx(false, 15.0, 15.0)), "exactly enough, fire")
	assert_true(CastRules.wants(mend, true, _ctx(false, 40.0, 15.0)), "more than enough, fire")

func test_a_heal_never_fires_at_full_health() -> void:
	assert_true(not CastRules.wants(_def("nova", 30.0), true, _ctx(false, 0.0, 0.0)), "0 missing is not a reason to heal")

func test_a_null_def_never_fires() -> void:
	var nothing: AbilityDef = null
	assert_eq(CastRules.wants(nothing, true, _ctx()), false, "no def, no cast")

func test_persistent_emitters_fire_on_cooldown_alone() -> void:
	for emitter in ["aura", "barrier", "placed_rune"]:
		assert_true(CastRules.wants(_def(emitter), true, _ctx(false, 0.0, 0.0)), emitter + " ignores HP and enemies")
	assert_true(not CastRules.wants(_def("aura"), false, _ctx()), "cooldown outranks persistence")

func test_a_healing_aura_is_persistent_not_targeted() -> void:
	var hymn := _def("aura", 4.0)
	assert_true(CastRules.wants(hymn, true, _ctx(false, 0.0, 0.0)), "the aura branch wins over the heal branch")
