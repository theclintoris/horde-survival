extends HBoxContainer
class_name SpellBar

## The row of equipped spells along the bottom of the screen: one large icon per
## ability, its cooldown drawn as an arc around it, and the words only when the
## pointer asks for them. Built by the HUD in code so the scene file keeps owning
## only the fixed readouts.

const SEPARATION := 18

var _abilities: Array = []
var _imbue := ""
var _slots: Array[SpellSlot] = []

func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", SEPARATION)

func _process(delta: float) -> void:
	tick(delta)

func refresh(abilities: Array, imbue := "") -> void:
	_abilities = abilities.duplicate()
	_imbue = imbue
	_rebuild()

func tick(_delta: float) -> void:
	for index in _slots.size():
		var ability: Ability = _abilities[index] if index < _abilities.size() else null
		_slots[index].set_fraction(ability.cooldown_fraction() if ability != null else 1.0)

func slot_count() -> int:
	return _slots.size()

func slot_id(index: int) -> String:
	if index < 0 or index >= _slots.size():
		return ""
	return str(_slots[index].entry.get("ability_id", ""))

## The art is the whole point of the slot, so it is what the bar exposes: a slot
## with no texture is a bug the tests can see rather than a blank square.
func slot_icon(index: int) -> Texture2D:
	if index < 0 or index >= _slots.size():
		return null
	return _slots[index].icon()

func slot_level(index: int) -> int:
	if index < 0 or index >= _slots.size():
		return 0
	var ability: Ability = _abilities[index] if index < _abilities.size() else null
	return ability.level if ability != null else 0

func slot_imbue(index: int) -> String:
	if index < 0 or index >= _slots.size():
		return ""
	return _slots[index].imbue()

func slot_fraction(index: int) -> float:
	if index < 0 or index >= _slots.size():
		return 0.0
	return _slots[index].fraction()

func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_slots.clear()
	for index in _abilities.size():
		var ability: Ability = _abilities[index]
		if ability == null or ability.definition == null:
			continue
		var slot := SpellSlot.new()
		slot.name = "Slot_%s" % ability.definition.id
		slot.setup(ability, _imbue if index == 0 else "")
		add_child(slot)
		_slots.append(slot)
