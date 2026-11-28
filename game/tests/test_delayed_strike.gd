extends TestCase

## Meteor: a promise on the ground that lands once, 1.2 s after the cast, at the
## point the emitter named. The record carries the row's radius and delay, the
## cast's own damage, and its own `ZoneVisual` telegraph; the land leaves through
## the same `area_hit` seam as the other ground fields.
##
## The fixture keeps the opener in slot 0 because `resolve_cast` returns on an
## empty pool; the row names the spell and the emitter switch reads the row. The
## opener's cooldown is parked so an auto-cast cannot place a second meteor
## mid-measurement, and spawning is switched off so the test foe is the only body.
##
## `main.tick` clamps every call to `RunClock.MAX_STEP`, so the tests step at
## exactly that: 11 steps is 1.1 s (not yet), the 12th step reaches 1.2 s and
## lands, and a 13th step must not land twice.

const RADIUS := 4.0
const DELAY := 1.2
## Deliberately not the row's `base` (60), so the record's damage provably comes
## from the cast argument and not from the row.
const DAMAGE := 42.0
const HEALTH := 400.0

func _main() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_delayed.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	# The telegraph node and the effect pools are built on entering the tree, so
	# the run has to be tree-bound, as `test_cast_effects.gd` does.
	Engine.get_main_loop().root.add_child(main)
	main.start_run("wizard")
	# Do not clear `abilities`: slot 0 keeps the opener and the row supplies the
	# emitter. Parking its cooldown only stops an auto-cast.
	main.ability._cooldown = 60.0
	main.spawner.alive_cap = 0
	main.kit_row = ClassKit.row("wizard", "meteor")
	return main

func _foe(main: Main, at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	foe.max_health = HEALTH
	foe.health = HEALTH
	track(foe)
	main.spawner.add_child(foe)
	return foe

func _cast(main: Main, at: Vector3) -> void:
	# `at` is left INF, so the arm's centre falls back to `origin` — that is the
	# promised landing point.
	main.resolve_cast(at, at, DAMAGE)

func _steps(main: Main, count: int) -> void:
	for i in count:
		main.tick(RunClock.MAX_STEP)

func test_nothing_lands_before_the_delay() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(1.0, 0.0, 0.0))
	_cast(main, Vector3(2.0, 0.0, 0.0))
	_steps(main, 11)
	assert_almost_eq(foe.health, HEALTH, 0.001, "1.1 s is not 1.2 s")
	main.free()

func test_the_meteor_lands_after_the_delay() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(1.0, 0.0, 0.0))
	_cast(main, Vector3(2.0, 0.0, 0.0))
	_steps(main, 11)
	assert_almost_eq(foe.health, HEALTH, 0.001, "1.1 s is not 1.2 s")
	_steps(main, 1)
	assert_almost_eq(foe.health, HEALTH - DAMAGE, 0.001,
			"the twelfth step reaches 1.2 s and the rock lands")
	_steps(main, 1)
	assert_almost_eq(foe.health, HEALTH - DAMAGE, 0.001, "and a promise lands only once")
	main.free()

func test_a_body_outside_the_radius_is_missed() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(9.0, 0.0, 0.0))
	_cast(main, Vector3(2.0, 0.0, 0.0))
	_steps(main, 13)
	assert_almost_eq(foe.health, HEALTH, 0.001, "7 m from the centre of a 4 m strike")
	main.free()

func test_a_second_meteor_does_not_cancel_the_first() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(1.0, 0.0, 0.0))
	_cast(main, Vector3(2.0, 0.0, 0.0))
	_cast(main, Vector3(8.0, 0.0, 0.0))
	assert_eq(main.spell_zones.count(), 2, "two promises stand")
	_steps(main, 13)
	assert_almost_eq(foe.health, HEALTH - DAMAGE, 0.001, "the first meteor still lands")
	assert_eq(main.spell_zones.count(), 0, "and both records are gone")
	main.free()

func test_clearing_cancels_the_strike() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(1.0, 0.0, 0.0))
	_cast(main, Vector3(2.0, 0.0, 0.0))
	var node := main.spell_zones.record(0).get("node") as Node3D
	main.spell_zones.clear()
	assert_eq(main.spell_zones.count(), 0, "a restart leaves no promise behind")
	assert_true(not is_instance_valid(node) or node.is_queued_for_deletion(),
			"and takes the telegraph with it")
	_steps(main, 13)
	assert_almost_eq(foe.health, HEALTH, 0.001, "a cancelled meteor never lands")
	assert_eq(main.spell_zones.count(), 0, "and the zone stays empty")
	main.free()

func test_the_meteor_reads_its_row() -> void:
	var main := _main()
	_cast(main, Vector3(2.0, 0.0, 0.0))
	var record := main.spell_zones.record(0)
	assert_eq(str(record.get("kind", "")), "delayed", "the zone is a delayed strike")
	assert_almost_eq(float(record.get("radius", 0.0)), RADIUS, 0.001, "the row's radius")
	assert_almost_eq(float(record.get("time_left", 0.0)), DELAY, 0.001, "the row's delay")
	assert_almost_eq(float(record.get("damage", 0.0)), DAMAGE, 0.001,
			"the cast's own damage, not the opener's")
	assert_almost_eq(float(record.get("center", Vector3.ZERO).x), 2.0, 0.001,
			"the emitter's promised point")
	main.free()

func test_the_cast_still_moves_the_body() -> void:
	var main := _main()
	_cast(main, Vector3(2.0, 0.0, 0.0))
	assert_true(main.player._cast_time > 0.0, "the caster still performs")
	main.free()

func test_the_telegraph_is_drawn() -> void:
	var main := _main()
	_cast(main, Vector3(2.0, 0.0, 0.0))
	var node := main.spell_zones.record(0).get("node") as Node3D
	assert_true(node != null, "the promise is drawn on the ground")
	_steps(main, 13)
	assert_eq(main.spell_zones.count(), 0, "the record is gone after the land")
	assert_true(not is_instance_valid(node) or node.is_queued_for_deletion(),
			"and the telegraph is released with it")
	main.free()

func test_the_telegraph_brightens_until_it_lands() -> void:
	var main := _main()
	_cast(main, Vector3(2.0, 0.0, 0.0))
	var node := main.spell_zones.record(0).get("node") as Node3D
	# The delayed telegraph builds a disc and one band, in that order, so the
	# band is the child `set_urgency` drives.
	var band := node.get_child(1) as MeshInstance3D
	var material := band.material_override as StandardMaterial3D
	var first_energy := material.emission_energy_multiplier
	_steps(main, 11)
	var late_energy := material.emission_energy_multiplier
	# What the camera actually sees: the material's alpha after the instance's
	# own fade is applied.
	var visible := material.albedo_color.a * (1.0 - band.transparency)
	assert_true(late_energy > first_energy, "the band brightens as the promise comes due")
	assert_true(visible > 0.5, "and is still on the ground on the eve of the land")
	main.free()
