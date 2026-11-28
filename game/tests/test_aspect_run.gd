extends TestCase

## Task 8: a real run has to carry its build's aspect ranks onto the live
## ability instances, print the derived level in the spell bar, and draw four
## cards. These are run-level tests: they go through `start_run` rather than
## hand-building an `Ability`, because the bug lived in the sync between the
## build and the instance.

func _run(hero := "wizard") -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_aspect_run.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run(hero)
	return main

func _cleric_with(ability_id: String) -> Main:
	var main := _run("cleric")
	main.build.abilities[0]["ability_id"] = ability_id
	main._sync_abilities()
	return main

func test_a_run_derives_the_level_from_ranks() -> void:
	var main := _run()
	main.build.add_ranks("arcane_bolt", Aspects.STRENGTH, 4)
	main._sync_member(main.party.members[0])
	assert_eq(main.abilities[0].level, 5, "four ranks is level five")
	assert_eq(main.abilities[0].ranks.get(Aspects.STRENGTH, 0), 4, "the instance carries them")
	main.free()

func test_the_spell_bar_prints_the_derived_level() -> void:
	var main := _run("cleric")
	main.build.add_ranks("mace", Aspects.SPEED, 2)
	main._sync_member(main.party.members[0])
	assert_eq(main.hud.spell_bar.slot_id(0), "mace", "the weapon slot")
	assert_eq(main.hud.spell_bar.slot_level(0), 3, "level one plus two ranks")
	main.free()

func test_a_level_up_draws_four_cards() -> void:
	var main := _run()
	var offers := main._draw_offers(main.build.as_context(), main.party.members[0])
	assert_eq(offers.size(), 4, "four offers")
	main.free()

func test_an_aspect_card_applied_mid_run_moves_the_level() -> void:
	var main := _run()
	var before := main.abilities[0].base()
	main._apply_card_for(main.party.members[0], {"kind": "aspect", "ability_id": "arcane_bolt", "aspect": Aspects.STRENGTH, "ranks": 1})
	assert_almost_eq(main.abilities[0].base(), before * 1.08, 0.001, "one strength rank")
	main.free()

## The headline consequence: a card that lands mid-run refreshes the bar, so
## the player sees the level the next cast will actually use.
func test_a_landed_card_refreshes_the_bar() -> void:
	var main := _run("cleric")
	main._apply_card_for(main.party.members[0], {"kind": "aspect", "ability_id": "mace", "aspect": Aspects.SPEED, "ranks": 1})
	assert_eq(main.hud.spell_bar.slot_level(0), 2, "the bar follows the card")
	main.free()

## A run, not a hand-built Ability: three Strength ranks on Mend must lift the
## actual heal the run lands. 30 base x 1.2 cleric affinity x 1.24 at three
## ranks x 0.5 solo rate == 22.32, so 50 health becomes 72.32.
func test_a_ranked_mend_heals_at_the_ranked_value() -> void:
	var main := _cleric_with("mend")
	main.build.add_ranks("mend", Aspects.STRENGTH, 3)
	main._sync_abilities()
	main.player.health = 50.0
	main.resolve_cast(main.player.position, main.player.position, 0.0)
	assert_almost_eq(main.player.health, 72.32, 0.05, "a ranked mend heals more than the flat 18")
	main.free()

## A replaced build entry must replace the ranks too: a spell that lost its
## Strength ranks cannot keep healing at the old value.
func test_a_resync_replaces_the_ranks_wholesale() -> void:
	var main := _cleric_with("mend")
	main.build.add_ranks("mend", Aspects.STRENGTH, 3)
	main._sync_abilities()
	assert_eq(main.abilities[0].rank(Aspects.STRENGTH), 3, "the ranks arrived")
	main.build.abilities[0]["aspects"] = {}
	main._sync_abilities()
	assert_eq(main.abilities[0].rank(Aspects.STRENGTH), 0, "and left with the build entry")
	main.free()
