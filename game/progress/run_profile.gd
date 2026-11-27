extends RefCounted
class_name RunProfile

## The player's effective stats for one run, derived from the scroll stack.
##
## `bind()` stores the wizard's shipped bases (100.0 health, 5.0 speed) and the
## `RunModifiers` collected so far. Everything is computed on read, so a scroll
## granted mid-run is visible without rebuilding the profile.
##
## A profile used before `bind()` never crashes: `max_hp()` and `move_speed()`
## return 0.0, while `gold_multiplier()` and `damage_taken()` return 1.0.

const BULWARK_THRESHOLD := 0.5

var _base_hp := 0.0
var _base_speed := 0.0
var _mods: RunModifiers = null

func bind(base_hp: float, base_speed: float, mods: RunModifiers) -> void:
	_base_hp = base_hp
	_base_speed = base_speed
	_mods = mods

func max_hp() -> float:
	if _mods == null:
		return 0.0
	# Glass Cannon prints its health cost as an extra row field rather than as
	# a `hp_mult` entry, so it must be read through `value_of`; any other
	# granted multipliers still stack on top of it.
	return _base_hp * _mods.value_of("glass_cannon", "hp_mult", 1.0) * _mods.mult("hp_mult")

func move_speed() -> float:
	if _mods == null:
		return 0.0
	# Hunger prints its speed cost as `speed_mult`; runtime entries stack on top.
	return _base_speed * _mods.value_of("hunger", "speed_mult", 1.0) * _mods.mult("speed_mult")

func gold_multiplier() -> float:
	if _mods == null:
		return 1.0
	return _mods.mult("gold_mult")

func damage_taken(hp_fraction: float) -> float:
	# Bulwark only applies strictly below half health; exactly half is not
	# "below half", so an `<=` comparison here would be wrong.
	if hp_fraction < BULWARK_THRESHOLD and _mods != null:
		return clampf(1.0 - _mods.add_total("damage_reduction_below_half"), 0.0, 1.0)
	return 1.0
