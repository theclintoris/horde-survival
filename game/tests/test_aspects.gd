extends TestCase

func test_every_aspect_has_a_label_and_a_step() -> void:
	for id in [Aspects.STRENGTH, Aspects.SPEED, Aspects.REACH, Aspects.MULTICAST, Aspects.SHIELD, Aspects.DURATION, Aspects.REDUCTION]:
		assert_true(Aspects.label(id) != "", "%s has a label" % id)
		assert_true(Aspects.per_rank(id) > 0.0, "%s has a step" % id)

func test_the_shared_three_are_not_multicast() -> void:
	assert_eq(Aspects.SHARED.size(), 3, "three shared aspects")
	assert_true(not Aspects.SHARED.has(Aspects.MULTICAST), "multicast is not shared")

func test_an_unknown_aspect_is_rejected() -> void:
	assert_eq(Aspects.is_known("wobble"), false, "unknown id")
	assert_eq(Aspects.per_rank("wobble"), 0.0, "no step for an unknown id")

func test_a_row_without_aspects_gets_the_shared_three() -> void:
	var row := {"id": "mace", "emitter": "weapon", "base": 9.0, "cooldown": 1.1, "radius": 2.6}
	var list := Aspects.list_for(row)
	assert_eq(list, Aspects.SHARED, "fallback to the shared three")

func test_a_row_may_only_list_what_it_can_express() -> void:
	var heal_only := {"id": "mend", "emitter": "nova", "base_heal": 30.0, "cooldown": 8.0, "radius": 3.0}
	assert_true(Aspects.expressible(Aspects.STRENGTH, heal_only), "a heal can be strengthened")
	var blessing := {"id": "zeal", "emitter": "blessing", "cooldown": 12.0}
	assert_true(not Aspects.expressible(Aspects.STRENGTH, blessing), "a blessing has no base")
	assert_true(not Aspects.expressible(Aspects.MULTICAST, blessing), "a blessing never repeats")
	var barrier := {"id": "warding_light", "emitter": "barrier", "shield": 40.0, "cooldown": 16.0}
	assert_true(not Aspects.expressible(Aspects.MULTICAST, barrier), "a barrier has nothing to repeat")
	assert_true(Aspects.expressible(Aspects.SHIELD, barrier), "a barrier can thicken")

func test_the_projector_carries_the_authored_list() -> void:
	var def := ClassKit.definition_for("cleric", "mace")
	assert_true(def.aspects.size() > 0, "the row's aspects reach the def")
