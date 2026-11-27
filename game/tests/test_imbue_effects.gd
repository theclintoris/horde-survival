extends TestCase

func test_fire_marks_a_burn() -> void:
	assert_eq(ImbueEffects.statuses("Fire", "hit"), ["burn"], "burn")

func test_ice_and_acid_and_poison_mark_statuses() -> void:
	assert_eq(ImbueEffects.statuses("Ice", "hit"), ["chilled"], "chilled")
	assert_eq(ImbueEffects.statuses("Acid", "hit"), ["corroded"], "corroded")
	assert_eq(ImbueEffects.statuses("Poison", "hit"), ["poison"], "poison")

func test_light_doubles_down_on_undead() -> void:
	assert_almost_eq(ImbueEffects.damage_multiplier("Light", "hit", "undead"), 1.5, 0.001, "undead")
	assert_almost_eq(ImbueEffects.damage_multiplier("Light", "hit", "construct"), 1.0, 0.001, "construct")
	assert_eq(ImbueEffects.statuses("Fire", "heal"), [], "no fire heal")
	assert_almost_eq(ImbueEffects.damage_multiplier("Light", "heal", "undead"), 1.0, 0.001, "bonus is hit-only")

func test_dot_ticks_damage_the_enemy() -> void:
	var at := Enemy.new()
	at.max_health = 100.0
	at.health = 100.0
	at.apply_status("burn", 3.0, 10.0)
	at.tick_statuses(1.0)
	assert_almost_eq(at.health, 90.0, 0.001, "burn ticked")
	at.tick_statuses(3.0)
	assert_almost_eq(at.health, 70.0, 0.001, "only the 2 s it had left")
	at.free()
