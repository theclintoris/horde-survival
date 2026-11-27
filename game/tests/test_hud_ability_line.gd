extends TestCase

func test_the_hud_shows_the_whole_equipped_list() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_hud_line.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	main.build.add_ability("mend")
	main.build.abilities[1]["level"] = 2
	main._sync_abilities()
	assert_eq(main.hud.ability_text, "Mace 1 · Mend 2", "the label follows the build")
	main.free()
