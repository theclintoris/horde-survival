extends TestCase

const HUD_SCENE := preload("res://ui/hud.tscn")

func test_the_hud_shows_the_whole_equipped_list() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_hud_line.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main.build.add_ability("mend")
	main.build.add_ranks("mend", Aspects.STRENGTH, 1)
	main._sync_abilities()
	assert_eq(main.hud.ability_text, "Mace 1 · Mend 2", "the label follows the build")
	main.free()

## The old hardcoded label ended with "  /  fire". The equipped list carries the
## same suffix, and a second imbue joins it with a single slash.
func test_the_ability_line_carries_the_imbues_at_its_end() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_hud_line.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main.build.add_ability("mend")
	main.build.add_ranks("mend", Aspects.STRENGTH, 1)
	main._sync_abilities()
	assert_eq(main.hud.ability_text, "Mace 1 · Mend 2", "an un-imbued build stays bare")
	# The shape the imbue card the deck offers at level ten has.
	main._apply_and_resume({"kind": "imbue", "element": "Fire"})
	assert_eq(main.hud.ability_text, "Mace 1 · Mend 2  /  Fire", "the imbue is appended")
	main.build.abilities[0]["second_imbue"] = "Light"
	main._sync_abilities()
	assert_eq(main.hud.ability_text, "Mace 1 · Mend 2  /  Fire / Light",
			"a second imbue joins the first")
	main.free()

## A drafted card goes through `_apply_and_resume`, and the hud must follow it
## without waiting for another sync from somewhere else.
func test_a_card_refreshes_the_hud_line() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_hud_line.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main.build.add_ability("mend")
	main._sync_abilities()
	assert_eq(main.hud.ability_text, "Mace 1 · Mend 1", "both slots held")
	# The shape a draft aspect card takes: one rank on the held spell.
	main._apply_and_resume({"kind": "aspect", "ability_id": "mace", "aspect": Aspects.STRENGTH, "ranks": 1, "rarity": 0})
	assert_eq(main.abilities[0].level, 2, "the card levelled the mace")
	assert_eq(main.hud.ability_text, "Mace 2 · Mend 1", "and the hud followed")
	main.free()

## `ability_text` is only half the contract: `_process` has to print it, and the
## fallback has to come back when nothing has been pushed.
func test_the_hud_renders_the_line_it_is_given() -> void:
	var hud := HUD_SCENE.instantiate() as Hud
	# `_process` writes the `@onready` labels, so the scene has to be in the tree
	# for `_ready` to have resolved them before the first call.
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var player := Wizard.new()
	hud.bind(RunClock.new(), XpPool.new(), player, BuildState.new())
	hud.ability_text = "Mace 1 · Mend 2"
	hud._process(0.0)
	assert_eq(hud.ability_label.text, "Mace 1 · Mend 2", "the line is printed verbatim")
	hud.ability_text = ""
	hud._process(0.0)
	assert_eq(hud.ability_label.text, "Arcane Bolt 1", "an unsynced hud falls back to the opener")
	hud.free()
	player.free()
## A lost run must not be reported as "survived": the result line names what
## happened, not just the clock and the kill count.
func test_a_failed_run_reads_as_fell_not_survived() -> void:
	var hud := HUD_SCENE.instantiate() as Hud
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var player := Wizard.new()
	hud.bind(RunClock.new(), XpPool.new(), player, BuildState.new())
	hud.show_result(false, 7)
	assert_true(hud.result_detail.text.contains("fell"), "a lost run says fell")
	hud.show_result(true, 7)
	assert_true(hud.result_detail.text.contains("survived"), "a won run says survived")
	hud.free()
	player.free()

func test_results_show_damage_and_average_dps_by_ability() -> void:
	var hud := HUD_SCENE.instantiate() as Hud
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var player := Wizard.new()
	hud.bind(RunClock.new(), XpPool.new(), player, BuildState.new())
	hud.show_result(true, 12, {"abilities": {"mace": 300.0, "mend": 0.0}}, 42, 120.0)
	var rows := hud.get_node("Result/Panel/Content/Breakdown/Scroll/Rows")
	assert_eq(rows.get_child_count(), 2, "both equipped abilities are listed")
	assert_eq(rows.get_child(0).get_child(1).text, "Mace", "weapon name")
	assert_eq(rows.get_child(0).get_child(2).text, "300.0", "total damage")
	assert_eq(rows.get_child(0).get_child(3).text, "2.5", "damage over the full run")
	assert_eq(rows.get_child(1).get_child(1).text, "Mend", "zero-damage ability is visible")
	hud.free()
	player.free()
