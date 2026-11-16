extends Node
class_name Spawner

signal enemy_died(position: Vector3)

const IDLE_RATE := 4.0
const KILL_WEIGHT := 1.2
const MAX_PER_CALL := 30
const SPAWN_RADIUS := 22.0
const SPAWN_INTERVAL := 0.25

var alive_cap := 60
var enemy_scene: PackedScene
var arena_center := Vector3.ZERO
var _interval_left := 0.0

func spawn_count(kill_rate: float, delta: float) -> int:
	var rate := maxf(IDLE_RATE, KILL_WEIGHT * kill_rate)
	return clampi(int(ceil(rate * delta)), 0, MAX_PER_CALL)

func should_spawn(kill_rate: float, alive: int, delta: float) -> bool:
	return alive < alive_cap and spawn_count(kill_rate, delta) > 0

func tick(delta: float, kill_rate: float, paused: bool, hp_multiplier: float, target: Node3D) -> int:
	if paused or enemy_scene == null or target == null:
		return 0
	_interval_left = maxf(0.0, _interval_left - minf(delta, 0.10))
	if _interval_left > 0.0:
		return 0
	var alive := get_child_count()
	if not should_spawn(kill_rate, alive, SPAWN_INTERVAL):
		return 0
	_interval_left = SPAWN_INTERVAL
	var count: int = mini(spawn_count(kill_rate, SPAWN_INTERVAL), alive_cap - alive)
	for i in count:
		var angle := randf() * TAU
		var enemy: CharacterBody3D = enemy_scene.instantiate()
		add_child(enemy)
		enemy.position = arena_center + Vector3(cos(angle), 0.0, sin(angle)) * SPAWN_RADIUS
		enemy.max_health = Enemy.BASE_HEALTH * hp_multiplier
		enemy.health = enemy.max_health
		enemy.target = target
		enemy.died.connect(_on_enemy_died)
	return count

func _on_enemy_died(position: Vector3) -> void:
	enemy_died.emit(position)
