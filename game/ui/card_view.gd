extends Panel
class_name CardView

signal pressed

var card: Dictionary = {}
var _hovered := false
var _panel: StyleBoxFlat

func bind(new_card: Dictionary, context: Dictionary) -> void:
	card = new_card
	if _panel == null:
		_panel = get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		add_theme_stylebox_override("panel", _panel)
	var name_label: Label = get_node("Name")
	var rarity_label: Label = get_node("Rarity")
	var detail_label: Label = get_node("Detail")
	var names := ["Common", "Uncommon", "Rare", "Legendary", "Mythic"]
	# Clamp the index: a malformed card must not index past the ladder, and a
	# raw dictionary `rarity` is not type-checked by GDScript.
	var index := clampi(int(new_card.get("rarity", 0)), 0, names.size() - 1)
	name_label.text = CardText.face(new_card)
	rarity_label.text = names[index]
	detail_label.text = CardText.detail(new_card, context)
	detail_label.visible = false

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		pressed.emit()
		accept_event()

func _on_mouse_entered() -> void:
	_hovered = true
	_update_detail()

func _on_mouse_exited() -> void:
	_hovered = false
	_update_detail()

func _update_detail() -> void:
	var detail_label: Label = $Detail
	var active := _hovered or has_focus()
	detail_label.visible = active
	if _panel != null:
		_panel.border_color = Color(0.47, 0.84, 0.88) if active else Color(0.27, 0.42, 0.46)
