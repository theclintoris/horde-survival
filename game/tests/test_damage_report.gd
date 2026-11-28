extends TestCase

func _foe(at: Vector3, health := 100.0) -> Enemy:
	var foe := Enemy.new()
	foe.max_health = health
	foe.health = health
	foe.position = at
	return foe

func _collector(calls: Array) -> Callable:
	return func(at: Vector3, amount: float, crit: bool) -> void:
		calls.append({"at": at, "amount": amount, "crit": crit})

func test_a_hit_reports_the_number_and_where_it_landed() -> void:
	var foe := _foe(Vector3(3.0, 0.0, 4.0))
	var calls := []
	CombatWiring.resolve_hit(foe, 10.0, "", "hit", false, _collector(calls))
	assert_eq(calls.size(), 1, "one number per hit")
	assert_almost_eq(calls[0]["amount"], 10.0, 0.001, "the damage applied")
	assert_eq(calls[0]["at"], Vector3(3.0, 0.0, 4.0), "over the target")
	assert_eq(calls[0]["crit"], false, "a plain hit")
	foe.free()

func test_a_crit_travels_with_its_number() -> void:
	var foe := _foe(Vector3.ZERO)
	var calls := []
	CombatWiring.resolve_hit(foe, 40.0, "", "hit", true, _collector(calls))
	assert_eq(calls.size(), 1, "one number")
	assert_eq(calls[0]["crit"], true, "reported as a crit")
	foe.free()

func test_a_dead_target_reports_nothing() -> void:
	var foe := _foe(Vector3.ZERO, 0.0)
	var calls := []
	CombatWiring.resolve_hit(foe, 10.0, "", "hit", false, _collector(calls))
	assert_eq(calls.size(), 0, "no number on a corpse")
	foe.free()

func test_a_hit_with_no_reporter_still_damages() -> void:
	var foe := _foe(Vector3.ZERO)
	CombatWiring.resolve_hit(foe, 10.0, "", "hit")
	assert_almost_eq(foe.health, 90.0, 0.001, "the hit lands without a view")
	foe.free()

## A nova's number has to be the value after the damage modifier, because that is
## what the enemy actually lost.
func test_area_damage_reports_after_the_modifier() -> void:
	var foe := _foe(Vector3.ZERO)
	var mods := RunModifiers.new()
	mods.add_entry("damage_mult", 1.5)
	var calls := []
	CombatWiring.resolve_area(foe, 10.0, "", "hit", mods, false, _collector(calls))
	assert_eq(calls.size(), 1, "one number")
	assert_almost_eq(calls[0]["amount"], 15.0, 0.001, "10 x 1.5")
	foe.free()

func test_a_weapon_hit_carries_the_casts_crit() -> void:
	var def := AbilityDef.new()
	def.area = 3.0
	def.arc_degrees = 360.0
	var ability: Ability = track(Ability.new())
	ability.definition = def
	ability.last_damage = 10.0
	ability.last_crit = true
	var foe := _foe(Vector3(1.0, 0.0, 0.0))
	var calls := []
	var hit := CombatWiring.resolve_weapon(ability, [foe], null, Vector3.ZERO,
			Vector3.RIGHT, _collector(calls))
	assert_eq(hit.size(), 1, "the arc caught it")
	assert_eq(calls.size(), 1, "one number")
	assert_eq(calls[0]["crit"], true, "the cast's crit")
	foe.free()
	ability.free()
