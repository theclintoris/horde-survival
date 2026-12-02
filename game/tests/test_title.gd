extends TestCase

## The title screen's routing and the hero screen's mode. Nothing here moves the
## tree: `navigate` is switched off, so the tests pin the decision without
## replacing the running scene.

const SCRATCH := "user://test_title_settings.json"

var _saved_mode := "solo"

func _title() -> TitleScreen:
	var tree := Engine.get_main_loop() as SceneTree
	_remove()
	Settings.path = SCRATCH
	_saved_mode = Settings.mode
	var scene: PackedScene = load("res://scenes/title.tscn")
	var title := scene.instantiate() as TitleScreen
	title.navigate = false
	tree.root.add_child(title)
	return title

func _remove() -> void:
	if FileAccess.file_exists(SCRATCH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))

func _done(title: TitleScreen) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	Settings.mode = _saved_mode
	Settings.path = GameSettings.PATH
	_remove()
	tree.root.remove_child(title)
	title.free()

func test_the_title_offers_play_options_and_quit() -> void:
	var title := _title()
	assert_true(title.get_node_or_null("Menu/Items/Play") is Button, "play")
	assert_true(title.get_node_or_null("PlayMenu/Items/MetaUpgrades") is Button, "meta upgrades")
	assert_true(title.get_node_or_null("PlayMenu/Items/Solo") is Button, "solo")
	assert_true(title.get_node_or_null("PlayMenu/Items/Coop") is Button, "coop")
	assert_true(title.get_node_or_null("Menu/Items/Options") is Button, "options")
	assert_true(title.get_node_or_null("Menu/Items/Quit") is Button, "quit")
	_done(title)

func test_solo_records_the_mode_and_the_run_scene() -> void:
	var title := _title()
	title.choose("solo")
	assert_eq(Settings.mode, "solo", "solo mode recorded")
	assert_eq(title.next_scene, "res://scenes/arena.tscn", "run scene queued")
	_done(title)

func test_coop_records_the_mode() -> void:
	var title := _title()
	title.choose("coop")
	assert_eq(Settings.mode, "coop", "coop mode recorded")
	_done(title)

func test_options_toggle_the_menu() -> void:
	var title := _title()
	assert_true(not title.options_visible(), "options start hidden")
	title.choose("options")
	assert_true(title.options_visible(), "options open")
	assert_true(not (title.get_node("Menu") as Control).visible, "menu hides")
	title.hide_options()
	assert_true(not title.options_visible(), "options close")
	_done(title)

func test_a_music_slider_sets_and_saves_the_volume() -> void:
	var title := _title()
	title.on_music(50.0)
	assert_almost_eq(Settings.music_volume, 0.5, 0.001, "half music")
	var probe := GameSettings.new()
	probe.path = SCRATCH
	probe.load_settings()
	assert_almost_eq(probe.music_volume, 0.5, 0.001, "the slider reached disk")
	probe.free()
	_done(title)

func test_a_sound_slider_clamps_at_the_ends() -> void:
	var title := _title()
	title.on_sound(140.0)
	assert_almost_eq(Settings.sfx_volume, 1.0, 0.001, "over the top clamps")
	_done(title)

func test_resetting_progress_asks_before_it_erases() -> void:
	var title := _title()
	var progress := "user://test_title_progress.json"
	var handle := FileAccess.open(progress, FileAccess.WRITE)
	handle.store_string("{}")
	handle.close()
	title.progress_path = progress
	title.on_reset()
	assert_true(FileAccess.file_exists(progress), "the first press only arms")
	assert_eq(title.reset_armed(), true, "the button is armed")
	title.on_reset()
	assert_true(not FileAccess.file_exists(progress), "the second press erases")
	if FileAccess.file_exists(progress):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(progress))
	_done(title)

func test_a_window_mode_choice_is_saved() -> void:
	var title := _title()
	title.on_window_mode(1)
	assert_eq(Settings.window_mode, "fullscreen", "the mode is recorded")
	var probe := GameSettings.new()
	probe.path = SCRATCH
	probe.load_settings()
	assert_eq(probe.window_mode, "fullscreen", "the mode reached disk")
	probe.free()
	title.on_window_mode(0)
	_done(title)

func test_damage_numbers_toggle_saves() -> void:
	var title := _title()
	title.on_numbers(false)
	assert_true(not Settings.damage_numbers, "numbers off")
	var probe := GameSettings.new()
	probe.path = SCRATCH
	probe.load_settings()
	assert_true(not probe.damage_numbers, "the toggle reached disk")
	probe.free()
	_done(title)

func test_solo_hero_screen_offers_only_play() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var screen: PackedScene = load("res://ui/hero_select.tscn")
	var hero := screen.instantiate() as HeroSelect
	tree.root.add_child(hero)
	hero.set_mode("solo")
	assert_true((hero.get_node("Actions/Play") as Button).visible, "play shown")
	assert_true(not (hero.get_node("Actions/Host") as Button).visible, "host hidden")
	assert_true(not (hero.get_node("Actions/Join") as Button).visible, "join hidden")
	tree.root.remove_child(hero)
	hero.free()

func test_coop_hero_screen_offers_host_and_join() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var screen: PackedScene = load("res://ui/hero_select.tscn")
	var hero := screen.instantiate() as HeroSelect
	tree.root.add_child(hero)
	hero.set_mode("coop")
	assert_true(not (hero.get_node("Actions/Play") as Button).visible, "play hidden")
	assert_true((hero.get_node("Actions/Host") as Button).visible, "host shown")
	assert_true((hero.get_node("Actions/Join") as Button).visible, "join shown")
	tree.root.remove_child(hero)
	hero.free()

func test_the_hero_screen_back_button_asks_for_the_title() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var screen: PackedScene = load("res://ui/hero_select.tscn")
	var hero := screen.instantiate() as HeroSelect
	tree.root.add_child(hero)
	hero.bind(ClassRegistry.load_all("res://classes/classes.json"))
	var asked := [0]
	hero.back_requested.connect(func() -> void: asked[0] += 1)
	(hero.get_node("Actions/Back") as Button).pressed.emit()
	assert_eq(asked[0], 1, "back asks for the title")
	tree.root.remove_child(hero)
	hero.free()

func test_buying_an_upgrade_from_play_saves_the_profile() -> void:
	var title := _title()
	title.progress_path = "user://test_title_shop.json"
	var profile := MetaProgress.new()
	profile.gold = 130
	assert_true(profile.save_to(title.progress_path), "seed profile")
	title.choose("play")
	title.choose("meta")
	assert_true(title._shop.purchase(0), "buy damage")
	assert_true(profile.load_from(title.progress_path), "reload profile")
	assert_eq(profile.gold, 0, "spent gold saved")
	assert_eq(profile.level("Damage"), 1, "level saved")
	title._shop.closed.emit()
	assert_true((title.get_node("PlayMenu") as Control).visible, "Back returns to Play")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(title.progress_path))
	_done(title)

func test_title_history_loads_account_and_character_tabs() -> void:
	var title := _title()
	title.progress_path = "user://test_title_history.json"
	var profile := MetaProgress.new()
	profile.history.record("wizard", true, 45.0, 4, 23, {"kills": 3})
	profile.history.record("cleric", false, 26.0, 2, 6, {"kills": 1})
	assert_true(profile.save_to(title.progress_path), "seed history")
	title.choose("history")
	var history := title._history_screen
	assert_eq(history._values["kills"].text, "4", "account totals are displayed first")
	history.get_node("%Tabs").get_child(1).pressed.emit()
	assert_eq(history._values["kills"].text, "3", "wizard tab shows personal stats")
	history.get_node("%Tabs").get_child(2).pressed.emit()
	assert_eq(history._values["highest_level"].text, "2", "cleric tab shows its own best level")
	history.get_node("%Back").pressed.emit()
	assert_true(title.get_node("Menu").visible, "back returns to the main menu")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(title.progress_path))
	_done(title)
