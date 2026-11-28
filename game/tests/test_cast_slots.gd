extends TestCase

func _main(class_id := "cleric") -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_cast_slots.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run(class_id)
	return main

func test_the_opener_is_the_only_ability_at_run_start() -> void:
	var main := _main()
	assert_eq(main.abilities.size(), 1, "one equipped ability")
	assert_eq(main.abilities[0].definition.id, "mace", "the mace")
	main.free()

func test_a_second_ability_gets_its_own_instance_and_casts() -> void:
	var main := _main()
	main.build.add_ability("mend")
	main._sync_abilities()
	assert_eq(main.abilities.size(), 2, "two instances")
	main._regen = 0.0
	main.player.health = 40.0
	main.abilities[1].origin = main.player.position
	for i in 60:
		main.tick(0.1)
	assert_true(main.abilities[1].casts >= 1, "the second slot fires")
	main.free()

func test_every_ability_receives_the_build_damage_stats() -> void:
	var main := _main()
	main.build.add_ability("zeal")
	main._sync_abilities()
	assert_eq(main.abilities.size(), 2, "both slots hold an instance")
	main.build.stats["Damage"] = 50.0
	main._sync_build_stats()
	for ability in main.abilities:
		assert_almost_eq(ability.damage_bonus, 0.5, 0.001, "the card reaches every slot")
	main.free()

func test_resyncing_does_not_duplicate_connections() -> void:
	var main := _main()
	main._sync_abilities()
	main._sync_abilities()
	for ability in main.abilities:
		assert_eq(ability.cast_fired.get_connections().size(), 1, "one listener per instance")
	main.free()

func test_replacing_the_opener_rebuilds_the_definition() -> void:
	var main := _main()
	main.build.abilities[0]["ability_id"] = "mend"
	main._sync_abilities()
	assert_eq(main.abilities[0].definition.id, "mend", "slot 0 follows the build")
	main.free()

func test_the_ability_line_follows_the_build() -> void:
	var main := _main()
	main.build.add_ability("mend")
	main.build.add_ranks("mace", Aspects.STRENGTH, 2)
	main._sync_abilities()
	assert_eq(main._ability_line(), "Mace 3 · Mend 1", "names and levels come from the kit")
	main.free()

func test_a_picked_ability_card_becomes_live() -> void:
	var main := _main()
	main._apply_and_resume({"kind": "ability", "ability_id": "mend"})
	assert_eq(main.abilities.size(), 2, "the picked card is instantiated")
	main.free()

func test_a_new_ability_card_starts_at_its_rolled_level() -> void:
	var main := _main()
	var rarity := 1
	var rolled := Rarity.ability_levels(rarity)
	assert_true(rolled > 1, "the rarity rolls above level 1")
	# The shape CardDeck._ability_offer builds for a brand-new ability.
	var card := {
		"id": "ability_mend",
		"kind": "ability",
		"ability_id": "mend",
		"rarity": rarity,
		"replaces": "",
		"new_level": rolled,
		"levels_gained": rolled,
	}
	main._apply_and_resume(card)
	assert_eq(main.abilities.size(), 2, "the picked card is instantiated")
	assert_eq(main.abilities[1].definition.id, "mend", "the instance is the card's ability")
	assert_eq(main.build.level_of("mend"), rolled, "starts at its rolled level")
	assert_eq(main.abilities[1].level, rolled, "and the live instance carries it")
	# A finalised build refuses a new slot, exactly as `replace_ability` does.
	main.build.finalise()
	main._apply_and_resume({"kind": "ability", "ability_id": "zeal", "replaces": ""})
	assert_eq(main.build.slot_of("zeal"), -1, "a finalised build refuses a new slot")
	assert_eq(main.abilities.size(), 2, "and no instance appears")
	main.free()
