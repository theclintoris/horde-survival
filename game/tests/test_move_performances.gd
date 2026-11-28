extends TestCase

## Every caster performance is data: one archetype curve per spell id, sampled
## as part deltas. The ids come from the kits the run actually casts from, so a
## new ability cannot ship without a performance or a length.

const PARTS := ["arm_left", "arm_right", "body", "head", "root"]

func _spell_ids() -> Array[String]:
	var out: Array[String] = []
	for class_id in ["wizard", "cleric"]:
		for row in ClassKit.rows_for(class_id):
			out.append(str(row["id"]))
	return out

func test_every_planned_spell_has_a_performance() -> void:
	for id in _spell_ids():
		assert_true(MovePerformance.has(id), "%s performs" % id)

func test_every_archetype_has_a_sane_length() -> void:
	for archetype in MovePerformance.ARCHETYPES:
		assert_true(MovePerformance.LENGTHS.has(archetype),
				"%s has a length row" % archetype)
	for archetype in MovePerformance.LENGTHS:
		var length: float = MovePerformance.LENGTHS[archetype]
		assert_true(length >= 0.15 and length <= 0.7,
				"%s is a beat, not a cinematic" % archetype)

func test_every_spell_length_matches_its_archetype() -> void:
	for id in _spell_ids():
		var archetype := MovePerformance.archetype_for(id)
		assert_true(MovePerformance.LENGTHS.has(archetype),
				"%s maps to a known archetype" % id)
		if not MovePerformance.LENGTHS.has(archetype):
			continue
		var length := MovePerformance.length_for(id)
		assert_eq(length, float(MovePerformance.LENGTHS[archetype]),
				"%s takes %s's length" % [id, archetype])
		assert_true(length >= 0.15 and length <= 0.7, "%s is a beat" % id)

func test_a_performance_starts_and_ends_at_rest() -> void:
	for id in _spell_ids():
		for t in [0.0, 1.0]:
			var pose := MovePerformance.sample(id, t)
			assert_eq(pose.size(), PARTS.size(), "%s has exactly five parts" % id)
			for part in PARTS:
				assert_true(pose.has(part), "%s has %s" % [id, part])
				var offset: Vector3 = pose.get(part, Vector3.ZERO)
				assert_true(offset.length() < 0.001, "%s %s at t=%.1f" % [id, part, t])

func test_a_performance_moves_the_arms_in_the_middle() -> void:
	for id in _spell_ids():
		var pose := MovePerformance.sample(id, 0.5)
		var left: Vector3 = pose.get("arm_left", Vector3.ZERO)
		var right: Vector3 = pose.get("arm_right", Vector3.ZERO)
		var moved := maxf(left.length(), right.length())
		assert_true(moved > 0.25, "%s moves an arm 15 degrees or more" % id)

func test_the_weight_is_zero_at_the_ends() -> void:
	assert_almost_eq(MovePerformance.weight(0.0), 0.0, 0.001, "start")
	assert_almost_eq(MovePerformance.weight(1.0), 0.0, 0.001, "end")
	assert_almost_eq(MovePerformance.weight(0.5), 1.0, 0.001, "peak")

func test_an_unknown_spell_falls_back_to_the_point() -> void:
	assert_eq(MovePerformance.archetype_for("not_a_spell"), "point", "a safe default")
	assert_almost_eq(MovePerformance.length_for("not_a_spell"), 0.30, 0.001, "and its length")

func test_unknown_spell_is_not_a_performance() -> void:
	assert_true(not MovePerformance.has("not_a_spell"), "an unknown id is not planned")
	var unknown := MovePerformance.sample("not_a_spell", 0.5)
	var fallback := MovePerformance.sample("point", 0.5)
	for part in PARTS:
		var a: Vector3 = unknown.get(part, Vector3.ZERO)
		var b: Vector3 = fallback.get(part, Vector3.ZERO)
		assert_true(a.is_equal_approx(b), "unknown %s borrows point's pose" % part)
