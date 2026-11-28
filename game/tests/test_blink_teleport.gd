extends TestCase

## Blink is the `mobility` emitter: the wizard's body travels eight metres along
## the cast's aim and lands one nova where it arrives. These pin the move, the
## exact arena clamp, the arrival nova, and the regression that matters — a blink
## must not fall through to the default projectile arm and fire a bolt.

func _wizard() -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_blink.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("wizard")
	# Slot 0 keeps the wizard opener's AbilityDef: clearing `abilities` would make
	# `resolve_cast` return at the guard. `kit_row` is the slot-0 seam the emitter
	# switch reads, so the row — not the opener — names Blink and carries its
	# distance.
	main.kit_row = ClassKit.row("wizard", "blink")
	return main

func _foe(at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	track(foe)
	return foe

func test_blink_moves_eight_metres_along_the_aim() -> void:
	var main := _wizard()
	var start: Vector3 = main.player.position
	main.resolve_cast(start, start + Vector3(0.0, 0.0, -10.0), 0.0)
	assert_almost_eq(main.player.position.distance_to(start), 8.0, 0.05, "eight metres")
	assert_almost_eq(main.player.position.y, 0.0, 0.001, "on the ground")
	main.free()

func test_blink_stays_inside_the_arena() -> void:
	var main := _wizard()
	main.player.arena_limit = 5.0
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -10.0), 0.0)
	# The clamp is the arena's edge, not merely "inside" it: eight metres along
	# -Z from the origin is three too far, so the arrival is exactly z = -5.
	assert_almost_eq(main.player.position.z, -5.0, 0.05, "on the arena's edge")
	assert_almost_eq(main.player.position.x, 0.0, 0.05, "and on the aim's line")
	main.free()

func test_blink_nova_lands_where_you_arrive() -> void:
	var main := _wizard()
	# At this slot-0 seam `who` is the opener (2.5 m), not Blink (3.0 m), so the
	# foe sits on the arrival point itself and the nova still has to reach it.
	var struck := _foe(Vector3(0.0, 0.0, -8.0))
	var spared := _foe(Vector3(0.0, 0.0, 4.0))
	main.spawner.add_child(struck)
	main.spawner.add_child(spared)
	var before := struck.health
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -10.0), 12.0)
	assert_true(struck.health < before, "the arrival burns the body you land on")
	assert_almost_eq(spared.health, spared.max_health, 0.001, "and spares one behind the caster")
	main.free()

func test_blink_does_not_fire_a_bolt_and_still_performs() -> void:
	var main := _wizard()
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -10.0), 12.0)
	# Projectiles are parented to Main; the old default arm fires one instead of
	# moving the body, which is exactly the behaviour this regression pins.
	for child in main.get_children():
		assert_true(not child is Projectile, "a blink leaves no bolt behind")
	assert_true(main.player._cast_time > 0.0, "and the performance still ran")
	main.free()

func test_blink_to_with_no_body_returns_and_does_not_crash() -> void:
	var main := _wizard()
	var arrival: Vector3 = main.blink_to(null, Vector3.FORWARD, 8.0)
	assert_eq(arrival, Vector3.ZERO, "no body, no move")
	assert_eq(main.blink_to(main.player, Vector3.FORWARD, 0.0), main.player.position,
			"a non-positive distance moves nothing")
	main.free()

func test_the_blink_row_sets_the_distance() -> void:
	assert_almost_eq(ClassKit.definition_for("wizard", "blink").distance, 8.0, 0.001,
			"the row's distance is the blink's range")
	# 0.0 is also the field's default, so prove the mapping is live both ways:
	# the opener authors no distance and must not inherit Blink's eight.
	assert_almost_eq(ClassKit.definition_for("wizard", "arcane_bolt").distance, 0.0, 0.001,
			"the opener has no blink range")
