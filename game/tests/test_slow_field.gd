extends TestCase

## Time Warp is a slow field, not a bolt: one timed field on `SpellZones` that
## costs every body inside its radius speed, with no damage of its own. The slow
## is recomputed on every tick, so leaving the field — or the field expiring —
## hands the body its full walk back on the very next tick.
##
## The fixture keeps the opener in slot 0 because `resolve_cast` returns on an
## empty build; the row names the spell and the emitter switch reads the row.
## Parking the opener's cooldown stops an auto-cast from placing a second field
## mid-measurement, and spawning is switched off so the test foe is the only body.

const SLOW := 0.4
const RADIUS := 5.5
const DURATION := 5.0

func _main() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_slow_field.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	# The rig and the effect pools are built on entering the tree, so the run
	# has to be tree-bound, as `test_pull_zone.gd` does.
	Engine.get_main_loop().root.add_child(main)
	main.start_run("wizard")
	main.ability._cooldown = 60.0
	main.spawner.alive_cap = 0
	main.kit_row = ClassKit.row("wizard", "time_warp")
	return main

func _foe(main: Main, at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	track(foe)
	main.spawner.add_child(foe)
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

func test_a_body_in_the_field_is_slowed() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(2.0, 0.0, 0.0))
	_cast(main)
	main.tick(RunClock.MAX_STEP)
	assert_almost_eq(foe.speed_scale, 1.0 - SLOW, 0.001,
			"the row's 0.4 slow leaves 0.6")
	assert_almost_eq(foe.effective_speed(), foe.move_speed() * 0.6, 0.001,
			"and movement reads the scaled speed")
	main.free()

func test_leaving_the_field_restores_full_speed() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(2.0, 0.0, 0.0))
	_cast(main)
	main.tick(RunClock.MAX_STEP)
	assert_almost_eq(foe.speed_scale, 1.0 - SLOW, 0.001, "slowed inside")
	foe.position = Vector3(30.0, 0.0, 0.0)
	main.tick(RunClock.MAX_STEP)
	assert_almost_eq(foe.speed_scale, 1.0, 0.001,
			"a body that leaves is back at full speed on the next tick")
	main.free()

func test_the_field_expires_and_no_body_stays_slowed() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(2.0, 0.0, 0.0))
	_cast(main)
	_ticks(main, DURATION + 0.2)
	assert_eq(main.spell_zones.count(), 0, "the field is gone")
	assert_almost_eq(foe.speed_scale, 1.0, 0.001,
			"and an empty field list still resets the bodies it last held")
	main.free()

func test_a_body_outside_is_untouched() -> void:
	var main := _main()
	var outside := _foe(main, Vector3(6.0, 0.0, 0.0))
	var rim := _foe(main, Vector3(RADIUS, 0.0, 0.0))
	_cast(main)
	main.tick(RunClock.MAX_STEP)
	assert_almost_eq(outside.speed_scale, 1.0, 0.001,
			"6 m is outside a 5.5 m field")
	assert_almost_eq(rim.speed_scale, 1.0 - SLOW, 0.001,
			"exactly on the rim is inside")
	main.free()

## The movement itself has to read the scale, not just `effective_speed()` in
## isolation: half the scale has to cover half the ground in one step.
func test_the_slow_is_what_the_body_moves_at() -> void:
	var main := _main()
	var foe := Enemy.new()
	foe.position = Vector3(0.0, 0.0, -20.0)
	track(foe)
	main.spawner.add_child(foe)
	# An empty target roster keeps a directly assigned target, which is the
	# fixture a hand-placed foe needs.
	foe.target = main.player
	var start: Vector3 = foe.position
	foe.speed_scale = 0.5
	foe._physics_process(0.1)
	var half: float = foe.position.distance_to(start)
	foe.position = start
	foe.speed_scale = 1.0
	foe._physics_process(0.1)
	var full: float = foe.position.distance_to(start)
	assert_true(full > 0.0, "it moved at all")
	assert_almost_eq(half, full * 0.5, 0.01, "half the scale, half the ground")
	main.free()

func test_the_field_deals_no_damage_and_fires_no_bolt() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(2.0, 0.0, 0.0))
	var before := foe.health
	_cast(main)
	assert_true(main.player._cast_time > 0.0, "the caster still performs")
	assert_eq(_projectiles(main).size(), 0, "and no bolt is fired")
	main.tick(RunClock.MAX_STEP)
	_ticks(main, 0.5)
	assert_almost_eq(foe.health, before, 0.001,
			"the field costs speed, not health")
	assert_eq(_projectiles(main).size(), 0, "still no bolt half a second in")
	main.free()

func test_the_time_warp_row_sets_the_slow() -> void:
	var warp := ClassKit.definition_for("wizard", "time_warp")
	assert_almost_eq(warp.slow, SLOW, 0.001, "the row's slow reaches the def")
	assert_almost_eq(1.0 - warp.slow, 0.6, 0.001, "0.4 slow leaves 0.6 speed")
	var opener := ClassKit.definition_for("wizard", "arcane_bolt")
	assert_almost_eq(opener.slow, 0.0, 0.001,
			"a row with no slow stays at rest")
