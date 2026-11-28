extends Node3D
class_name SpellZones

## Timed ground fields. One node owns every zone the spell emitters place: a
## `pull` field today and the slow field Task 9 adds. A cast appends a record,
## the run ticks the node with its clamped step, and an expired record takes its
## `ZoneVisual` with it.
##
## A record is the cast's snapshot, with every number the emitter arm read from
## the kit row:
## `{kind, center, radius, duration, time_left, tick_left, pull, element, member,
## node}`.

const TICK := 0.1

var _records: Array[Dictionary] = []

func add(kind: String, data: Dictionary) -> void:
	var duration := maxf(float(data.get("time_left", 0.0)), 0.0)
	if duration <= 0.0:
		return
	var radius := maxf(float(data.get("radius", 0.0)), 0.0)
	var center: Vector3 = data.get("center", Vector3.ZERO)
	var tint: Color = data.get("tint", Color.WHITE)
	var visual := ZoneVisual.new()
	visual.configure(radius, duration, tint)
	add_child(visual)
	# Main lives at the world origin, so the emission's point is the node's
	# position; the pull itself still measures with the torus wrap.
	visual.position = center
	_records.append({
		"kind": kind,
		"center": center,
		"radius": radius,
		"duration": duration,
		"time_left": duration,
		"tick_left": TICK,
		"pull": float(data.get("pull", 0.0)),
		"element": str(data.get("element", "")),
		"member": data.get("member", null),
		"node": visual,
	})

## One clamped step: age every field, pulse it at most once on this call, and
## free the ones whose clock has emptied. `bodies` is kept for Task 9's slow
## field (the pull only moves foes); both arrays arrive from the run, so the
## zone logic never reaches into `Main`.
func tick(delta: float, enemies: Array, bodies: Array) -> void:
	if _records.is_empty():
		return
	var step := minf(delta, RunClock.MAX_STEP)
	for i in range(_records.size() - 1, -1, -1):
		var record := _records[i]
		record["time_left"] = float(record["time_left"]) - step
		if float(record["time_left"]) <= 0.0:
			_release(record)
			_records.remove_at(i)
			continue
		_tick_pulse(record, step, enemies)
		var visual := record.get("node") as ZoneVisual
		if is_instance_valid(visual):
			visual.tick(step, clampf(float(record["time_left"]) / float(record["duration"]),
					0.0, 1.0))

## The countdown is a full `TICK` after a pulse, so a long frame buys exactly one
## pulse and cannot pay the missed crossings back as a burst.
func _tick_pulse(record: Dictionary, step: float, enemies: Array) -> void:
	record["tick_left"] = float(record["tick_left"]) - step
	if float(record["tick_left"]) > 0.0:
		return
	record["tick_left"] = TICK
	if str(record["kind"]) == "pull":
		_pull(record, enemies)

## One pulse of the well: every foe inside the radius steps toward the centre at
## `pull` metres per second for one tick. The travel is capped by the distance
## left, so a body can reach the middle but never overshoot it and oscillate.
## The offset goes through the torus wrap, which is the run's containment idiom
## at the world seam, and only the flat (XZ) part moves.
func _pull(record: Dictionary, enemies: Array) -> void:
	var pull := float(record["pull"])
	if pull <= 0.0:
		return
	var center: Vector3 = record["center"]
	var radius := float(record["radius"])
	for body in enemies:
		var foe := body as Enemy
		if foe == null or foe.is_queued_for_deletion():
			continue
		var in_tree := foe.is_inside_tree()
		var at := foe.global_position if in_tree else foe.position
		var offset := Torus.wrap_point(at - center)
		# The well is flat: the offset keeps the torus wrap on XZ, and the pull
		# subtracts only from those axes, so the body's ground height is its own.
		var flat := Vector3(offset.x, 0.0, offset.z)
		var distance := flat.length()
		if distance > radius or distance <= 0.0:
			continue
		var travel := minf(pull * TICK, distance)
		var moved := at - flat.normalized() * travel
		if in_tree:
			foe.global_position = moved
		else:
			foe.position = moved

func _release(record: Dictionary) -> void:
	var visual := record.get("node") as ZoneVisual
	if is_instance_valid(visual):
		visual.queue_free()

func count() -> int:
	return _records.size()

## The stored record, by reference: the tests read the numbers the cast actually
## used (`kind`, `radius`, `time_left`). Order is insertion order and stays
## stable as records expire, because removals walk backwards.
func record(index: int) -> Dictionary:
	if index < 0 or index >= _records.size():
		return {}
	return _records[index]

## A restart leaves no field behind.
func clear() -> void:
	for entry in _records:
		_release(entry)
	_records.clear()
