extends CharacterBody3D
class_name Wizard

const SPEED := 5.0

var health := 100.0

func move(direction: Vector2, delta: float) -> void:
	var planar := Vector3(direction.x, 0.0, direction.y)
	if planar.length_squared() > 0.0:
		planar = planar.normalized()
	velocity = planar * SPEED
	var motion := planar * SPEED * delta
	if is_inside_tree():
		move_and_collide(motion)
	else:
		position += motion

func take_damage(amount: float) -> void:
	health = maxf(0.0, health - amount)
