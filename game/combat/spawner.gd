extends Node
class_name Spawner

signal enemy_died(position: Vector3, xp_value: float)
signal status_damage(position: Vector3, amount: float, status: String)
signal projectile_launched(origin: Vector3, aim: Vector3, style: String)

const ALIVE_AT_MINUTE_ONE := 10
const RAMP_HOLD_MINUTES := 2.0
const FILL_SECONDS := 20.0
## `ramp_room` shifts by the minute, so a wild minute is capped before the shift
## can overflow the int.
const RAMP_MAX_STEPS := 8
const KILL_WEIGHT := 1.2
const MAX_PER_CALL := 30
const SPAWN_RADIUS := 22.0
const STRAGGLER_DISTANCE := 29.0
const SPAWN_INTERVAL := 0.25
const ELITE_MINUTE := 6.0
const ELITE_SHARE := 1.0 / 12.0
const ELEMENTS: Array[String] = ["Fire", "Water", "Lightning", "Poison", "Acid", "Ice", "Light", "Death"]

## The field only ever holds this many bodies, and each body is handed its own
## bearing around the player, so a batch forms a ring rather than queueing in one
## lane and 240 reads as a crowd without paying for the extra physics. The
## benchmark measured 325 fps at 240 bodies (and 188 at 300). Tests that want no
## spawning set this to 0; NO_CAP removes the ceiling.
const NO_CAP := -1
const DEFAULT_CAP := 240
var alive_cap := DEFAULT_CAP
var map_id := ArenaCatalog.Map.MEADOW
var enemy_scene: PackedScene
var arena_center := Vector3.ZERO
var player_relative_radius := 0.0
var minute := 0.0
var elite_chance_override := -1.0
var _interval_left := 0.0
## Bodies earned but not yet spawned. A 0.5/s trickle accrues 0.125 per interval
## and spends one body every eighth interval instead of rounding up to a wall.
var _fill_credit := 0.0
var _spawned := 0
var _element_index := 0
var _roster_rng := RandomNumberGenerator.new()

## What the minute has unlocked: ten bodies at minute one, then a doubling every
## RAMP_HOLD_MINUTES until the field's hard ceiling. Pure, so the table can be
## read straight off the minute without a tick.
func ramp_room(minute_now: float, players := 1) -> int:
	var steps := mini(RAMP_MAX_STEPS, int(floor(maxf(0.0, minute_now - 1.0) / RAMP_HOLD_MINUTES)))
	var room := ALIVE_AT_MINUTE_ONE << steps
	return room * maxi(1, players)

## What the field may hold right now. Zero silences the horde, NO_CAP lets the
## ramp run past the hard ceiling, and anything else clamps the ramp to it.
func room_now(players := 1) -> int:
	if alive_cap == 0:
		return 0
	if alive_cap < 0:
		return ramp_room(minute, players)
	return mini(alive_cap, ramp_room(minute, players))

## Bodies per second: the trickle that opens a room over FILL_SECONDS — the same
## clamped room `room_now` reports, so the 240 ceiling fills in 20 s instead of
## the raw ramp's ever-faster overshoot. NO_CAP deliberately divides the uncapped
## ramp: the no-ceiling room is the ramp, and it still fills over the window.
## The kill-driven refill wins when the player cuts faster than the trickle.
## Co-op multiplies the room, never the feed; `kill_rate` already aggregates the party.
func fill_rate(kill_rate: float, players := 1) -> float:
	if alive_cap == 0:
		return 0.0
	return maxf(float(room_now(players)) / FILL_SECONDS, KILL_WEIGHT * kill_rate)

func should_spawn(kill_rate: float, alive: int, delta: float, players := 1) -> bool:
	var room := room_now(players)
	if room <= 0:
		return false
	return alive < room and fill_rate(kill_rate, players) > 0.0

func elite_share(minute: float) -> float:
	if minute < ELITE_MINUTE:
		return 0.0
	return ELITE_SHARE

func _elite_chance() -> float:
	return elite_chance_override if elite_chance_override >= 0.0 else elite_share(minute)

func _next_element() -> String:
	var element: String = ELEMENTS[_element_index % ELEMENTS.size()]
	# Two of every three elite rolls favour the map, with the full element
	# roster still available. An override retains the deterministic test seam.
	if elite_chance_override < 0.0 and _element_index % 3 != 2:
		var bias: Array = ArenaCatalog.BIAS[map_id]
		element = bias[(_element_index - _element_index / 3) % bias.size()]
	_element_index += 1
	return element

## Spawns around the party. `targets` accepts either the living roster the run
## owns or one body, so the single-target callers from the solo slice keep
## working; the ring and the straggler check use the roster's centroid.
func tick(delta: float, kill_rate: float, paused: bool, hp_multiplier: float, targets: Variant, spawning: bool = true) -> int:
	if not spawning or paused or enemy_scene == null:
		return 0
	var roster := _roster_of(targets)
	if roster.is_empty():
		return 0
	var at := _centroid(roster)
	var players := maxi(1, roster.size())
	_interval_left = maxf(0.0, _interval_left - minf(delta, 0.10))
	if _interval_left > 0.0:
		return 0
	_interval_left = SPAWN_INTERVAL
	_fill_credit += fill_rate(kill_rate, players) * SPAWN_INTERVAL
	var credit_count := int(floor(_fill_credit))
	var alive := get_child_count()
	# At the hard ceiling the retirement frees a slot for a body the credit is
	# already paying for; retiring more than that would drain the field.
	if player_relative_radius > 0.0 and alive_cap > 0 and alive >= alive_cap:
		alive -= _retire_stragglers(at, mini(credit_count, MAX_PER_CALL))
	var count := mini(credit_count, MAX_PER_CALL)
	count = mini(count, room_now(players) - alive)
	if count <= 0:
		# A full room must not bank a burst (or it would burst when it opens):
		# hold at most one body of credit until a slot frees up.
		_fill_credit = minf(_fill_credit, 1.0)
		return 0
	_fill_credit -= float(count)
	# The same one-body hold applies when a partial room spends less than the
	# interval earned: a kill-rich interval under a nearly full room would
	# otherwise bank its surplus and cash the whole minute step into the eleven
	# slots that just opened. Fractional carry survives the clamp, so a 0.125
	# trickle still spends its body every eighth interval.
	_fill_credit = minf(_fill_credit, 1.0)
	var elite_chance := _elite_chance()
	for i in count:
		var enemy := enemy_scene.instantiate() as Enemy
		enemy.map_id = map_id
		if player_relative_radius > 0.0:
			enemy.configure(_next_archetype())
			# The ordinal becomes the bearing around whichever player it picks, so a
			# batch spreads around the circle instead of queueing in one lane.
			enemy.set_slot(_spawned)
		# The short circuit keeps the existing random stream when no elites can
		# roll, so earlier minutes spawn exactly as they did before. On the arena
		# path (no radius) the bearing is never drawn at all, which is also why
		# that path kept its old stream.
		var elite := elite_chance > 0.0 and randf() < elite_chance
		enemy.position = _spawn_position(at)
		if elite:
			enemy.make_elite(_next_element())
			enemy.max_health *= hp_multiplier
		else:
			enemy.max_health = enemy.base_health * hp_multiplier
		enemy.health = enemy.max_health
		# The roster copy also makes the first target pick, so a freshly spawned
		# enemy chases the nearest living player instead of standing still. A
		# non-player body (the spawner's own tests use one) is handed the first
		# roster entry so a single-target caller keeps its old `target`.
		enemy.set_targets(roster)
		if enemy.target == null:
			enemy.target = roster[0]
		enemy.died.connect(_on_enemy_died.bind(enemy))
		enemy.status_damage.connect(status_damage.emit)
		enemy.projectile_launched.connect(projectile_launched.emit)
		add_child(enemy)
		_spawned += 1
	return count

## Normalises the two accepted roster shapes into the list the spawner wants.
func _roster_of(targets: Variant) -> Array[Node3D]:
	var roster: Array[Node3D] = []
	if targets is Array:
		for node in targets:
			if node is Node3D:
				roster.append(node as Node3D)
	elif targets is Node3D:
		roster.append(targets as Node3D)
	return roster

## The middle of the living party. With one player this is that player, so the
## solo ring is unchanged; with two it sits between them, which is where the
## horde should come from.
func _centroid(roster: Array[Node3D]) -> Vector3:
	var total := Vector3.ZERO
	var count := 0
	for node in roster:
		if node == null or not is_instance_valid(node):
			continue
		total += _position_of(node)
		count += 1
	if count == 0:
		return arena_center
	return total / float(count)

func _spawn_position(at: Vector3) -> Vector3:
	if player_relative_radius <= 0.0:
		var angle := randf() * TAU
		return arena_center + Vector3(cos(angle), 0.0, sin(angle)) * SPAWN_RADIUS

	var radius := randf_range(16.0, 22.0)
	var angle := randf() * TAU
	for i in 8:
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var candidate := at + radial * radius
		if candidate.distance_squared_to(arena_center) <= player_relative_radius * player_relative_radius:
			return candidate
		angle += TAU / 8.0
	return at + (arena_center - at).normalized() * radius

func _retire_stragglers(at: Vector3, quota: int) -> int:
	var retired := 0
	for enemy: Node3D in get_children():
		if retired >= quota:
			break
		if enemy is Enemy and enemy.is_piped():
			continue
		if _position_of(enemy).distance_squared_to(at) > STRAGGLER_DISTANCE * STRAGGLER_DISTANCE:
			# A distant enemy leaves the simulation without an XP-granting death.
			remove_child(enemy)
			enemy.queue_free()
			retired += 1
	return retired

func _position_of(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position

func _next_archetype() -> int:
	# The first few bodies are familiar. A separate stream controls the later
	# mix without disturbing spawn bearings or elite rolls.
	if _spawned >= 7 and minute >= 1.3:
		return ArenaCatalog.archetype(map_id, minute, _roster_rng.randf())
	if _spawned >= 14 and _spawned % 8 == 6:
		return Enemy.Archetype.BRIAR_GUARD
	if _spawned >= 4 and _spawned % 4 == 1:
		return Enemy.Archetype.BRAMBLE_HOUND
	return Enemy.Archetype.BONE_RAIDER

func summon_boss_wave(center: Vector3, roster: Array[Node3D]) -> void:
	if enemy_scene == null:
		return
	var existing := 0
	for enemy in get_children():
		if enemy.has_meta(&"royal_guard"):
			existing += 1
	for i in mini(4, maxi(0, 8 - existing)):
		var guard := enemy_scene.instantiate() as Enemy
		guard.configure(Enemy.Archetype.BONE_RAIDER)
		guard.set_meta(&"royal_guard", true)
		guard.map_id = map_id
		guard.max_health = 44.0
		guard.health = guard.max_health
		var angle := float(i) * TAU / 4.0 + float(existing) * 0.37
		guard.position = center + Vector3(cos(angle), 0, sin(angle)) * 4.30
		guard.set_targets(roster)
		add_child(guard)

func _on_enemy_died(position: Vector3, who: Enemy) -> void:
	# The gem states the kill's worth: a plain body, an elite, a miniboss.
	var value := 1.0
	if who.is_boss:
		value = 20.0
	elif who.is_elite:
		value = 5.0
	enemy_died.emit(position, value)
