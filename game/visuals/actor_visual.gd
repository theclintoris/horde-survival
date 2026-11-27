extends Node3D
class_name ActorVisual

enum Model { WIZARD, CLERIC, BONE_RAIDER, BRAMBLE_HOUND, BRIAR_GUARD }

static var _models: Dictionary = {}
static var _surface: ShaderMaterial
static var _outline: ShaderMaterial
static var _shadow_material: ShaderMaterial
static var _shadow_mesh: QuadMesh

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

func _ready() -> void:
	_prepare_materials()
	if not _models.has(model):
		match model:
			Model.WIZARD:
				_models[model] = ActorModels.wizard()
			Model.CLERIC:
				_models[model] = ActorModels.cleric()
			Model.BONE_RAIDER:
				_models[model] = ActorModels.raider()
			Model.BRAMBLE_HOUND:
				_models[model] = ActorModels.hound()
			Model.BRIAR_GUARD:
				_models[model] = ActorModels.guard()

	_pose_root = Node3D.new()
	add_child(_pose_root)
	var parts: Dictionary = _models[model]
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
