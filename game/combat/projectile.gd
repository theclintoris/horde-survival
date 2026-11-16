extends Node3D
class_name Projectile

const SPEED := 24.0

var damage := 0.0
var direction := Vector3.FORWARD
var lifetime := 2.0
var travelling := false
var speed := SPEED

func launch(origin: Vector3, target: Vector3, hit_damage: float, launch_speed: float = SPEED) -> void:
	if is_inside_tree():
		global_position = origin
	else:
		position = origin
	damage = hit_damage
	speed = launch_speed if launch_speed > 0.0 else SPEED
	direction = (target - origin).normalized()
	lifetime = origin.distance_to(target) / speed + 0.2
	travelling = true

func _physics_process(delta: float) -> void:
	if not travelling:
		return
	position += direction * speed * delta
	lifetime -= minf(delta, 0.10)
	if lifetime <= 0.0:
		travelling = false
		queue_free()
