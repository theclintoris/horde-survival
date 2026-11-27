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

var alive_cap := 60
var enemy_scene: PackedScene
var arena_center := Vector3.ZERO
var player_relative_radius := 0.0
var minute := 0.0
var elite_chance_override := -1.0
var _interval_left := 0.0
var _spawned := 0
var _element_index := 0

func spawn_count(kill_rate: float, delta: float) -> int:
	var rate := maxf(IDLE_RATE, KILL_WEIGHT * kill_rate)
	return clampi(int(ceil(rate * delta)), 0, MAX_PER_CALL)

func should_spawn(kill_rate: float, alive: int, delta: float) -> bool:
	return alive < alive_cap and spawn_count(kill_rate, delta) > 0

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

func tick(delta: float, kill_rate: float, paused: bool, hp_multiplier: float, target: Node3D, spawning: bool = true) -> int:
	if not spawning or paused or enemy_scene == null or target == null:
		return 0
	_interval_left = maxf(0.0, _interval_left - minf(delta, 0.10))
	if _interval_left > 0.0:
		return 0
	_interval_left = SPAWN_INTERVAL
	var alive := get_child_count()
	if player_relative_radius > 0.0 and alive == alive_cap and alive_cap > 0:
		alive -= _retire_stragglers(target, spawn_count(kill_rate, SPAWN_INTERVAL))
	if not should_spawn(kill_rate, alive, SPAWN_INTERVAL):
		return 0
	var count: int = mini(spawn_count(kill_rate, SPAWN_INTERVAL), alive_cap - alive)
	var elite_chance := _elite_chance()
	for i in count:
		var enemy := enemy_scene.instantiate() as Enemy
		if player_relative_radius > 0.0:
			enemy.configure(_next_archetype())
		# The short circuit keeps the existing random stream when no elites can
		# roll, so earlier minutes spawn exactly as they did before.
		var elite := elite_chance > 0.0 and randf() < elite_chance
		enemy.position = _spawn_position(target)
		if elite:
			enemy.make_elite(_next_element())
			enemy.max_health *= hp_multiplier
		else:
			enemy.max_health = enemy.base_health * hp_multiplier
		enemy.health = enemy.max_health
		enemy.target = target
		enemy.died.connect(_on_enemy_died.bind(enemy))
		add_child(enemy)
		_spawned += 1
	return count

func _spawn_position(target: Node3D) -> Vector3:
	if player_relative_radius <= 0.0:
		var angle := randf() * TAU
		return arena_center + Vector3(cos(angle), 0.0, sin(angle)) * SPAWN_RADIUS

	var at := _position_of(target)
	var radius := randf_range(16.0, 22.0)
	var angle := randf() * TAU
	for i in 8:
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var candidate := at + radial * radius
		if candidate.distance_squared_to(arena_center) <= player_relative_radius * player_relative_radius:
			return candidate
		angle += TAU / 8.0
	return at + (arena_center - at).normalized() * radius

func _retire_stragglers(target: Node3D, quota: int) -> int:
	var at := _position_of(target)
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
