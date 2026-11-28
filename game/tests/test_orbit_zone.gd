extends TestCase

## Arcane Orbit: four orbs circle the caster and burn everything inside once
## every 0.5 s. The record carries the cast's own damage, reads its radius and
## duration from the kit row, and re-reads the caster's position on every tick.
##
## The fixture keeps the opener in slot 0 because `resolve_cast` returns on an
## empty pool; the row names the spell and the emitter switch reads the row. The
## opener's cooldown is parked so an auto-cast cannot place a second orbit
## mid-measurement, and spawning is switched off so the test foe is the only body.

const RADIUS := 2.4
const DURATION := 8.0
const DAMAGE := 7.0
const HEALTH := 400.0

func _main() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_orbit.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	# The orbs live on the body's rig, and a rig is built when the body enters
	# the tree, so the run has to be tree-bound, as `test_cast_effects.gd` does.
	Engine.get_main_loop().root.add_child(main)
	main.start_run("wizard")
	main.ability._cooldown = 60.0
	main.spawner.alive_cap = 0
	main.kit_row = ClassKit.row("wizard", "arcane_orbit")
	return main

func _foe(main: Main, at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	foe.max_health = HEALTH
	foe.health = HEALTH
	track(foe)
	main.spawner.add_child(foe)
	return foe

func _cast(main: Main) -> void:
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, DAMAGE)

func _ticks(main: Main, seconds: float) -> void:
	for i in int(round(seconds / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)

func test_the_first_pulse_waits_half_a_second() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(2.0, 0.0, 0.0))
	_cast(main)
	_ticks(main, 0.4)
	assert_almost_eq(foe.health, HEALTH, 0.001, "no pulse before half a second")
	assert_true(main.player.rig.orbit_visible(), "four orbs are circling")
	_ticks(main, RunClock.MAX_STEP)
	var first := foe.health
	assert_true(first < HEALTH, "the first pulse lands at 0.5 s")
	_ticks(main, 0.5)
	assert_true(foe.health < first, "the second pulse lands 0.5 s later")
	main.free()

func test_a_body_outside_is_not_hit() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(3.0, 0.0, 0.0))
	_cast(main)
	_ticks(main, 0.8)
	assert_almost_eq(foe.health, HEALTH, 0.001, "2.4 m radius, 3 m away")
	main.free()

func test_the_orbit_follows_the_caster() -> void:
	var main := _main()
	var foe := _foe(main, Vector3(30.0, 0.0, 0.0))
	_cast(main)
	main.player.position = Vector3(30.0, 0.0, 0.0)
	_ticks(main, 0.8)
	assert_true(foe.health < HEALTH, "the ring travelled with the body")
	main.free()

func test_the_orbit_expires_and_the_orbs_go_away() -> void:
	var main := _main()
	_cast(main)
	_ticks(main, DURATION + 0.2)
	assert_eq(main.spell_zones.count(), 0, "the record is gone")
	assert_true(not main.player.rig.orbit_visible(), "and the orbs with it")
	main.free()

func test_two_orbits_share_the_orbs_until_the_last_ends() -> void:
	# Two records on one caster is not reachable today: Orbit holds no Multicast
	# rank (`Aspects.MULTICAST_EMITTERS` excludes it and the deck only offers the
	# row's aspects). This test defends the guard against a future aspect change
	# that makes the emitter multicast, where N records would follow one body.
	# (That change would also mean N× damage through one ring; not addressed
	# here.) Two direct records keep the two expiry times deterministic.
	var main := _main()
	var short := {
		"follower": main.player, "radius": RADIUS, "time_left": 0.5,
		"damage": DAMAGE, "element": "arcane", "member": null, "crit": false,
		"tint": Color.WHITE,
	}
	var long := short.duplicate()
	long["time_left"] = 1.0
	main.spell_zones.add("orbit", short)
	main.spell_zones.add("orbit", long)
	assert_eq(main.spell_zones.count(), 2, "two records follow one caster")
	_ticks(main, 0.6)
	assert_eq(main.spell_zones.count(), 1, "the short record is gone")
	assert_true(main.player.rig.orbit_visible(),
			"the orbs stay lit for the record that is still alive")
	_ticks(main, 0.6)
	assert_eq(main.spell_zones.count(), 0, "the long record is gone too")
	assert_true(not main.player.rig.orbit_visible(), "now the orbs go dark")
	main.free()

func test_clear_turns_the_orbs_off_for_a_shared_follower() -> void:
	var main := _main()
	var short := {
		"follower": main.player, "radius": RADIUS, "time_left": 0.5,
		"damage": DAMAGE, "element": "arcane", "member": null, "crit": false,
		"tint": Color.WHITE,
	}
	var long := short.duplicate()
	long["time_left"] = 1.0
	main.spell_zones.add("orbit", short)
	main.spell_zones.add("orbit", long)
	assert_true(main.player.rig.orbit_visible(), "two records lit the ring")
	main.spell_zones.clear()
	assert_eq(main.spell_zones.count(), 0, "a restart leaves no record behind")
	assert_true(not main.player.rig.orbit_visible(), "and the shared orbs go dark")
	main.free()

func test_the_orbit_reads_its_row() -> void:
	var main := _main()
	_cast(main)
	var record := main.spell_zones.record(0)
	assert_eq(str(record.get("kind", "")), "orbit", "the zone is an orbit")
	assert_almost_eq(float(record.get("radius", 0.0)), RADIUS, 0.001, "the row's radius")
	assert_almost_eq(float(record.get("time_left", 0.0)), DURATION, 0.001,
			"the row's duration")
	assert_almost_eq(float(record.get("damage", 0.0)), DAMAGE, 0.001,
			"the cast's own damage, not the opener's")
	main.free()

func test_the_cast_still_moves_the_body() -> void:
	var main := _main()
	_cast(main)
	assert_true(main.player._cast_time > 0.0, "the caster still performs")
	main.free()
