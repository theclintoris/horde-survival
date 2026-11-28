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
## Aspect cards keep the spell's art and gain a small badge, so "Rain of Arrows ·
## Speed +2" still reads as that spell rather than as a generic feather.
var _mark: Texture2D = null

const MARK_PLATE := Color(0.02, 0.04, 0.05, 0.78)
const MARK_INSET := 16.0
const MARK_PLATE_SIZE := 44.0
const MARK_SIZE := 34.0
## A hairline rim keeps the dark chip from vanishing into a dark icon behind it.
const MARK_RIM := Color(1.0, 1.0, 1.0, 0.14)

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
	_mark = IconSet.aspect_icon(str(new_card.get("aspect", ""))) \
			if str(new_card.get("kind", "")) == "aspect" else null
	queue_redraw()
	_update_detail()

func aspect_mark() -> Texture2D:
	return _mark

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
	if _mark != null:
		var plate := Rect2(Vector2(MARK_INSET, MARK_INSET), Vector2(MARK_PLATE_SIZE, MARK_PLATE_SIZE))
		draw_rect(plate, MARK_PLATE, true)
		draw_rect(plate, MARK_RIM, false, 1.0)
		var art := Rect2(plate.position + Vector2(MARK_PLATE_SIZE - MARK_SIZE, MARK_PLATE_SIZE - MARK_SIZE) * 0.5,
				Vector2(MARK_SIZE, MARK_SIZE))
		draw_texture_rect(_mark, art, false)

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
