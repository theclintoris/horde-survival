extends TestCase

## The settings file is the title screen's memory. These tests pin what a player
## gets when the file is missing, present, or hostile — the game must boot on
## defaults in every case.

const TEMP := "user://test_settings.json"

func _fresh() -> GameSettings:
	_remove()
	return GameSettings.new()

func _remove() -> void:
	if FileAccess.file_exists(TEMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP))

func test_missing_file_leaves_the_defaults() -> void:
	var settings := _fresh()
	assert_true(not settings.load_from(TEMP), "a missing file is reported")
	assert_eq(settings.window_mode, "windowed", "windowed by default")
	assert_almost_eq(settings.music_volume, 0.7, 0.001, "music default")
	assert_almost_eq(settings.sfx_volume, 0.8, 0.001, "sfx default")
	assert_true(settings.damage_numbers, "numbers on by default")
	settings.free()

func test_a_saved_file_reads_back() -> void:
	var settings := _fresh()
	settings.window_mode = "fullscreen"
	settings.music_volume = 0.25
	settings.sfx_volume = 0.5
	settings.damage_numbers = false
	assert_true(settings.save_to(TEMP), "save succeeds")
	var loaded := GameSettings.new()
	assert_true(loaded.load_from(TEMP), "load succeeds")
	assert_eq(loaded.window_mode, "fullscreen", "window mode survived")
	assert_almost_eq(loaded.music_volume, 0.25, 0.001, "music survived")
	assert_almost_eq(loaded.sfx_volume, 0.5, 0.001, "sfx survived")
	assert_true(not loaded.damage_numbers, "numbers survived")
	settings.free()
	loaded.free()
	_remove()

func test_volumes_clamp_to_the_unit_range() -> void:
	var settings := _fresh()
	settings.set_volume("music_volume", 2.0)
	assert_almost_eq(settings.music_volume, 1.0, 0.001, "over one clamps")
	settings.set_volume("music_volume", -1.0)
	assert_almost_eq(settings.music_volume, 0.0, 0.001, "under zero clamps")
	settings.free()

func test_a_hostile_file_keeps_the_defaults() -> void:
	var file := FileAccess.open(TEMP, FileAccess.WRITE)
	file.store_string('{"music_volume": "loud", "damage_numbers": 7}')
	file.close()
	var settings := _fresh()
	assert_true(not settings.load_from(TEMP), "a malformed value is reported")
	assert_almost_eq(settings.music_volume, 0.7, 0.001, "bad float keeps the default")
	assert_true(settings.damage_numbers, "bad bool keeps the default")
	settings.free()
	_remove()

func test_an_unknown_window_mode_keeps_the_default() -> void:
	var file := FileAccess.open(TEMP, FileAccess.WRITE)
	file.store_string('{"window_mode": "cinema"}')
	file.close()
	var settings := _fresh()
	assert_true(not settings.load_from(TEMP), "unknown mode is reported")
	assert_eq(settings.window_mode, "windowed", "unknown mode does not stick")
	settings.free()
	_remove()

func test_the_requested_mode_is_not_persisted() -> void:
	var settings := _fresh()
	settings.mode = "coop"
	settings.save_to(TEMP)
	var text := FileAccess.get_file_as_string(TEMP)
	assert_true(not text.contains("coop"), "the play mode never reaches disk")
	settings.free()
	_remove()
