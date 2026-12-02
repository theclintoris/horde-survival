extends Node3D
class_name Boulder

## Shared enemy projectile flight. Shots aim at the spot the player
## occupied, so it is honest about what it knows: it cannot follow a target who
## steps aside. It flies a ballistic arc and only a living player body can feel
## it -- an Enemy caught in the path is a rock passing through its own side.
## Boulders are built in code and parented by whoever throws them; never under
## the spawner, whose child count is the living population.

## Six guards throwing at the 3 s cadence is the worst realistic field; the cap
## keeps the rock count invisible against the horde.
const MAX_LIVE := 6
const MAX_SPECIAL := 14
const MAX_SHOT_EVENTS := 8
const SPECIAL := {
	"arrow": {"speed": 17.0, "gravity": 0.0, "radius": 0.13, "splash": 0.0, "tint": Color("#eec287")},
	"glob": {"speed": 7.6, "gravity": 14.0, "radius": 0.25, "splash": 1.35, "tint": Color("#a9e965")},
	"ember": {"speed": 7.3, "gravity": 12.0, "radius": 0.25, "splash": 1.10, "tint": Color("#ff9c4d")},
	"shard": {"speed": 12.6, "gravity": 0.0, "radius": 0.17, "splash": 0.0, "tint": Color("#dfb4fa")},
	"root": {"speed": 8.0, "gravity": 0.0, "radius": 0.20, "splash": 0.94, "tint": Color("#c9df79")},
}
const GRAVITY := 18.0
const SPEED := 11.0
const RADIUS := 0.36

const STONE := Color("8c8a86")
const FACET := Color("6f6d69")

static var _live := 0
static var _special_live := 0
static var _cosmetic_live := 0
static var _landing_mesh: QuadMesh
static var _landing_ink: ShaderMaterial

var style := "rock"
var cosmetic := false
var arena_span := Torus.SPAN
var _gravity := GRAVITY
var _speed := SPEED
var _radius := RADIUS
var _splash := 0.0
var _flight_left := 0.0
var _impact_left := 0.0
var _pool_elapsed := 0.0
var _pool_ticks := 0
const POOL_INTERVAL := 0.48
var _landing := Vector3.ZERO
var _marker: MeshInstance3D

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
	_special_live = 0
	_cosmetic_live = 0

## Aims from `origin` at `target` and spends one of the six live slots. Returns
## false, without touching the rock, when the budget is already spent.
func launch(origin: Vector3, target: Vector3, hit_damage: float) -> bool:
	var variant := SPECIAL.has(style)
	if travelling:
		return false
	if cosmetic:
		if _cosmetic_live >= MAX_SPECIAL + MAX_LIVE:
			return false
	elif (variant and _special_live >= MAX_SPECIAL) or (not variant and not can_launch()):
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
	var flight := maxf(dist / _speed, 0.13 if _is_straight() else 0.35)
	if style == "root":
		flight = 0.69
		if _mesh != null:
			_mesh.hide()
	_flight_left = flight
	_landing = target
	if _splash > 0.0 and is_inside_tree():
		_add_landing_marker()
	_velocity = Vector3(
			heading.x * dist / flight,
			(target.y - origin.y + 0.5 * _gravity * flight * flight) / flight,
			heading.z * dist / flight)
	_lifetime = flight + 1.0
	travelling = true
	_counted = true
	if cosmetic:
		_cosmetic_live += 1
	elif variant:
		_special_live += 1
	else:
		_live += 1
	return true

func _ready() -> void:
	var row: Dictionary = SPECIAL.get(style, {})
	_speed = float(row.get("speed", SPEED))
	_gravity = float(row.get("gravity", GRAVITY))
	_radius = float(row.get("radius", RADIUS))
	_splash = float(row.get("splash", 0.0))
	_build_look()
	_build_sweep()

func _is_straight() -> bool:
	return style == "arrow" or style == "shard"

func _build_look() -> void:
	var rock := LowPolyMesh.new()
	var tint: Color = SPECIAL.get(style, {}).get("tint", STONE)
	if style == "arrow":
		rock.segment(Vector3(0, 0, -0.48), Vector3(0, 0, 0.38), 0.028, 0.028, tint)
		rock.segment(Vector3(0, 0, 0.26), Vector3(0, 0, 0.52), 0.09, 0.002, Color("#d7e4de"), 4)
		rock.box(Vector3(0, 0, -0.42), Vector3(0.22, 0.07, 0.22), tint)
	elif style == "shard":
		rock.segment(Vector3(0, 0, -0.38), Vector3(0, 0, 0.40), 0.17, 0.004, tint, 5)
		rock.segment(Vector3(0, -0.06, -0.26), Vector3(-0.08, 0.19, 0.13), 0.09, 0.003, tint.darkened(0.2), 4)
	elif style == "root":
		for i in 5:
			var angle := i * 2.39996
			var at := Vector3(cos(angle), 0.0, sin(angle)) * (0.12 + i * 0.13)
			rock.segment(at, at + Vector3(-at.x * 0.4, 0.52 + (i % 2) * 0.25, -at.z * 0.4),
				0.10, 0.008, tint if i % 2 == 0 else tint.darkened(0.35), 5)
	elif SPECIAL.has(style):
		rock.oval(Vector3.ZERO, Vector3.ONE * 0.49, tint)
		rock.oval(Vector3(0.08, 0.10, 0.05), Vector3.ONE * 0.34, tint.lightened(0.32))
	else:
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
	sphere.radius = _radius
	_sweep = ShapeCast3D.new()
	_sweep.name = "Sweep"
	_sweep.shape = sphere
	# Layer 1 is the player; Enemies live on layer 2 and are deliberately unseen.
	_sweep.collision_mask = 1
	_sweep.max_results = 8
	_sweep.enabled = false
	add_child(_sweep)

func _physics_process(delta: float) -> void:
	if _impact_left > 0.0:
		if _pool_ticks > 0:
			_pool_elapsed += delta
			if _pool_elapsed >= POOL_INTERVAL:
				_pool_elapsed -= POOL_INTERVAL
				_pool_ticks -= 1
				_damage_landing(damage / 6.0)
		_impact_left -= delta
		if _impact_left <= 0.0:
			_land()
		return
	if not travelling:
		return
	# Only the visible mesh tumbles. The sweep's target_position is in this
	# actor's local space, so turning the actor would bend the flight path.
	if _mesh != null:
		if _is_straight() and not _velocity.is_zero_approx():
			_mesh.rotation.y = atan2(_velocity.x, _velocity.z)
		else:
			_mesh.rotation.x -= _speed * delta / _radius
	# Evaluate this segment of the launch trajectory using its original
	# acceleration. Its endpoint is independent of the frame size or target.
	var flight_step := minf(delta, _flight_left) if _is_straight() or _splash > 0.0 else delta
	var motion := _velocity * flight_step - Vector3.UP * (0.5 * _gravity * flight_step * flight_step)
	_velocity.y -= _gravity * flight_step
	if not cosmetic and _splash <= 0.0 and _sweep != null and not motion.is_zero_approx():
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
	_flight_left -= flight_step
	if _marker != null:
		_marker.set_instance_shader_parameter("urgency", clampf(1.0 - _flight_left, 0.0, 1.0))
	if _splash > 0.0:
		if _flight_left <= 0.0:
			_land_splash()
	elif (_is_straight() and _flight_left <= 0.0) or (_velocity.y < 0.0 and global_position.y <= _radius) or _lifetime <= 0.0:
		_land()

func _add_landing_marker() -> void:
	if _landing_mesh == null:
		_landing_mesh = QuadMesh.new()
		_landing_ink = ShaderMaterial.new()
		_landing_ink.shader = preload("res://shaders/strike_marker.gdshader")
	_marker = MeshInstance3D.new()
	_marker.mesh = _landing_mesh
	_marker.material_override = _landing_ink
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.top_level = true
	add_child(_marker)
	_marker.global_position = _landing + Vector3.UP * 0.035
	_marker.rotation.x = -PI * 0.5
	_marker.scale = Vector3(_splash * 2.0, _splash * 2.0, 1.0)
	_marker.set_instance_shader_parameter("warning_tint", SPECIAL[style]["tint"])

func _land_splash() -> void:
	match style:
		"glob":
			_damage_landing(damage * 0.5)
			_pool_ticks = 3
			_impact_left = POOL_INTERVAL * 3.0 + 0.10
		"root":
			_damage_landing(damage)
			_impact_left = 0.28
		_:
			_damage_landing(damage)
			_impact_left = 0.20
	if _mesh != null:
		global_position = _landing
		_mesh.rotation = Vector3.ZERO
		_mesh.visible = style == "root"

func rebase(shift: Vector3) -> void:
	position += shift
	_landing += shift
	if is_instance_valid(_marker):
		_marker.global_position += shift

func _damage_landing(amount: float) -> void:
	if cosmetic:
		return
	var reach_squared := pow(_splash + Wizard.BODY_RADIUS, 2.0)
	for node in get_parent().get_children():
		var body := node as Wizard
		if body == null or body.health <= 0.0:
			continue
		var gap := Torus.wrap_point(body.global_position - _landing, arena_span)
		gap.y = 0.0
		if gap.length_squared() <= reach_squared:
			body.take_damage(amount)

func _land() -> void:
	travelling = false
	queue_free()

func _exit_tree() -> void:
	if _counted:
		_counted = false
		if cosmetic:
			_cosmetic_live -= 1
		elif SPECIAL.has(style):
			_special_live -= 1
		else:
			_live -= 1
