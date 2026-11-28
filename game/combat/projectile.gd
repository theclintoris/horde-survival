extends Node3D
class_name Projectile

signal hit(enemy: Enemy, position: Vector3)

const SPEED := 26.0
const DEFAULT_COLOR := Color(0.47, 0.88, 1.0)
const ELEMENT_COLORS := {
	"Acid": Color(0.68, 1.0, 0.25),
	"Death": Color(0.79, 0.35, 0.94),
	"Fire": Color(1.0, 0.40, 0.16),
	"Ice": Color(0.43, 0.98, 1.0),
	"Light": Color(1.0, 0.87, 0.48),
	"Lightning": Color(0.55, 0.61, 1.0),
	"Poison": Color(0.36, 0.82, 0.48),
	"Water": Color(0.24, 0.65, 1.0),
}

var damage := 0.0
var direction := Vector3.FORWARD
var lifetime := 2.0
var travelling := false
var speed := SPEED
var _remaining_distance := 0.0
@onready var _sweep := get_node_or_null("Sweep") as ShapeCast3D

func launch(origin: Vector3, target: Vector3, hit_damage: float, launch_speed: float = SPEED) -> void:
	if is_inside_tree():
		global_position = origin
	else:
		position = origin
	damage = hit_damage
	speed = launch_speed if launch_speed > 0.0 else SPEED
	direction = (target - origin).normalized()
	_remaining_distance = origin.distance_to(target)
	if hit_damage > 0.0:
		_remaining_distance += 2.0
	lifetime = _remaining_distance / speed + 0.1
	var trail := get_node_or_null("Trail") as Node3D
	if trail != null and not direction.is_zero_approx():
		trail.rotation.y = atan2(direction.x, direction.z)
	travelling = true

static func color_for(element: String, fallback := DEFAULT_COLOR) -> Color:
	return ELEMENT_COLORS.get(element, fallback)

func tint(element: String, fallback := DEFAULT_COLOR) -> void:
	var color := color_for(element, fallback)
	var mesh: MeshInstance3D = $Mesh
	mesh.set_instance_shader_parameter("bolt_color", color)
	var tail: MeshInstance3D = $Trail/Tail
	tail.set_instance_shader_parameter("bolt_color", color.darkened(0.34))

func _physics_process(delta: float) -> void:
	if not travelling:
		return
	var distance := minf(speed * delta, _remaining_distance)
	var motion := direction * distance
	if damage > 0.0 and _sweep != null and not motion.is_zero_approx():
		_sweep.target_position = motion
		_sweep.force_shapecast_update()
		for i in _sweep.get_collision_count():
			var victim := _sweep.get_collider(i) as Enemy
			if victim != null and victim.health > 0.0:
				global_position += motion * _sweep.get_closest_collision_unsafe_fraction()
				hit.emit(victim, _sweep.get_collision_point(i))
				_stop()
				return
	position += motion
	_remaining_distance -= distance
	lifetime -= delta
	if _remaining_distance <= 0.0 or lifetime <= 0.0:
		_stop()

func _stop() -> void:
	travelling = false
	queue_free()
