extends Node3D
class_name BoltImpact

const DURATION := 0.20
static var _mesh: ArrayMesh
static var _material: ShaderMaterial
var _elapsed := 0.0
var _spark: MeshInstance3D

func _ready() -> void:
	if _mesh == null:
		var model := LowPolyMesh.new()
		for i in 6:
			var angle := TAU * i / 6.0
			var ray := Vector3(cos(angle), 0.48 + 0.18 * (i % 2), sin(angle))
			model.segment(ray * 0.14, ray * (0.52 + 0.12 * (i % 2)), 0.036, 0.007, Color.WHITE, 4)
		_mesh = model.bake()
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/bolt.gdshader")
	_spark = MeshInstance3D.new()
	_spark.mesh = _mesh
	_spark.material_override = _material
	_spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spark)
	scale = Vector3.ONE * 0.5

func tint(color: Color) -> void:
	_spark.set_instance_shader_parameter("bolt_color", color.lightened(0.18))

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION:
		queue_free()
		return
	var progress := _elapsed / DURATION
	_spark.scale = Vector3.ONE * lerpf(1.0, 2.45, progress)
	_spark.transparency = progress * progress
	_spark.rotation.y += delta * 2.1
