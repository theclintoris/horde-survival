extends Control
class_name CardScreen

const CARD_VIEW := preload("res://ui/card_view.tscn")

var model: CardScreenModel = null

func bind(new_model: CardScreenModel) -> void:
	model = new_model
	model.picked.connect(_close)
	model.timed_out.connect(_close)
	_build_offers()

func _build_offers() -> void:
	var box: HBoxContainer = get_node("Offers")
	for child in box.get_children():
		child.queue_free()
	for i in model.offers.size():
		var view: CardView = CARD_VIEW.instantiate()
		box.add_child(view)
		view.bind(model.offers[i], model.state)
		view.pressed.connect(choose.bind(i))

func _process(delta: float) -> void:
	if model != null:
		model.tick(delta)

func choose(index: int) -> void:
	if model != null:
		model.choose(index)

func _close(_card: Dictionary) -> void:
	queue_free()
