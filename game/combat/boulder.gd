extends Node3D
class_name Boulder

## The horde's one ranged attack. A boulder is thrown at the spot the player
## occupied, so it is honest about what it knows: it cannot follow a target who
## steps aside. It flies a ballistic arc and only a living player body can feel
## it -- an Enemy caught in the path is a rock passing through its own side.
## Boulders are built in code and parented by whoever throws them; never under
## the spawner, whose child count is the living population.

## Six guards throwing at the 3 s cadence is the worst realistic field; the cap
## keeps the rock count invisible against the horde.
const MAX_LIVE := 6
const GRAVITY := 18.0
const SPEED := 11.0
const RADIUS := 0.36

const STONE := Color("8c8a86")
const FACET := Color("6f6d69")

static var _live := 0

var damage := 0.0
var travelling := false
var _velocity := Vector3.ZERO
var _lifetime := 0.0
var _counted := false
var _sweep: ShapeCast3D
var _mesh: MeshInstance3D

static func can_launch() -> bool:
	return _live < MAX_LIVE

## Tests only: the static counter outlives a freed run.
static func reset_budget() -> void:
	_live = 0

## Aims from `origin` at `target` and spends one of the six live slots. Returns
## false, without touching the rock, when the budget is already spent.
func launch(origin: Vector3, target: Vector3, hit_damage: float) -> bool:
	if travelling or not can_launch():
		return false
	if is_inside_tree():
		global_position = origin
	else:
		position = origin
	damage = hit_damage
	var flat := Vector3(target.x - origin.x, 0.0, target.z - origin.z)
	var dist := flat.length()
	var heading := Vector3.ZERO
	if dist > 0.001:
		heading = flat / dist
	# Fly flat at SPEED and let gravity supply the drop; solving the vertical
	# component for that flight time is what makes the arc land on the target.
	var flight := maxf(dist / SPEED, 0.35)
	_velocity = Vector3(
			heading.x * dist / flight,
			(target.y - origin.y + 0.5 * GRAVITY * flight * flight) / flight,
			heading.z * dist / flight)
	_lifetime = flight + 1.0
	travelling = true
	_counted = true
	_live += 1
	return true

func _ready() -> void:
	_build_look()
	_build_sweep()

func _build_look() -> void:
	var rock := LowPolyMesh.new()
	rock.oval(Vector3.ZERO, Vector3(0.72, 0.62, 0.70), STONE)
	rock.oval(Vector3(0.22, 0.13, 0.17), Vector3(0.26, 0.22, 0.24), FACET)
	rock.oval(Vector3(-0.19, -0.10, -0.15), Vector3(0.20, 0.18, 0.22), FACET)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	var body := MeshInstance3D.new()
	body.name = "Mesh"
	body.mesh = rock.bake()
	body.material_override = material
	add_child(body)
	_mesh = body

func _build_sweep() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	_sweep = ShapeCast3D.new()
	_sweep.name = "Sweep"
	_sweep.shape = sphere
	# Layer 1 is the player; Enemies live on layer 2 and are deliberately unseen.
	_sweep.collision_mask = 1
	_sweep.max_results = 8
	_sweep.enabled = false
	add_child(_sweep)

func _physics_process(delta: float) -> void:
	if not travelling:
		return
	# Only the visible mesh tumbles. The sweep's target_position is in this
	# actor's local space, so turning the actor would bend the flight path.
	if _mesh != null:
		_mesh.rotation.x -= SPEED * delta / RADIUS
	_velocity.y -= GRAVITY * delta
	var motion := _velocity * delta
	if _sweep != null and not motion.is_zero_approx():
		_sweep.target_position = motion
		_sweep.force_shapecast_update()
		for i in _sweep.get_collision_count():
			var victim := _sweep.get_collider(i) as Wizard
			if victim != null and victim.health > 0.0:
				global_position += motion * _sweep.get_closest_collision_unsafe_fraction()
				if damage > 0.0:
					victim.take_damage(damage)
				_land()
				return
	position += motion
	_lifetime -= delta
	if (_velocity.y < 0.0 and global_position.y <= RADIUS) or _lifetime <= 0.0:
		_land()

func _land() -> void:
	travelling = false
	queue_free()

func _exit_tree() -> void:
	if _counted:
		_counted = false
		_live -= 1
