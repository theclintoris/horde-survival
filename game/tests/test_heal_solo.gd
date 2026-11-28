extends TestCase

func _cleric_with(ability_id: String) -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_heal_solo.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main.build.abilities[0]["ability_id"] = ability_id
	main._sync_abilities()
	return main

func test_mend_heals_the_solo_cleric_at_half() -> void:
	var main := _cleric_with("mend")
	main.player.health = 50.0
	main.resolve_cast(main.player.position, main.player.position, 0.0)
	assert_almost_eq(main.player.health, 68.0, 0.5, "30 base x 1.2 affinity x 0.5 solo")
	main.free()

func test_mend_does_not_overheal() -> void:
	var main := _cleric_with("mend")
	main.player.health = main.player.max_health - 2.0
	main.resolve_cast(main.player.position, main.player.position, 0.0)
	assert_almost_eq(main.player.health, main.player.max_health, 0.001, "capped at max")
	main.free()

func test_a_heal_scroll_raises_the_amount() -> void:
	var main := _cleric_with("mend")
	main.mods.add_entry("heal_mult", 2.0)
	main.player.health = 50.0
	main.resolve_cast(main.player.position, main.player.position, 0.0)
	assert_almost_eq(main.player.health, 86.0, 0.5, "double the heal")
	main.free()

func test_the_heal_multiplier_grows_with_strength_ranks() -> void:
	var main := _cleric_with("mend")
	main.build.add_ranks("mend", Aspects.STRENGTH, 14)
	main._sync_abilities()
	assert_eq(main.abilities[0].level, 15, "the ranks are the source of truth")
	assert_almost_eq(main.heal_mult(main.build.rank_of("mend", Aspects.STRENGTH)), 2.544, 0.001,
			"affinity x rank curve")
	main.free()

func test_absolution_cleanses_an_injected_status() -> void:
	var main := _cleric_with("absolution")
	main.player.apply_status("burn")
	main.resolve_cast(main.player.position, main.player.position, 0.0)
	assert_true(main.player.statuses.is_empty(), "the burn is gone")
	main.free()

func test_nova_damages_enemies_inside_its_radius() -> void:
	var main := _cleric_with("absolution")
	var foe := Enemy.new()
	foe.position = Vector3(2.0, 0.0, 0.0)
	main.spawner.add_child(foe)
	var before := foe.health
	main.resolve_cast(Vector3.ZERO, Vector3.ZERO, 50.0)
	assert_true(foe.health < before, "the burst lands")
	main.free()
