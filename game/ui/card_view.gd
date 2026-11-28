extends Panel
class_name CardView

## One level-up offer: the art first, the words on hover or focus.
##
## Rarity is the one thing that never waits for the pointer — it is the gamble —
## so it lives in the border colour and a dot, and the three labels arrive
## together over a scrim that keeps them readable on any icon.

signal pressed

const NAMES := ["Common", "Uncommon", "Rare", "Legendary", "Mythic"]
## Odd-numbered rungs get the louder hues: a Common card must not look special.
const COLOURS := [
	Color(0.55, 0.66, 0.68),
	Color(0.42, 0.80, 0.62),
	Color(0.40, 0.68, 0.98),
	Color(0.76, 0.56, 0.97),
	Color(0.97, 0.72, 0.34),
]

var card: Dictionary = {}
var _hovered := false
var _panel: StyleBoxFlat
var _rarity := 0

func bind(new_card: Dictionary, context: Dictionary) -> void:
	card = new_card
	if _panel == null:
		_panel = get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		add_theme_stylebox_override("panel", _panel)
	# Clamp the index: a malformed card must not index past the ladder, and a
	# raw dictionary `rarity` is not type-checked by GDScript.
	_rarity = clampi(int(new_card.get("rarity", 0)), 0, NAMES.size() - 1)
	var name_label: Label = get_node("Name")
	var rarity_label: Label = get_node("Rarity")
	var detail_label: Label = get_node("Detail")
	var icon: TextureRect = get_node("Icon")
	var dot: ColorRect = get_node("Dot")
	name_label.text = CardText.face(new_card)
	rarity_label.text = NAMES[_rarity]
	detail_label.text = CardText.detail(new_card, context)
	icon.texture = IconSet.card_icon(new_card)
	dot.color = COLOURS[_rarity]
	_panel.border_color = COLOURS[_rarity]
	_update_detail()

func rarity_colour() -> Color:
	return COLOURS[_rarity]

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

## Hover and focus are the same state on purpose: the card row is reachable by
## keyboard, and a player on a gamepad must be able to read what they are on.
func _update_detail() -> void:
	var active := _hovered or has_focus()
	var scrim: ColorRect = get_node("Scrim")
	scrim.visible = active
	get_node("Name").visible = active
	get_node("Rarity").visible = active
	get_node("Detail").visible = active
	if _panel != null:
		_panel.border_color = COLOURS[_rarity].lightened(0.22) if active else COLOURS[_rarity]
