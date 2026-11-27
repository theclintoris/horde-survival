extends Control
class_name CardScreen

signal reroll_requested
signal banish_requested
signal lock_requested
signal finalise_requested

const CARD_VIEW := preload("res://ui/card_view.tscn")

var model: CardScreenModel = null
var hovered_index := -1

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
	_connect_actions()
	_build_offers()

func _connect_actions() -> void:
	# The scene's _ready does not fire in the headless harness, so the action
	# buttons are wired here; a rebind must not connect them twice.
	if not has_node("Actions"):
		return
	_link_button("Actions/Reroll", _on_reroll)
	_link_button("Actions/Banish", _on_banish)
	_link_button("Actions/Lock", _on_lock)
	_link_button("Actions/Finalise", _on_finalise)

func _link_button(path: String, handler: Callable) -> void:
	var button: Button = get_node(path)
	if not button.pressed.is_connected(handler):
		button.pressed.connect(handler)

func _build_offers() -> void:
	var box: HBoxContainer = get_node("Offers")
	for child in box.get_children():
		# A reroll rebinds in the same frame; removing right away keeps the
		# stale cards from sharing the row with the fresh ones.
		box.remove_child(child)
		child.queue_free()
	hovered_index = -1
	for i in model.offers.size():
		var view: CardView = CARD_VIEW.instantiate()
		box.add_child(view)
		view.bind(model.offers[i], model.state)
		view.pressed.connect(choose.bind(i))
		view.mouse_entered.connect(_on_hover.bind(i))
		if i == 0 and view.is_inside_tree():
			view.grab_focus()
	_update_countdown()

func _on_hover(index: int) -> void:
	hovered_index = index

func _on_reroll() -> void:
	reroll_requested.emit()

func _on_banish() -> void:
	banish_requested.emit()

func _on_lock() -> void:
	lock_requested.emit()

func _on_finalise() -> void:
	finalise_requested.emit()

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
