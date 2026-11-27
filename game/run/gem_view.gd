extends Node3D
class_name GemView

## Draws the experience on the ground. One MultiMesh keeps the whole field to a
## single draw call, and the per-instance colour is the tier: green one, blue
## five, purple twenty.

const GEM_RADIUS := 0.16

var _batch: MultiMeshInstance3D
var _mesh: MultiMesh

func _ready() -> void:
	var gem := SphereMesh.new()
	gem.radius = GEM_RADIUS
	gem.height = GEM_RADIUS * 2.0
	gem.radial_segments = 6
	gem.rings = 3
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.use_colors = true
	_mesh.mesh = gem
	_mesh.instance_count = 0
	_batch = MultiMeshInstance3D.new()
	_batch.name = "Gems"
	_batch.multimesh = _mesh
	_batch.material_override = material
	_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_batch)

func sync(gems: Array) -> void:
	if _mesh == null:
		return
	if _mesh.instance_count != gems.size():
		_mesh.instance_count = gems.size()
	for i in gems.size():
		var gem: Dictionary = gems[i]
		var at: Vector3 = gem["position"]
		_mesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, at + Vector3.UP * (GEM_RADIUS + 0.02)))
		_mesh.set_instance_color(i, GemField.colour_for(float(gem["value"])))
