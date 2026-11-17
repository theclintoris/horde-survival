extends Node3D
class_name Projectile

const SPEED := 24.0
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

func tint(element: String) -> void:
	if ELEMENT_COLORS.has(element):
		var mesh: MeshInstance3D = $Mesh
		mesh.set_instance_shader_parameter("bolt_color", ELEMENT_COLORS[element])

func _physics_process(delta: float) -> void:
	if not travelling:
		return
	position += direction * speed * delta
	lifetime -= minf(delta, 0.10)
	if lifetime <= 0.0:
		travelling = false
		queue_free()
