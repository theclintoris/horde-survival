extends Control
class_name CardView

signal pressed

var card: Dictionary = {}

func bind(new_card: Dictionary, context: Dictionary) -> void:
	card = new_card
	var name_label: Label = get_node("Name")
	var rarity_label: Label = get_node("Rarity")
	var detail_label: Label = get_node("Detail")
	name_label.text = CardText.face(new_card)
	rarity_label.text = ["Common", "Uncommon", "Rare", "Legendary", "Mythic"][int(new_card.get("rarity", 0))]
	detail_label.text = CardText.detail(new_card, context)
	detail_label.visible = false

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		pressed.emit()
		accept_event()

func show_detail() -> void:
	var detail_label: Label = get_node("Detail")
	detail_label.visible = true

func hide_detail() -> void:
	var detail_label: Label = get_node("Detail")
	detail_label.visible = false
