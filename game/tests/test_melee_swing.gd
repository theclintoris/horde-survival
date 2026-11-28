extends TestCase

## The mace is a swing, not a projectile: if a weapon cast does not start the
## body's attack pose the hero stands still while the horde dies.

func test_a_mace_cast_swings_the_body() -> void:
	DirAccess.remove_absolute("user://test_meta_melee_swing.json")
	var main := Main.new()
	main.profile_path = "user://test_meta_melee_swing.json"
	main.start_run("cleric")
	main.kit_row = ClassKit.row("cleric", "mace")
	assert_almost_eq(main.player._cast_time, 0.0, 0.001, "no swing before the cast")
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -2.0), 9.0)
	assert_true(main.player._cast_time > 0.0, "the mace swing plays")
	main.free()
	DirAccess.remove_absolute("user://test_meta_melee_swing.json")
