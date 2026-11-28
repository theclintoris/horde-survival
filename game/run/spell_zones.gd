extends Node3D
class_name SpellZones

## Timed ground fields. One node owns every zone the spell emitters place: a
## `pull` field and a `slow` field today. A cast appends a record, the run ticks
## the node with its clamped step, and an expired record takes its `ZoneVisual`
## with it.
##
## A record is the cast's snapshot, with every number the emitter arm read from
## the kit row:
## `{kind, center, radius, duration, time_left, tick_left, pull, slow, element,
## member, node}`.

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
	visual.configure(radius, duration, tint, kind)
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
		"slow": float(data.get("slow", 0.0)),
		"element": str(data.get("element", "")),
		"member": data.get("member", null),
		"node": visual,
	})

## One clamped step: age every field, free the ones whose clock has emptied,
## recompute the slow from what is left, then pulse the survivors.
##
## The order is load-bearing. A field that expires on this call must stop slowing
## before the step ends, and the recompute must run even when the list is now
## empty: the early return that used to stand here would leave the last field's
## cut on every body it held, forever. `enemies` is the horde (`bodies` is the
## party, which neither field acts on today).
func tick(delta: float, enemies: Array, bodies: Array) -> void:
	var step := minf(delta, RunClock.MAX_STEP)
	for i in range(_records.size() - 1, -1, -1):
		var record := _records[i]
		record["time_left"] = float(record["time_left"]) - step
		if float(record["time_left"]) <= 0.0:
			_release(record)
			_records.remove_at(i)
	_apply_slow(enemies)
	for record in _records:
		_tick_pulse(record, step, enemies)
		var visual := record.get("node") as ZoneVisual
		if is_instance_valid(visual):
			visual.tick(step, clampf(float(record["time_left"]) / float(record["duration"]),
					0.0, 1.0))

## The slow is recomputed from 1.0 on every tick, never accumulated: a body that
## leaves a field, or whose field expired, is back at full speed on this very
## tick. Each field it stands in takes its cut and the strongest wins, so two
## overlapping fields cannot stack past the deeper one. The radius is inclusive,
## measured with the same torus wrap as the pull.
func _apply_slow(enemies: Array) -> void:
	for body in enemies:
		var foe := body as Enemy
		if foe == null or foe.is_queued_for_deletion():
			continue
		var scale := 1.0
		for record in _records:
			if str(record["kind"]) != "slow":
				continue
			var at := foe.global_position if foe.is_inside_tree() else foe.position
			var center: Vector3 = record["center"]
			var offset := Torus.wrap_point(at - center)
			var flat := Vector3(offset.x, 0.0, offset.z)
			if flat.length() <= float(record["radius"]):
				scale = minf(scale, 1.0 - float(record["slow"]))
		# A body already at full speed is left alone: the reset pass runs every
		# tick even with no fields, and this keeps that pass free.
		if not is_equal_approx(foe.speed_scale, scale):
			foe.speed_scale = scale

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
