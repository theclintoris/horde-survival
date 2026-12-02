extends Node3D
class_name SpellZones

## Timed fields. One node owns every zone the spell emitters place: a `pull`
## field, a `slow` field, the caster's `orbit` ring and a `delayed` strike (a
## telegraph that lands once when its clock runs out). A cast appends a record,
## the run ticks the node with its clamped step, and an expired record takes its
## `ZoneVisual` — or, for the orbit, the body's orbs — with it.
##
## A record is the cast's snapshot, with every number the emitter arm read from
## the kit row:
## `{kind, center, radius, duration, time_left, tick_left, pull, slow, element,
## member, node, follower, damage, crit, ability_id, tint}`.

## One orbit pulse burns everything flat inside the ring. The zone owns the
## clock; `Main` owns the damage seam, so the pulse leaves through this signal
## with the numbers the record carries rather than reaching into the run.
signal area_hit(center: Vector3, radius: float, damage: float, element: String,
		member, crit: bool, ability_id: String)

const TICK := 0.1
const ORBIT_TICK := 0.5
## A `0.1` step five times over is not `0.5` in binary; anything this small is
## float dust from the decrement, not a real remainder.
const CADENCE_EPSILON := 0.000001
## The same dust rule for the promise's own clock: 1.2 s is twelve `0.1` steps
## only in decimal, and the leftover +2.8e-17 must not buy the meteor an extra
## tick. Only a `delayed` record uses this; the pull and the slow keep `<= 0.0`.
const LAND_EPSILON := 0.000001
## The four-orb ring is the same on and off, so the release finds the nodes the
## add built.
const ORBIT_COUNT := 4

var _records: Array[Dictionary] = []
var arena_span := Torus.SPAN

func rebase(shift: Vector3) -> void:
	for record in _records:
		record["center"] += shift
		var node := record.get("node") as Node3D
		if is_instance_valid(node):
			node.position += shift

func add(kind: String, data: Dictionary) -> void:
	var duration := maxf(float(data.get("time_left", 0.0)), 0.0)
	if duration <= 0.0:
		return
	var radius := maxf(float(data.get("radius", 0.0)), 0.0)
	var center: Vector3 = data.get("center", Vector3.ZERO)
	var tint: Color = data.get("tint", Color.WHITE)
	if kind == "orbit":
		# The ring draws on the caster's rig, not on the ground, so an orbit
		# owns no `ZoneVisual` and leaves `node` null: the orbs are the picture
		# and the record is their clock and their hit.
		var follower := data.get("follower", null) as Node3D
		_set_orbit(follower, radius, tint, true)
		var orbit := {
			"kind": kind,
			"center": center,
			"radius": radius,
			"duration": duration,
			"time_left": duration,
			"tick_left": ORBIT_TICK,
			"pull": 0.0,
			"slow": 0.0,
			"element": str(data.get("element", "")),
			"member": data.get("member", null),
			"node": null,
			"follower": follower,
			"damage": float(data.get("damage", 0.0)),
			"crit": bool(data.get("crit", false)),
			"ability_id": str(data.get("ability_id", "")),
			"tint": tint,
		}
		_follow_center(orbit)
		_records.append(orbit)
		return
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
		"follower": null,
		"damage": float(data.get("damage", 0.0)),
		"crit": bool(data.get("crit", false)),
		"ability_id": str(data.get("ability_id", "")),
		"tint": tint,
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
		# The orbit is centred on its caster, not on a ground point: re-read the
		# body before the clock advances, so this tick's pulse lands where the
		# body stands now. A freed follower keeps the last centre it had.
		if str(record["kind"]) == "orbit":
			_follow_center(record)
		elif str(record["kind"]) == "delayed":
			# Before ageing, so the telegraph's ramp reads the promise's own
			# clock and is nearly full on the tick that lands it.
			var telegraph := record.get("node") as ZoneVisual
			if is_instance_valid(telegraph):
				telegraph.set_urgency(1.0 - float(record["time_left"])
						/ float(record["duration"]))
		record["time_left"] = float(record["time_left"]) - step
		var expired := float(record["time_left"]) <= 0.0
		if not expired and str(record["kind"]) == "delayed":
			# 1.2 s is not a whole number of 0.1 s steps in binary: twelve
			# subtractions leave +2.8e-17. The promise lands on that dust, on
			# the twelfth step, not one tick later.
			expired = float(record["time_left"]) <= LAND_EPSILON
		if expired:
			# A delayed strike lands once, here, before the visual is released.
			# The generic pulse loop never sees it: the record is removed below.
			if str(record["kind"]) == "delayed":
				_land(record)
			_release(record, i)
			_records.remove_at(i)
	_apply_slow(enemies)
	for record in _records:
		# The orbit pulses on its own half-second clock and asks `Main` for the
		# hit; every other field is a `TICK` pulse resolved here.
		if str(record["kind"]) == "orbit":
			_tick_orbit(record, step)
			continue
		_tick_pulse(record, step, enemies)
		var visual := record.get("node") as ZoneVisual
		if is_instance_valid(visual):
			visual.tick(step, clampf(float(record["time_left"]) / float(record["duration"]),
					0.0, 1.0))

## Puts the record's centre on the follower's feet. A body inside the tree has a
## world position; a body outside it (a hand-built fixture) still has a local
## one. Both are feet-height, and the hit test is flat, so height never matters.
## A freed follower is ignored rather than crashing: the record keeps the last
## centre it could read.
func _follow_center(record: Dictionary) -> void:
	var follower_ref: Variant = record.get("follower")
	if not is_instance_valid(follower_ref):
		return
	var follower := follower_ref as Node3D
	if follower == null:
		return
	record["center"] = follower.global_position if follower.is_inside_tree() else follower.position

## Turns the body's orb ring on or off. Only the owner of a live rig can show
## the ring; a missing body or a body without a rig is left alone. The same
## radius and orb count are used both ways, so the release finds the same nodes
## the add laid out.
func _set_orbit(follower: Node3D, radius: float, tint: Color, on: bool) -> void:
	if not is_instance_valid(follower):
		return
	var body := follower as Wizard
	if body == null or body.rig == null:
		return
	body.rig.set_orbit(radius, ORBIT_COUNT, tint, on)

## One orbit pulse: the clock is the same decrement-then-reset the ground fields
## use, but a full `ORBIT_TICK` is paid back, not `TICK`. A 0.1 s step cannot land
## exactly on 0.5 s in binary — five subtractions leave ~2.8e-17 — so dust within
## `CADENCE_EPSILON` counts as zero, and a real overshoot (a clamped long frame)
## is carried into the reset so the cadence stays exact over a run. The pulse
## itself leaves through `area_hit`; the zone never reaches into `Main` to
## resolve damage.
func _tick_orbit(record: Dictionary, step: float) -> void:
	var left := float(record["tick_left"]) - step
	record["tick_left"] = left
	if left > CADENCE_EPSILON:
		return
	record["tick_left"] = ORBIT_TICK + minf(left, 0.0)
	var center: Vector3 = record["center"]
	area_hit.emit(center, float(record["radius"]), float(record["damage"]),
			str(record["element"]), record["member"], bool(record["crit"]), str(record["ability_id"]))

## The delayed strike's one hit. The promise stored its centre, radius, damage
## and caster when it was cast, and the land re-reads none of them: a body that
## walked in during the delay is caught on the promised ground, and one that
## walked out escapes. It leaves through the same `area_hit` seam an orbit pulse
## uses, so `Main` owns the damage. `clear()` never calls this, and `tick`
## removes the record in the same pass, so no second land can follow.
func _land(record: Dictionary) -> void:
	var center: Vector3 = record["center"]
	area_hit.emit(center, float(record["radius"]), float(record["damage"]),
			str(record["element"]), record["member"], bool(record["crit"]), str(record["ability_id"]))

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
			var offset := Torus.wrap_point(at - center, arena_span)
			var flat := Vector3(offset.x, 0.0, offset.z)
			if flat.length() <= float(record["radius"]):
				scale = minf(scale, 1.0 - float(record["slow"]))
		# A body already at full speed is left alone: the reset pass runs every
		# tick even with no fields, and this keeps that pass free.
		if not is_equal_approx(foe.speed_scale, scale):
			foe.speed_scale = scale

## The countdown is a full `TICK` after a pulse, so a long frame buys exactly one
## pulse and cannot pay the missed crossings back as a burst. A delayed strike is
## not a pulse at all: it owns its whole clock in `tick`'s expiry branch, so this
## path returns without spending its `tick_left`.
func _tick_pulse(record: Dictionary, step: float, enemies: Array) -> void:
	if str(record["kind"]) == "delayed":
		return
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
		var offset := Torus.wrap_point(at - center, arena_span)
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

## Takes a record out of the world. An orbit owns no node: its picture is the
## body's orb ring, and the ring goes dark only when no other live orbit record
## still follows the same body. Two live orbits on one caster is not reachable
## today — `Aspects.MULTICAST_EMITTERS` excludes orbit and the deck only offers
## the row's aspects — so the overlap is defensive for a future aspect change in
## which N records would follow one body; the guard additionally keeps the orbs
## lit while another orbit lives. `index` is the record's own slot in `_records`
## — it is still there during `tick`'s release and during `clear()` — so the scan
## can skip it without comparing dictionaries.
func _release(record: Dictionary, index: int) -> void:
	if str(record["kind"]) == "orbit":
		var follower := record.get("follower") as Node3D
		# A freed follower has nothing left to hide; a live one keeps the orbs
		# while another orbit record still follows it.
		if is_instance_valid(follower) and not _orbit_still_live(follower, index):
			var tint: Color = record.get("tint", Color.WHITE)
			_set_orbit(follower, float(record["radius"]), tint, false)
	var visual := record.get("node") as ZoneVisual
	if is_instance_valid(visual):
		visual.queue_free()

## True while another orbit record still follows `follower`. `ending` is the
## index of the record being released, which is still present in `_records`.
func _orbit_still_live(follower: Node3D, ending: int) -> bool:
	for i in range(_records.size()):
		if i == ending:
			continue
		var entry := _records[i]
		if str(entry["kind"]) != "orbit":
			continue
		if entry.get("follower") == follower:
			return true
	return false

func count() -> int:
	return _records.size()

## The stored record, by reference: the tests read the numbers the cast actually
## used (`kind`, `radius`, `time_left`). Order is insertion order and stays
## stable as records expire, because removals walk backwards.
func record(index: int) -> Dictionary:
	if index < 0 or index >= _records.size():
		return {}
	return _records[index]

## A restart leaves no field behind. Release in reverse and remove each record as
## it goes, exactly as `tick` does: the last record processed for a follower is
## then the only one in `_records`, so the shared-orb guard hides its ring once.
## Releasing forwards into the still-populated list would see itself in a later
## slot on every pass and never hide anything.
func clear() -> void:
	for i in range(_records.size() - 1, -1, -1):
		_release(_records[i], i)
		_records.remove_at(i)
