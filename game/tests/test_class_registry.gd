extends TestCase

func _rows() -> Dictionary:
	return ClassRegistry.load_all("res://classes/classes.json")

func get_class_row_for(id: String) -> Dictionary:
	return ClassRegistry.load_all("res://classes/classes.json")[id]

func test_both_launch_classes_load() -> void:
	var rows := _rows()
	assert_eq(rows.size(), 2, "wizard and cleric")
	for id in ["wizard", "cleric"]:
		assert_true(rows.has(id), id + " loads")
		var row: Dictionary = rows[id]
		for key in ["max_hp", "armour", "move_speed", "cast_speed", "class_damage", "crit_chance", "regen", "innates"]:
			assert_true(row.has(key), id + " has " + key)
		assert_eq((row["innates"] as Array).size(), 3, id + " has three innates")
		assert_eq(str(row["innates"][0]["kind"]), "party", "the first innate is party-wide")
		assert_eq(int(row["innates"][0]["slot"]), 1, "slot one")

func test_the_cleric_is_tougher_and_weaker() -> void:
	var rows := _rows()
	assert_almost_eq(float(rows["cleric"]["max_hp"]), 110.0, 0.001, "cleric health")
	assert_almost_eq(float(rows["cleric"]["class_damage"]), 80.0, 0.001, "cleric damage")
	assert_almost_eq(float(rows["wizard"]["max_hp"]), 90.0, 0.001, "wizard health")
	assert_almost_eq(float(rows["wizard"]["class_damage"]), 105.0, 0.001, "wizard damage")

func test_the_party_innate_scales_with_character_level() -> void:
	var wizard: Dictionary = get_class_row_for("wizard")
	assert_almost_eq(float(ClassRegistry.innate_bonus(wizard, 1)["value"]), 0.05, 0.001, "25% of 0.20 at level one")
	assert_almost_eq(float(ClassRegistry.innate_bonus(wizard, 20)["value"]), 0.20, 0.001, "full strength at twenty")
	assert_eq(str(ClassRegistry.innate_bonus(wizard, 20)["effect"]), "exp_gain_mult", "the effect travels")

func test_martyrs_grip_is_marked_deferred() -> void:
	var cleric: Dictionary = get_class_row_for("cleric")
	var deferred := 0
	for innate in cleric["innates"]:
		if bool(innate.get("deferred", false)):
			deferred += 1
			assert_eq(str(innate["id"]), "martyr_grip", "the revive innate waits")
	assert_eq(deferred, 1, "exactly one deferred")
	var wizard: Dictionary = get_class_row_for("wizard")
	for innate in wizard["innates"]:
		assert_eq(bool(innate.get("deferred", false)), false, "nothing deferred for the wizard")
