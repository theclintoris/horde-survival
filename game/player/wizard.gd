extends CharacterBody3D
class_name Wizard

signal defeated

const SPEED := 5.0
const BASE_HEALTH := 100.0

var health := BASE_HEALTH
var max_health := BASE_HEALTH
var speed_multiplier := 1.0
var arena_limit := 0.0

func move(direction: Vector2, delta: float) -> void:
	var planar := Vector3(direction.x, 0.0, direction.y)
	velocity = planar.limit_length() * SPEED * speed_multiplier
	var motion := velocity * delta
	if arena_limit > 0.0:
		var next := Vector2(position.x + motion.x, position.z + motion.z).limit_length(arena_limit)
		motion = Vector3(next.x - position.x, 0.0, next.y - position.z)
	if is_inside_tree():
		move_and_collide(motion)
	else:
		position += motion

func set_max_health(value: float) -> void:
	health = clampf(health + value - max_health, 0.0, value)
	max_health = value

func take_damage(amount: float) -> void:
	if health <= 0.0:
		return
	health = maxf(0.0, health - amount)
	if health == 0.0:
		defeated.emit()
