class_name Reliquary
extends RefCounted

## The reliquary objective: stand on the spot for twenty seconds without
## leaving. The run's host owns the trigger and feeds `hold` while the player
## is inside; this object only tracks the clock and announces the result.
##
## It holds no node, so the host can own it through the scene tree as a plain
## `RefCounted` and the tests never need a running scene.

signal opened

const HOLD_SECONDS := 20.0

var origin := Vector3.ZERO

var _held := 0.0
var _active := false
var _open := false

func begin(origin: Vector3) -> void:
	self.origin = origin
	_held = 0.0
	_active = true
	_open = false

func hold(delta: float) -> void:
	if not _active or _open:
		return
	_held += delta
	if _held >= HOLD_SECONDS:
		_held = HOLD_SECONDS
		_open = true
		opened.emit()

func interrupt() -> void:
	_held = 0.0

func progress() -> float:
	return clampf(_held / HOLD_SECONDS, 0.0, 1.0)

func is_open() -> bool:
	return _open
