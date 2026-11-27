extends Control
class_name HeroSelect

signal hero_chosen(class_id: String)
signal shop_requested

var _ids: Array[String] = []

func bind(rows: Dictionary) -> void:
	var box: VBoxContainer = get_node("Rows")
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	_ids.clear()
	# `ClassRegistry.load_all` keeps the JSON array order (wizard, cleric), so
	# this is the deterministic row order the screen offers.
	for id in rows:
		var row: Dictionary = rows[id]
		_ids.append(str(id))
		var button := Button.new()
		button.text = str(row.get("name", str(id)))
		button.pressed.connect(choose.bind(_ids.size() - 1))
		box.add_child(button)
	_wire_shop()

## The shop is the only place gold is spent, so the hero screen is where it has
## to be reachable: a run starts here, and a run that pays out returns here.
func _wire_shop() -> void:
	var button := get_node_or_null("Shop") as Button
	if button == null or button.pressed.is_connected(_on_shop_pressed):
		return
	button.pressed.connect(_on_shop_pressed)

func _on_shop_pressed() -> void:
	shop_requested.emit()

func choose(index: int) -> void:
	if index < 0 or index >= _ids.size():
		return
	hero_chosen.emit(_ids[index])
