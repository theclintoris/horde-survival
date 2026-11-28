extends TestCase

func _aura(duration: float) -> Ability:
	var def := AbilityDef.new()
	def.emitter = "aura"
	def.cadence = 0.0
	def.duration = duration
	def.base_heal = 1.0
	var ability: Ability = track(Ability.new())
	ability.definition = def
	return ability

func test_a_fresh_spell_reads_as_ready() -> void:
	var ability := _aura(4.0)
	assert_almost_eq(ability.cooldown_fraction(), 1.0, 0.001, "nothing spent yet")
	ability.free()

func test_a_cast_drops_the_meter_to_empty() -> void:
	var ability := _aura(4.0)
	ability.tick(0.1, [])
	assert_eq(ability.casts, 1, "the aura fired")
	assert_almost_eq(ability.cooldown_fraction(), 0.0, 0.001, "a fresh cast has nothing left")
	ability.free()

func test_the_meter_refills_as_the_cooldown_burns() -> void:
	# A 4 s aura re-arms for its duration, so half of it has burnt at 2 s.
	var ability := _aura(4.0)
	ability.tick(0.1, [])
	for i in 20:
		ability.tick(0.1, [])
	assert_almost_eq(ability.cooldown_fraction(), 0.5, 0.06, "two of four seconds spent")
	for i in 19:
		ability.tick(0.1, [])
	assert_true(ability.cooldown_fraction() > 0.9, "almost ready again")
	ability.free()

func test_the_meter_resets_when_the_spell_rearms() -> void:
	var ability := _aura(4.0)
	ability.tick(0.1, [])
	for i in 40:
		ability.tick(0.1, [])
	assert_eq(ability.casts, 2, "the aura came back up")
	assert_almost_eq(ability.cooldown_fraction(), 0.0, 0.001, "and spent itself again")
	ability.free()
