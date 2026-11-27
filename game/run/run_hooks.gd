extends RefCounted
class_name RunHooks

## The three event-hook scrolls: Reaper's Step, Second Wind and Echo.
##
## The stack is read once in `_init`, so a scroll taken mid-run starts acting
## at the next bind. Repeats keep their own countdowns, so a hit queued
## partway through another's delay still lands on its own schedule.

const REPEAT_DELAY := 0.5

var _blinks: bool = false
var _survives_lethal: bool = false
var _lethal_consumed: bool = false
var _repeat_multiplier: float = 0.0
var _pending: Array[Dictionary] = []

func _init(mods: RunModifiers) -> void:
	_blinks = mods.count("on_kill_blink") > 0
	_survives_lethal = mods.count("survive_lethal") > 0
	# Echo's catalogue row is the only `repeat_damage` entry, so summing the
	# kind reaches the scroll and any runtime-granted repeat through one seam.
	_repeat_multiplier = mods.add_total("repeat_damage")

func on_kill(position: Vector3, cursor: Vector3, blink_distance: float) -> Vector3:
	if not _blinks:
		return position
	var to_cursor := cursor - position
	to_cursor.y = 0.0
	var distance := to_cursor.length()
	if distance <= 0.0:
		return position
	var step := clampf(blink_distance, 0.0, distance)
	var moved := position + to_cursor / distance * step
	moved.y = position.y
	return moved

func consume_lethal() -> bool:
	if not _survives_lethal or _lethal_consumed:
		return false
	_lethal_consumed = true
	return true

func queue_repeat(damage: float) -> void:
	if _repeat_multiplier <= 0.0:
		return
	_pending.append({"damage": damage * _repeat_multiplier, "delay_left": REPEAT_DELAY})

func tick(delta: float) -> Array:
	var landed: Array = []
	var waiting: Array[Dictionary] = []
	for hit in _pending:
		hit["delay_left"] = float(hit["delay_left"]) - delta
		if float(hit["delay_left"]) <= 0.0:
			landed.append(hit["damage"])
		else:
			waiting.append(hit)
	_pending = waiting
	return landed
