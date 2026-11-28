extends Node
class_name Spawner

signal enemy_died(position: Vector3, xp_value: float)

const IDLE_RATE := 4.0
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
var enemy_scene: PackedScene
var arena_center := Vector3.ZERO
var player_relative_radius := 0.0
var minute := 0.0
var elite_chance_override := -1.0
var _interval_left := 0.0
var _spawned := 0
var _element_index := 0

## One player walks a 1x wave and two walk a 2x one: the living roster is the
## only thing that decides how hard the horde is fed. The alive cap still
## bounds the field, so a crowd fills it faster rather than raising it.
func spawn_count(kill_rate: float, delta: float, crowd := 1.0) -> int:
	var rate := maxf(IDLE_RATE, KILL_WEIGHT * kill_rate) * maxf(1.0, crowd)
	return clampi(int(ceil(rate * delta)), 0, MAX_PER_CALL)

func should_spawn(kill_rate: float, alive: int, delta: float, crowd := 1.0) -> bool:
	var room := alive_cap < 0 or alive < alive_cap
	return room and spawn_count(kill_rate, delta, crowd) > 0

func elite_share(minute: float) -> float:
	if minute < ELITE_MINUTE:
		return 0.0
	return ELITE_SHARE

func _elite_chance() -> float:
	return elite_chance_override if elite_chance_override >= 0.0 else elite_share(minute)

func _next_element() -> String:
	var element: String = ELEMENTS[_element_index % ELEMENTS.size()]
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
	var crowd := maxf(1.0, float(roster.size()))
	_interval_left = maxf(0.0, _interval_left - minf(delta, 0.10))
	if _interval_left > 0.0:
		return 0
	_interval_left = SPAWN_INTERVAL
	var alive := get_child_count()
	if player_relative_radius > 0.0 and alive_cap > 0 and alive >= alive_cap:
		alive -= _retire_stragglers(at, spawn_count(kill_rate, SPAWN_INTERVAL, crowd))
	if not should_spawn(kill_rate, alive, SPAWN_INTERVAL, crowd):
		return 0
	var count: int = spawn_count(kill_rate, SPAWN_INTERVAL, crowd)
	if alive_cap >= 0:
		count = mini(count, alive_cap - alive)
	var elite_chance := _elite_chance()
	for i in count:
		var enemy := enemy_scene.instantiate() as Enemy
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
		if _position_of(enemy).distance_squared_to(at) > STRAGGLER_DISTANCE * STRAGGLER_DISTANCE:
			# A distant enemy leaves the simulation without an XP-granting death.
			remove_child(enemy)
			enemy.queue_free()
			retired += 1
	return retired

func _position_of(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position

func _next_archetype() -> int:
	# Start with a few readable melee threats before mixing in the faster hound
	# and the broad, slow guard.
	if _spawned >= 14 and _spawned % 8 == 6:
		return Enemy.Archetype.BRIAR_GUARD
	if _spawned >= 4 and _spawned % 4 == 1:
		return Enemy.Archetype.BRAMBLE_HOUND
	return Enemy.Archetype.BONE_RAIDER

func _on_enemy_died(position: Vector3, who: Enemy) -> void:
	# The gem states the kill's worth: a plain body, an elite, a miniboss.
	var value := 1.0
	if who.is_boss:
		value = 20.0
	elif who.is_elite:
		value = 5.0
	enemy_died.emit(position, value)
