extends TestCase

## Gravity Well is a pull zone, not a bolt: one timed field on `SpellZones`,
## a flat radius, a gentle drag toward the middle and no damage of its own.
##
## The fixture keeps the opener in slot 0 because `resolve_cast` returns on an
## empty build; the row names the spell and the emitter switch reads the row.
## The opener's cooldown is parked and spawning is switched off so the test foe
## is the only body and the only well is the one under test.

func _main() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_pull.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	# The rig and the effect pools are built on entering the tree, so the run
	# has to be tree-bound, as `test_cast_effects.gd` does.
	Engine.get_main_loop().root.add_child(main)
	main.start_run("wizard")
	# Do not clear `abilities`: slot 0 keeps the opener and the row supplies the
	# emitter. Parking its cooldown only stops an auto-cast from placing extra
	# wells at the foe mid-measurement.
	main.ability._cooldown = 60.0
	main.spawner.alive_cap = 0
	main.kit_row = ClassKit.row("wizard", "gravity_well")
	return main

func _foe(at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	track(foe)
	return foe

func _cast(main: Main) -> void:
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 0.0)

func _ticks(main: Main, seconds: float) -> void:
	for i in int(round(seconds / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)

func _projectiles(node: Node) -> Array[Projectile]:
	var found: Array[Projectile] = []
	for child in node.get_children():
		if child is Projectile:
			found.append(child as Projectile)
		found.append_array(_projectiles(child))
	return found

func test_a_body_inside_is_pulled_to_the_centre() -> void:
	var main := _main()
	var foe := _foe(Vector3(4.5, 0.0, 0.0))
	main.spawner.add_child(foe)
	_cast(main)
	_ticks(main, 3.0)
	assert_true(Vector3(foe.position.x, 0.0, foe.position.z).length() < 0.5,
			"a body 4.5 m inside a 5 m well ends at the centre")
	main.free()

func test_the_radius_is_inclusive() -> void:
	var main := _main()
	var foe := _foe(Vector3(5.0, 0.0, 0.0))
	main.spawner.add_child(foe)
	_cast(main)
	_ticks(main, 1.1)
	assert_true(foe.position.x < 4.9, "exactly on the 5 m rim is inside")
	main.free()

func test_a_body_outside_the_radius_is_untouched() -> void:
	var main := _main()
	var foe := _foe(Vector3(5.5, 0.0, 0.0))
	main.spawner.add_child(foe)
	_cast(main)
	_ticks(main, 1.1)
	assert_almost_eq(foe.position.x, 5.5, 0.001, "half a metre outside stays put")
	assert_almost_eq(foe.position.y, 0.0, 0.001, "and the pull never moves y")
	main.free()

func test_the_well_deals_no_damage() -> void:
	var main := _main()
	var foe := _foe(Vector3(4.5, 0.0, 0.0))
	main.spawner.add_child(foe)
	var before := foe.health
	_cast(main)
	_ticks(main, 3.0)
	assert_almost_eq(foe.health, before, 0.001, "the well drags, it does not burn")
	main.free()

func test_the_well_expires() -> void:
	var main := _main()
	_cast(main)
	assert_eq(main.spell_zones.count(), 1, "one field per cast")
	var record := main.spell_zones.record(0)
	assert_eq(str(record.get("kind", "")), "pull", "the record names its kind")
	assert_almost_eq(float(record.get("radius", 0.0)), 5.0, 0.001, "the row's radius")
	assert_almost_eq(float(record.get("time_left", 0.0)), 3.0, 0.001,
			"the row's duration")
	_ticks(main, 3.2)
	assert_eq(main.spell_zones.count(), 0, "and the field is gone")
	main.free()

func test_the_well_does_not_fire_a_bolt_and_still_performs() -> void:
	var main := _main()
	_cast(main)
	assert_true(main.player._cast_time > 0.0, "the caster still performs")
	assert_eq(_projectiles(main).size(), 0, "and no bolt is fired")
	main.free()

func test_the_gravity_well_row_sets_the_pull() -> void:
	var well := ClassKit.definition_for("wizard", "gravity_well")
	assert_almost_eq(well.pull, 6.0, 0.001, "pull_strength reaches the def")
	var opener := ClassKit.definition_for("wizard", "arcane_bolt")
	assert_almost_eq(opener.pull, 0.0, 0.001, "a row with no pull_strength stays at rest")

func test_clear_frees_every_field() -> void:
	var main := _main()
	_cast(main)
	assert_eq(main.spell_zones.count(), 1, "one field")
	main.spell_zones.clear()
	assert_eq(main.spell_zones.count(), 0, "a restart leaves no field behind")
	main.free()
