extends Node3D
class_name ActorVisual

enum Model {
	WIZARD, CLERIC, PALADIN, KNIGHT, ROGUE, ASSASSIN,
	RANGER, SORCERER, NECROMANCER, WARLOCK,
	BONE_RAIDER, BRAMBLE_HOUND, BRIAR_GUARD,
}

## Every playable class owns exactly one body. The enemies that are not classes
## are deliberately absent: nothing looks them up by class id.
const CLASS_MODELS := {
	"wizard": Model.WIZARD,
	"cleric": Model.CLERIC,
	"paladin": Model.PALADIN,
	"knight": Model.KNIGHT,
	"rogue": Model.ROGUE,
	"assassin": Model.ASSASSIN,
	"ranger": Model.RANGER,
	"sorcerer": Model.SORCERER,
	"necromancer": Model.NECROMANCER,
	"warlock": Model.WARLOCK,
}

static func model_for_class(class_id: String) -> Model:
	return CLASS_MODELS.get(class_id, -1)

## The one place a model turns into parts. An unmapped value is a programming
## error, so it says so and builds nothing rather than falling back to a wizard.
static func _model_parts(model: Model) -> Dictionary:
	if _models.has(model):
		return _models[model]
	var parts: Dictionary
	match model:
		Model.WIZARD:
			parts = ActorModels.wizard()
		Model.CLERIC:
			parts = ActorModels.cleric()
		Model.PALADIN:
			parts = ActorModelsRoster.paladin()
		Model.KNIGHT:
			parts = ActorModelsRoster.knight()
		Model.ROGUE:
			parts = ActorModelsRoster.rogue()
		Model.ASSASSIN:
			parts = ActorModelsRoster.assassin()
		Model.RANGER:
			parts = ActorModelsRoster.ranger()
		Model.SORCERER:
			parts = ActorModelsRoster.sorcerer()
		Model.NECROMANCER:
			parts = ActorModelsRoster.necromancer()
		Model.WARLOCK:
			parts = ActorModelsRoster.warlock()
		Model.BONE_RAIDER:
			parts = ActorModels.raider()
		Model.BRAMBLE_HOUND:
			parts = ActorModels.hound()
		Model.BRIAR_GUARD:
			parts = ActorModels.guard()
		_:
			push_error("ActorVisual: unmapped model %d" % int(model))
			return {}
	_models[model] = parts
	return parts

static var _models: Dictionary = {}
static var _surface: ShaderMaterial
static var _outline: ShaderMaterial
static var _shadow_material: ShaderMaterial
static var _shadow_mesh: QuadMesh
static var _dome_mesh: SphereMesh
static var _shell_mesh: SphereMesh
static var _aura_surface: StandardMaterial3D
static var _barrier_surface: StandardMaterial3D
static var _ring_surface: StandardMaterial3D

## The colour the cleric's ground effects read as: green for what heals, gold
## for what protects.
const AURA_TINT := Color(0.42, 1.0, 0.62, 0.22)
const BARRIER_TINT := Color(1.0, 0.86, 0.45, 0.30)

var model := Model.WIZARD
var _parts: Dictionary = {}
var _stride := 0.0
var _stride_weight := 0.0
var _idle_time := 0.0
var _flash := 0.0
var _body: Node3D
var _head: Node3D
var _arm_left: Node3D
var _arm_right: Node3D
var _leg_left: Node3D
var _leg_right: Node3D
var _tail: Node3D
var _pose_root: Node3D
var _aura_dome: MeshInstance3D
var _barrier_shell: MeshInstance3D

func _ready() -> void:
	_prepare_materials()
	var parts := _model_parts(model)
	if parts.is_empty():
		return

	_pose_root = Node3D.new()
	add_child(_pose_root)
	for id in parts:
		var part := MeshInstance3D.new()
		part.name = id
		part.position = parts[id]["pivot"]
		part.mesh = parts[id]["mesh"]
		part.material_override = _surface
		part.material_overlay = _outline
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pose_root.add_child(part)
		_parts[id] = part
	_body = _parts[&"body"]
	_head = _parts[&"head"]
	_arm_left = _parts[&"arm_left"]
	_arm_right = _parts[&"arm_right"]
	_leg_left = _parts[&"leg_left"]
	_leg_right = _parts[&"leg_right"]
	_tail = _parts.get(&"tail")

	var shadow := MeshInstance3D.new()
	shadow.mesh = _shadow_mesh
	shadow.material_override = _shadow_material
	shadow.position.y = 0.025
	shadow.rotation.x = -PI * 0.5
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match model:
		Model.BRAMBLE_HOUND:
			shadow.scale = Vector3(0.98, 1.63, 1.0)
		Model.BRIAR_GUARD:
			shadow.scale = Vector3(1.56, 1.26, 1.0)
	add_child(shadow)

	# The cleric's two ground effects are primitives, not shaders: a flattened
	# hemisphere for the aura and a thin shell for the barrier. Both are hidden
	# until the run says otherwise, so a plain actor pays two hidden nodes.
	_prepare_effects()
	_aura_dome = MeshInstance3D.new()
	_aura_dome.name = "AuraDome"
	_aura_dome.mesh = _dome_mesh
	_aura_dome.material_override = _aura_surface
	_aura_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aura_dome.visible = false
	add_child(_aura_dome)
	_barrier_shell = MeshInstance3D.new()
	_barrier_shell.name = "BarrierShell"
	_barrier_shell.mesh = _shell_mesh
	_barrier_shell.material_override = _barrier_surface
	_barrier_shell.position = Vector3(0.0, 0.9, 0.0)
	_barrier_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_barrier_shell.visible = false
	add_child(_barrier_shell)

func pose(heading: Vector3, speed: float, delta: float, attack: float) -> void:
	if _pose_root == null:
		return
	rotation.y = lerp_angle(rotation.y, atan2(heading.x, heading.z), minf(1.0, delta * 21.0))
	_idle_time += delta
	_stride += speed * delta * (4.6 if model == Model.BRAMBLE_HOUND else 3.7)
	_stride_weight = move_toward(_stride_weight, minf(speed / 2.3, 1.0), delta * 8.5)
	var phase := sin(_stride)
	var swing := phase * _stride_weight
	var lift := absf(swing)
	var windup := sin(maxf(attack, 0.0) * PI) if attack < 0.5 else 0.0
	var follow := 0.0 if attack < 0.5 else cos((attack - 0.5) * PI)
	var strike := windup if attack < 0.5 else -follow
	_pose_root.position.y = sin(_idle_time * 3.5) * 0.013 + lift * 0.065
	_head.rotation.z = swing * 0.08
	_leg_left.rotation.x = swing * 0.62
	_leg_right.rotation.x = -swing * 0.62
	_arm_left.rotation.x = -swing * 0.4
	_arm_right.rotation.x = swing * 0.4
	_body.rotation.z = swing * 0.07
	_pose_root.rotation.x = _stride_weight * 0.08
	if model == Model.BRAMBLE_HOUND:
		_arm_left.rotation.x = -swing * 0.69 - follow * 0.23
		_arm_right.rotation.x = swing * 0.69 - follow * 0.23
		_head.rotation.x = strike * 0.31
		_tail.rotation.y = sin(_stride + 0.91) * 0.27 * _stride_weight + sin(_idle_time * 3.4) * 0.10
		_pose_root.rotation.x += follow * 0.15 - windup * 0.10
	elif model == Model.BRIAR_GUARD:
		_leg_left.rotation.x *= 0.70
		_leg_right.rotation.x *= 0.70
		_arm_left.rotation.x -= windup * 1.80 - follow * 0.28
		_arm_right.rotation.x -= windup * 1.70 - follow * 0.24
		_pose_root.rotation.x += follow * 0.33 - windup * 0.12
	elif model == Model.BONE_RAIDER:
		_arm_right.rotation.x += strike * 1.63
		_arm_right.rotation.z = -strike * 0.37
		_pose_root.rotation.x += follow * 0.20 - windup * 0.08
	else:
		_arm_left.rotation.x *= 0.49
		_arm_left.rotation.x += strike * 0.82
		_arm_left.rotation.z = strike * 0.29

func set_status_tint(color: Color) -> void:
	for part: MeshInstance3D in _parts.values():
		part.set_instance_shader_parameter("status_tint", color)

func set_hit_flash(value: float) -> void:
	if is_equal_approx(value, _flash):
		return
	_flash = value
	for part: MeshInstance3D in _parts.values():
		part.set_instance_shader_parameter("hit_flash", value)

## Shows the aura's circle around the actor it is healing. The dome is parented
## to the rig, so it follows the hero; `fraction` is the aura's remaining life
## and thins the dome out as the clock empties. A zero radius hides it.
func set_aura(radius: float, fraction: float) -> void:
	if _aura_dome == null:
		return
	var alive := radius > 0.0 and fraction > 0.0
	_aura_dome.visible = alive
	if not alive:
		return
	_aura_dome.scale = Vector3(radius * 2.0, maxf(radius * 0.7, 0.05), radius * 2.0)
	# The mesh is a unit sphere centred on its parent; lift it by half its height
	# so the dome sits on the floor instead of sinking into it.
	_aura_dome.position.y = _aura_dome.scale.y * 0.5
	_aura_dome.transparency = clampf(1.0 - fraction, 0.0, 1.0)

## The barrier is a translucent shell around the body: while it is visible the
## hero still has shield to spend, and it drops the moment the shield is gone.
func set_barrier(on: bool) -> void:
	if _barrier_shell != null:
		_barrier_shell.visible = on

## A thin ring for a ground effect, flat in XZ and sized to the effect's radius.
## `Main` parents one to each rune; the rune's own lifetime frees the ring.
static func make_ground_ring(radius: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(radius - 0.09, 0.01)
	mesh.outer_radius = maxf(radius, mesh.inner_radius + 0.01)
	mesh.rings = 32
	mesh.ring_segments = 6
	ring.mesh = mesh
	ring.material_override = _ring_material()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.03
	return ring

## The effect meshes and their flat unshaded materials are shared by every rig:
## a rig only ever needs the two shapes, and the fade is a per-instance
## `transparency`, so no actor gets a material of its own.
static func _prepare_effects() -> void:
	if _dome_mesh != null:
		return
	_dome_mesh = SphereMesh.new()
	_dome_mesh.radius = 0.5
	_dome_mesh.height = 1.0
	_dome_mesh.radial_segments = 24
	_dome_mesh.rings = 8
	_shell_mesh = SphereMesh.new()
	_shell_mesh.radius = 0.72
	_shell_mesh.height = 1.72
	_shell_mesh.radial_segments = 16
	_shell_mesh.rings = 8
	_aura_surface = _glass(AURA_TINT)
	_barrier_surface = _glass(BARRIER_TINT)

static func _glass(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = tint
	return material

static func _ring_material() -> StandardMaterial3D:
	if _ring_surface == null:
		_ring_surface = _glass(Color(1.0, 0.8, 0.45, 0.6))
	return _ring_surface

static func _prepare_materials() -> void:
	if _surface != null:
		return
	_surface = ShaderMaterial.new()
	_surface.shader = preload("res://shaders/actor.gdshader")
	_outline = ShaderMaterial.new()
	_outline.shader = preload("res://shaders/outline.gdshader")
	_outline.set_shader_parameter("thickness", 0.015)
	_shadow_material = ShaderMaterial.new()
	_shadow_material.shader = preload("res://shaders/contact_shadow.gdshader")
	_shadow_mesh = QuadMesh.new()
	_shadow_mesh.size = Vector2(1.57, 1.57)

## Swaps the body for another one, used when the player picks a class. Children are
## freed rather than reused because each model has a different part set.
func set_model(new_model: Model) -> void:
	if new_model == model:
		return
	for child in get_children():
		child.queue_free()
	model = new_model
	_parts.clear()
	_ready()
