extends Button
class_name HeroPreview

@export var selected_style: StyleBox

var _body: ActorVisual
var _class_id := ""
var _grayscale := ShaderMaterial.new()
var _facing := Vector3(0.29, 0.0, 0.96)

func bind(class_id: String, title: String, detail: String, locked: bool, selected: bool) -> void:
	$Contents/Name.text = title
	$Contents/State.text = "Locked" if locked else ""
	tooltip_text = detail
	if selected:
		add_theme_stylebox_override("normal", selected_style)
	else:
		remove_theme_stylebox_override("normal")
	if _class_id != class_id:
		if is_instance_valid(_body):
			_body.get_parent().remove_child(_body)
			_body.queue_free()
		var model := ActorVisual.model_for_class(class_id)
		if model >= 0:
			_body = ActorVisual.new()
			_body.model = model
			_body.rotation.y = atan2(_facing.x, _facing.z)
			$Contents/View/PreviewWorld.add_child(_body)
		_class_id = class_id
	_grayscale.shader = preload("res://shaders/locked_hero.gdshader")
	$Contents/View.material = _grayscale if locked else null

func _process(delta: float) -> void:
	if is_instance_valid(_body):
		_body.pose(_facing, 0.0, delta)
