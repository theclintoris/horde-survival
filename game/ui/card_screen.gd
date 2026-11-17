extends Control
class_name CardScreen

const CARD_VIEW := preload("res://ui/card_view.tscn")

var model: CardScreenModel = null

func bind(new_model: CardScreenModel) -> void:
	# Guard the rebind: connecting `_close` to the same signal twice logs
	# "Signal 'picked' is already connected", and leaving the old model
	# connected would tick a dead timer behind the live screen.
	if model != null:
		model.picked.disconnect(_close)
		model.timed_out.disconnect(_close)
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
		if i == 0 and view.is_inside_tree():
			view.grab_focus()
	_update_countdown()

func _update_countdown() -> void:
	var countdown: Label = $Countdown
	countdown.text = "Auto-pick in %d s" % ceili(maxf(0.0, model.seconds_left))

func _process(delta: float) -> void:
	if model != null:
		model.tick(delta)
		_update_countdown()

func choose(index: int) -> void:
	if model != null:
		model.choose(index)

func _close(_card: Dictionary) -> void:
	hide()
	queue_free()
