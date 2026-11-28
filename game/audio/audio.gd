class_name AudioDirector
extends Node

## Everything the game plays goes through here: one bus pair, one fixed trim, a
## small pool of players so a fast weapon never starves a cue, and a music
## player that keeps its stream across a scene reload.
##
## The user sliders are gain on top of the fixed trim, never instead of it. That
## keeps the mix's balance intact while the player moves both faders.

const MUSIC_BUS := &"Music"
const SFX_BUS := &"SFX"
const MASTER_BUS := &"Master"
## Fixed headroom per bus. A slider at full is unity gain times this trim.
const TRIM := {&"Music": -6.0, &"SFX": -3.0}
const SILENT := -80.0
const POOL_SIZE := 12
const MUSIC_CUE := "ambient_bed"
const HISTORY_LIMIT := 32

const SFX_ROOT := "res://audio/sfx/"
const MUSIC_ROOT := "res://audio/music/"

var _pool: Array[AudioStreamPlayer] = []
var _next_player := 0
var _cache: Dictionary = {}
var _gaps: Dictionary = {}
var music_player: AudioStreamPlayer = null
## The cue ids played, newest last. A test reads this to prove a seam fires.
var history: Array[String] = []
var _music_duck := 0.0
var _music_started := false

func _ready() -> void:
	_ensure()

## Builds the buses, the pool and the gains if they do not exist yet. The
## autoload's `_ready` lands after a `--script` run has already started its
## tests, so every entry point calls this rather than assuming a frame passed.
func _ensure() -> void:
	_ensure_buses()
	if _pool.is_empty():
		_build_pool()
	_apply_from_settings()

## Releases every stream the director holds. Tests call this before quit so
## the suite process exits without reporting resources still in use.
func shutdown() -> void:
	stop_music()
	if music_player != null and is_instance_valid(music_player):
		music_player.stop()
		music_player.stream = null
		music_player.free()
	music_player = null
	for player in _pool:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
			player.free()
	_pool.clear()
	_cache.clear()

func apply_settings() -> void:
	_apply_from_settings()

# --------------------------------------------------------------------------
# buses and volume
# --------------------------------------------------------------------------


func _ensure_buses() -> void:
	for bus in [MUSIC_BUS, SFX_BUS]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var index := AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, MASTER_BUS)
			AudioServer.set_bus_volume_db(index, float(TRIM[bus]))

func volume_for(bus: StringName, value: float) -> float:
	if value <= 0.0:
		return SILENT
	return float(TRIM.get(bus, 0.0)) + float(linear_to_db(clampf(value, 0.0, 1.0)))

func set_music_volume(value: float) -> void:
	_set_bus_gain(MUSIC_BUS, value)

func set_sfx_volume(value: float) -> void:
	_set_bus_gain(SFX_BUS, value)

func _set_bus_gain(bus: StringName, value: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	var db := volume_for(bus, value)
	if bus == MUSIC_BUS:
		db -= _music_duck
	AudioServer.set_bus_volume_db(index, db)

## Lowers the bed without touching the slider's stored value.
func set_music_duck(db: float) -> void:
	_music_duck = maxf(0.0, db)
	_apply_from_settings()

func _apply_from_settings() -> void:
	# A `--script` run reaches here before the autoload is inside the tree, so an
	# absolute "/root/Settings" lookup would fail; ask the loop for root instead.
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null:
		return
	var settings := loop.root.get_node_or_null("Settings")
	if settings == null:
		return
	set_music_volume(float(settings.get("music_volume")))
	set_sfx_volume(float(settings.get("sfx_volume")))

# --------------------------------------------------------------------------
# playing
# --------------------------------------------------------------------------


func _build_pool() -> void:
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.name = "Pool%d" % i
		player.bus = SFX_BUS
		add_child(player)
		_pool.append(player)
	music_player = AudioStreamPlayer.new()
	music_player.name = "Music"
	music_player.bus = MUSIC_BUS
	add_child(music_player)

func has_cue(id: String) -> bool:
	return _stream(id) != null

## Plays a cue on the SFX bus. Returns the player used, or null for an unknown
## id (a missing file is a silent asset, not a crash).
func play(id: String, pitch: float = 1.0, volume_db: float = 0.0) -> AudioStreamPlayer:
	_ensure()
	var stream := _stream(id)
	if stream == null:
		return null
	var player := _pool[_next_player]
	_next_player = (_next_player + 1) % _pool.size()
	player.stream = stream
	player.pitch_scale = maxf(0.05, pitch)
	player.volume_db = volume_db
	# A cue asked for before the autoload joins the tree is recorded but not
	# started; Godot refuses playback from outside the tree and the request is
	# not worth an error line in a headless run.
	if player.is_inside_tree() and not _silent_audio():
		player.play()
	record(id)
	return player

## Same as `play`, but refuses to fire again inside `min_gap` seconds. A weapon
## that hits a crowd must not stack twenty copies of the same clack.
func play_cue(id: String, min_gap: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	_ensure()
	var now := float(Time.get_ticks_msec()) / 1000.0
	if min_gap > 0.0 and _gaps.has(id) and now - float(_gaps[id]) < min_gap:
		return null
	_gaps[id] = now
	return play(id, pitch)

func record(id: String) -> void:
	history.append(id)
	if history.size() > HISTORY_LIMIT:
		history = history.slice(history.size() - HISTORY_LIMIT)

func start_music(id: String = MUSIC_CUE) -> void:
	_ensure()
	if music_player == null:
		return
	if _music_started:
		# A scene reload must not restart the bed; the stream is already right.
		# The cue is still recorded, so a caller can tell the bed was wanted.
		record(id)
		return
	var stream := _stream(id, MUSIC_ROOT, ".ogg")
	if stream == null:
		return
	music_player.stream = stream
	_music_started = true
	if music_player.is_inside_tree() and not _silent_audio():
		music_player.play()
	record(id)

func stop_music() -> void:
	_ensure()
	_music_started = false
	if music_player != null:
		music_player.stop()

func music_playing() -> bool:
	if _silent_audio():
		return _music_started
	return music_player != null and music_player.playing

## Headless runs have no mixer, and a playback started under the Dummy driver is
## never released - the engine then reports it as leaked at exit. The cue is
## still recorded and the player still carries its stream and bus.
func _silent_audio() -> bool:
	return DisplayServer.get_name() == "headless"

# --------------------------------------------------------------------------
# assets
# --------------------------------------------------------------------------


func _stream(id: String, root_path: String = SFX_ROOT, extension: String = ".wav") -> AudioStream:
	if _cache.has(id):
		return _cache[id]
	var path := root_path + id + extension
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	_cache[id] = stream
	return stream
