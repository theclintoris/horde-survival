extends HBoxContainer
class_name SpellBar

## The row of equipped spells along the bottom of the screen: one slot per
## ability, its name and level above a meter that fills as it re-arms. Built by
## the HUD in code so the scene file keeps owning only the fixed readouts.

const SLOT_WIDTH := 132.0

var _abilities: Array = []
var _imbue := ""
var _slots: Array = []

func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 14)

func _process(delta: float) -> void:
	tick(delta)

func refresh(abilities: Array, imbue := "") -> void:
	_abilities = abilities.duplicate()
	_imbue = imbue
	_rebuild()

func tick(_delta: float) -> void:
	for index in _slots.size():
		var slot: Dictionary = _slots[index]
		var ability: Ability = _abilities[index] if index < _abilities.size() else null
		var fraction := ability.cooldown_fraction() if ability != null else 1.0
		(slot["meter"] as ProgressBar).value = fraction
		(slot["label"] as Label).modulate.a = 0.55 if fraction < 1.0 else 1.0

func slot_count() -> int:
	return _slots.size()

func slot_text(index: int) -> String:
	if index < 0 or index >= _slots.size():
		return ""
	return (_slots[index]["label"] as Label).text

func slot_fraction(index: int) -> float:
	if index < 0 or index >= _slots.size():
		return 0.0
	return (_slots[index]["meter"] as ProgressBar).value

func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_slots.clear()
	for index in _abilities.size():
		var ability: Ability = _abilities[index]
		if ability == null or ability.definition == null:
			continue
		_slots.append(_make_slot(ability, index))

func _make_slot(ability: Ability, index: int) -> Dictionary:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = _slot_caption(ability, index == 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var meter := ProgressBar.new()
	meter.custom_minimum_size = Vector2(SLOT_WIDTH, 6.0)
	meter.max_value = 1.0
	meter.step = 0.01
	meter.value = 1.0
	meter.show_percentage = false
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_theme_stylebox_override("background", _track_style())
	meter.add_theme_stylebox_override("fill", _fill_style())
	box.add_child(label)
	box.add_child(meter)
	add_child(box)
	return {"box": box, "label": label, "meter": meter}

func _slot_caption(ability: Ability, first: bool) -> String:
	var caption := "%s %d" % [ability.definition.display_name, ability.level]
	if first and _imbue != "":
		caption += " · " + _imbue
	return caption

func _track_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.115, 0.18, 0.22)
	style.set_corner_radius_all(3)
	return style

func _fill_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.31, 0.75, 0.78)
	style.set_corner_radius_all(3)
	return style
