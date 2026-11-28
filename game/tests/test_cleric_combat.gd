extends TestCase

func _enemy(at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	return foe

func _mace() -> Ability:
	var def := AbilityDef.new()
	def.emitter = "weapon"
	def.base_1 = 9.0
	def.area = 2.6
	def.arc_degrees = 110.0
	var ability: Ability = track(Ability.new())
	ability.definition = def
	ability.last_damage = 20.0
	return ability

func test_the_swing_hits_only_what_is_in_front() -> void:
	var ability := _mace()
	var front := _enemy(Vector3(0.0, 0.0, -2.0))
	var left := _enemy(Vector3(-1.5, 0.0, -1.5))
	var right := _enemy(Vector3(1.5, 0.0, -1.5))
	var behind := _enemy(Vector3(0.0, 0.0, 2.0))
	var hit: Array = CombatWiring.resolve_weapon(ability, [front, left, right, behind],
		RunModifiers.new(), Vector3.ZERO, Vector3(0.0, 0.0, -1.0))
	assert_eq(hit.size(), 3, "three in the arc")
	assert_almost_eq(front.health, front.max_health - 20.0, 0.001, "full damage")
	assert_almost_eq(behind.health, behind.max_health, 0.001, "nothing behind")
	for foe in [front, left, right, behind]:
		foe.free()
	ability.free()

func test_zeal_raises_the_swing_damage() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("damage_mult", 1.30)
	var ability := _mace()
	var foe := _enemy(Vector3(0.0, 0.0, -2.0))
	CombatWiring.resolve_weapon(ability, [foe], mods, Vector3.ZERO, Vector3(0.0, 0.0, -1.0))
	assert_almost_eq(foe.health, foe.max_health - 26.0, 0.001, "20 x 1.30")
	foe.free()
	ability.free()

func test_the_blessing_expires() -> void:
	var blessing := Blessing.new()
	blessing.apply("zeal", 6.0, [{"kind": "damage_mult", "value": 1.30}])
	assert_almost_eq(blessing.mods().mult("damage_mult"), 1.30, 0.001, "active")
	blessing.tick(5.9)
	assert_almost_eq(blessing.mods().mult("damage_mult"), 1.30, 0.001, "still active")
	blessing.tick(0.2)
	assert_almost_eq(blessing.mods().mult("damage_mult"), 1.0, 0.001, "expired")
	assert_true(not blessing.has("zeal"), "forgotten")

func test_the_aura_heals_inside_and_not_outside() -> void:
	var aura := Aura.new()
	aura.configure(6.0, 1.0)
	var inside := Node3D.new()
	inside.position = Vector3(3.0, 0.0, 0.0)
	var outside := Node3D.new()
	outside.position = Vector3(7.0, 0.0, 0.0)
	var found: Array = aura.tick(1.0, Vector3.ZERO, [inside, outside])
	assert_eq(found.size(), 1, "one target inside")
	assert_true(found[0] == inside, "the one inside")
	assert_almost_eq(Healing.amount(4.0, 1.0, 60.0), 4.0, 0.001, "a hymn pulse")
	inside.free()
	outside.free()
