extends Node
class_name GameSettings

## The title screen's memory: the options a player sets once and expects to find
## again, plus the play mode the title hands to the run scene.
##
## The play mode is deliberately not persisted. It is an instruction for the next
## scene change ("solo" or "coop"), not a preference, and writing it to disk would
## make a co-op choice leak into a later solo launch.
##
## `load_from` never throws and never leaves a half-applied file: a value of the
## wrong type or an unknown window mode is reported as a failed load, the field
## keeps its default, and every valid field still applies. Parsing goes through
## `JSON.new().parse()` because `JSON.parse_string` pushes an `ERROR:` line on
## garbage, and this project treats any `ERROR:` output as a failed run.

const PATH := "user://settings.json"
const WINDOW_MODES := ["windowed", "fullscreen"]

var mode := "solo"
var path := PATH

var window_mode := "windowed"
var music_volume := 0.7
var sfx_volume := 0.8
var damage_numbers := true

func save() -> bool:
	return save_to(path)

## The file the autoload reads and writes; tests point it at a scratch path so a
## run never edits the player's real options.
func load_settings() -> bool:
	return load_from(path)

func save_to(path := PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data()))
	file.close()
	return true

func load_from(path := PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	var row: Dictionary = json.data
	var clean := true
	if row.has("window_mode"):
		var value := str(row["window_mode"])
		if WINDOW_MODES.has(value):
			window_mode = value
		else:
			clean = false
	if row.has("music_volume"):
		var value = row["music_volume"]
		if _is_number(value):
			music_volume = clampf(float(value), 0.0, 1.0)
		else:
			clean = false
	if row.has("sfx_volume"):
		var value = row["sfx_volume"]
		if _is_number(value):
			sfx_volume = clampf(float(value), 0.0, 1.0)
		else:
			clean = false
	if row.has("damage_numbers"):
		var value = row["damage_numbers"]
		if value is bool:
			damage_numbers = value
		else:
			clean = false
	return clean

## Only the two volume fields are settable this way: both sliders clamp to 0..1
## and nothing else in the file has a numeric range.
func set_volume(key: String, value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	match key:
		"music_volume":
			music_volume = clamped
		"sfx_volume":
			sfx_volume = clamped

func data() -> Dictionary:
	return {
		"window_mode": window_mode,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"damage_numbers": damage_numbers,
	}

func _is_number(value) -> bool:
	return value is float or value is int
