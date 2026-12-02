extends TestCase

## XP is no longer granted where the enemy dies; it drops as a gem and the
## player has to walk into it. Three things carry the design: the colour states
## the amount (so a purple gem is worth crossing the field for), the pull starts
## at the edge of the pickup radius (so the radius is felt, not read), and a gem
## never expires (so leaving one behind is a choice, not a penalty).

func _field() -> GemField:
	return GemField.new()

func test_a_plain_kill_drops_one_point_and_an_elite_drops_five() -> void:
	var field := _field()
	field.drop(Vector3(1, 0, 0), 1.0)
	field.drop(Vector3(2, 0, 0), 5.0)
	assert_eq(field.gems.size(), 2, "two gems on the ground")
	assert_eq(field.gems[0]["value"], 1.0, "a plain kill is worth one")
	assert_eq(field.gems[1]["value"], 5.0, "an elite is worth five")

func test_the_colour_states_the_amount() -> void:
	var green := GemField.colour_for(1.0)
	var blue := GemField.colour_for(5.0)
	var purple := GemField.colour_for(20.0)
	assert_true(green.g > green.r and green.g > green.b, "one point reads green")
	assert_true(blue.b > blue.r and blue.b > blue.g, "five points read blue")
	assert_true(purple.r > purple.g and purple.b > purple.g, "twenty points read purple")

func test_a_gem_outside_the_radius_stays_put() -> void:
	var field := _field()
	field.drop(Vector3(9, 0, 0), 1.0)
	var gained := field.tick(0.1, Vector3.ZERO, 3.0)
	assert_eq(gained, 0.0, "nothing collected from nine metres")
	assert_almost_eq(field.gems[0]["position"].x, 9.0, 0.001, "and it did not move")

func test_a_gem_inside_the_radius_is_pulled_toward_the_player() -> void:
	var field := _field()
	field.drop(Vector3(2.4, 0, 0), 1.0)
	field.tick(0.1, Vector3.ZERO, 3.0)
	assert_true(field.gems[0]["position"].x < 2.4, "pulled closer")
	assert_eq(field.gems.size(), 1, "still on the ground, not yet touched")

func test_contact_collects_the_gem_and_returns_its_value() -> void:
	var field := _field()
	field.drop(Vector3(0.3, 0, 0), 5.0)
	field.drop(Vector3(0.5, 0, 0), 1.0)
	var gained := field.tick(0.1, Vector3.ZERO, 3.0)
	assert_eq(gained, 6.0, "both gems bank their value on contact")
	assert_eq(field.gems.size(), 0, "the ground is clear")

func test_gems_never_expire() -> void:
	var field := _field()
	field.drop(Vector3(12, 0, 0), 20.0)
	for i in 600:
		field.tick(0.1, Vector3.ZERO, 3.0)
	assert_eq(field.gems.size(), 1, "ten minutes later it is still there")
	assert_eq(field.gems[0]["value"], 20.0, "and still worth twenty")

func test_party_pull_uses_the_nearest_eligible_hero_across_the_map_seam() -> void:
	var field := _field()
	field.drop(Vector3(179, 0, 0), 2.0)
	var host := GemField.Collector.new(Vector3(177, 0, 0), 4.0)
	var guest := GemField.Collector.new(Vector3(-179.5, 0, 0), 4.0)
	field.tick_collectors(0.1, [host, guest], 360.0)
	assert_almost_eq(field.gems[0]["position"].x, 179.9, 0.001, "pulls across the seam toward the closer guest")
	guest.radius = 0.0
	field.tick_collectors(0.1, [host, guest], 360.0)
	assert_almost_eq(field.gems[0]["position"].x, 179.0, 0.001, "a hero without reach does not compete")

func test_two_heroes_touching_one_gem_credit_it_once() -> void:
	var field := _field()
	field.drop(Vector3.ZERO, 5.0)
	var collectors: Array[GemField.Collector] = [
		GemField.Collector.new(Vector3.LEFT * 0.2, 3.0),
		GemField.Collector.new(Vector3.RIGHT * 0.2, 3.0),
	]
	assert_almost_eq(field.tick_collectors(0.1, collectors), 5.0, 0.001, "one XP award")
	assert_almost_eq(field.tick_collectors(0.1, collectors), 0.0, 0.001, "gem cannot be awarded again")
