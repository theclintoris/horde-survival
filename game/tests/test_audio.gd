extends TestCase

## The audio director: the two buses and their fixed trim, the player pool and
## the throttle, the music that must survive a scene reload, and the promise
## that every ability in the game has a cue on disk.

const ABILITY_IDS := [
	"arcane_bolt", "arcane_blast", "mana_lance", "gravity_well", "blink",
	"ward", "sigil", "arcane_orbit", "time_warp", "meteor",
	"mace", "mend", "zeal", "swiftness", "warding_light",
	"hymn_of_renewal", "sanctuary", "consecration", "absolution",
]
const SHARED_CUES := [
	"hit", "crit", "player_hurt", "gem_pickup", "level_up", "card_pick",
	"run_survived", "run_fell", "boss_spawn", "ui_click",
]

## A director attached to the running scene tree. The real autoload is not inside
## the tree yet while a `--script` suite is still initialising, and Godot refuses
## to play audio from outside it.
var _built: AudioDirector = null

func _audio() -> AudioDirector:
	if is_instance_valid(_built):
		_built.get_parent().remove_child(_built)
		_built.free()
	var tree := Engine.get_main_loop() as SceneTree
	_built = AudioDirector.new()
	_built.name = "TestAudio"
	tree.root.add_child(_built)
	return _built

## A fresh player per test, so a throttle set in one test cannot decide another.
func _fresh_audio() -> AudioDirector:
	return _audio()

func test_the_buses_exist_and_route_to_master() -> void:
	assert_true(AudioServer.get_bus_index("Music") >= 0, "music bus")
	assert_true(AudioServer.get_bus_index("SFX") >= 0, "sfx bus")
	var music := AudioServer.get_bus_index("Music")
	var sfx := AudioServer.get_bus_index("SFX")
	assert_eq(AudioServer.get_bus_send(music), "Master", "music sends to master")
	assert_eq(AudioServer.get_bus_send(sfx), "Master", "sfx sends to master")

func test_the_slider_is_gain_on_top_of_the_fixed_trim() -> void:
	var audio := _audio()
	assert_almost_eq(audio.volume_for(&"SFX", 1.0), -3.0, 0.01, "sfx trim at full")
	assert_almost_eq(audio.volume_for(&"Music", 1.0), -6.0, 0.01, "music trim at full")
	assert_almost_eq(audio.volume_for(&"SFX", 0.0), -80.0, 0.01, "a fader at zero is silence")
	assert_almost_eq(audio.volume_for(&"SFX", 0.5), -3.0 + linear_to_db(0.5), 0.01, "half gain")

func test_a_known_cue_plays_on_the_sfx_bus() -> void:
	var audio := _audio()
	var player := audio.play("mace")
	assert_true(player != null, "the mace has a sound")
	if player != null:
		assert_eq(player.bus, "SFX", "the cue lands on the sfx bus")

func test_an_unknown_cue_is_silent_not_a_crash() -> void:
	var audio := _audio()
	assert_true(audio.play("not_a_sound") == null, "an unknown id plays nothing")

func test_a_throttled_cue_does_not_stack() -> void:
	var audio := _audio()
	assert_true(audio.play_cue("gem_pickup", 0.5) != null, "the first gem chirps")
	assert_true(audio.play_cue("gem_pickup", 0.5) == null, "the second is swallowed")
	audio.play("hit")

func test_the_bed_streams_and_a_second_start_keeps_it() -> void:
	var audio := _audio()
	# Playback needs a live tree, and a `--script` run is still initialising the
	# root window when `_initialize` calls the tests; one frame makes it live.
	await (Engine.get_main_loop() as SceneTree).process_frame
	audio.start_music()
	assert_eq(audio.music_playing(), true, "the bed is playing")
	var player := audio.music_player
	audio.start_music()
	assert_true(player == audio.music_player, "the player is not rebuilt")
	assert_eq(audio.music_player.bus, "Music", "the bed lives on the music bus")

func test_every_ability_and_shared_cue_has_audio() -> void:
	var audio := _audio()
	var missing: Array[String] = []
	for id in ABILITY_IDS:
		if not audio.has_cue(id):
			missing.append(id)
	for id in SHARED_CUES:
		if not audio.has_cue(id):
			missing.append(id)
	assert_eq(missing, [], "every cue resolves to a file")
