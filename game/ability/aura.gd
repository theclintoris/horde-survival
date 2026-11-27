extends RefCounted
class_name Aura

## Persistent flat (XZ) radius used by the `aura` emitter: on every interval it
## hands back the targets inside `radius` so the caller can re-apply its effect.
## Y is ignored so a target directly overhead is still inside the radius.
## `position` is used rather than `global_position` because callers (and tests)
## hand in unparented nodes.
var _radius := 0.0
var _interval := 1.0
var _elapsed := 0.0
var _pulses := 0

func configure(radius: float, interval: float) -> void:
	_radius = maxf(radius, 0.0)
	_interval = maxf(interval, 0.001)
	_elapsed = 0.0
	_pulses = 0

func tick(delta: float, center: Vector3, targets: Array) -> Array:
	_elapsed += delta
	if _elapsed < _interval:
		return []
	# At most one pulse per call: a frame longer than the interval still pulses
	# once, and only one interval is charged, so the remainder carries forward.
	_elapsed -= _interval
	_pulses += 1
	var found: Array = []
	for target in targets:
		if not (target is Node3D) or target.is_queued_for_deletion():
			continue
		var offset: Vector3 = target.position - center
		offset.y = 0.0
		if offset.length() <= _radius:
			found.append(target)
	return found

func pulses() -> int:
	return _pulses
