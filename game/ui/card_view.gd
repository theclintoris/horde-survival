extends Panel
class_name CardView

## One level-up offer: the art alone, and the words only when asked.
##
## There is no card face any more — the tile is transparent and the icon floats
## on the world. Rarity stays readable without hovering as a row of pips under
## the art: one per rung, in that rung's colour, no frame around anything.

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
const PIP_SIZE := 9.0
const PIP_GAP := 9.0
const PIPS_Y := 182.0
## A dark rim keeps a grey Common pip visible over bright grass.
const PIP_RIM := Color(0.02, 0.04, 0.05, 0.8)

var card: Dictionary = {}
var _hovered := false
var _rarity := 0

func bind(new_card: Dictionary, context: Dictionary) -> void:
	card = new_card
	# Clamp the index: a malformed card must not index past the ladder, and a
	# raw dictionary `rarity` is not type-checked by GDScript.
	_rarity = clampi(int(new_card.get("rarity", 0)), 0, NAMES.size() - 1)
	var name_label: Label = get_node("Name")
	var rarity_label: Label = get_node("Rarity")
	var detail_label: Label = get_node("Detail")
	var icon: TextureRect = get_node("Icon")
	name_label.text = CardText.face(new_card)
	rarity_label.text = NAMES[_rarity]
	rarity_label.add_theme_color_override("font_color", COLOURS[_rarity])
	detail_label.text = CardText.detail(new_card, context)
	icon.texture = IconSet.card_icon(new_card)
	queue_redraw()
	_update_detail()

func rarity_colour() -> Color:
	return COLOURS[_rarity]

func pip_count() -> int:
	return _rarity + 1

## The pips are drawn rather than built, because five nodes that never change
## and never take input are five nodes too many.
func _draw() -> void:
	var count := pip_count()
	var total := count * PIP_SIZE + (count - 1) * PIP_GAP
	var x := (size.x - total) * 0.5 + PIP_SIZE * 0.5
	for i in count:
		var centre := Vector2(x + i * (PIP_SIZE + PIP_GAP), PIPS_Y)
		draw_circle(centre, PIP_SIZE * 0.5 + 1.5, PIP_RIM, true, -1.0, true)
		draw_circle(centre, PIP_SIZE * 0.5, COLOURS[_rarity], true, -1.0, true)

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
	get_node("Name").visible = active
	get_node("Rarity").visible = active
	get_node("Detail").visible = active
