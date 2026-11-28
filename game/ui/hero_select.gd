extends Control
class_name HeroSelect

signal hero_chosen(class_id: String)
signal host_requested(class_id: String)
signal join_requested(class_id: String)
signal back_requested

var _ids: Array[String] = []
var _selected := 0
var _mode := "solo"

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
		button.toggle_mode = true
		button.text = str(row.get("name", str(id)))
		button.pressed.connect(_select.bind(_ids.size() - 1))
		box.add_child(button)
	_selected = 0
	_highlight()
	_wire_actions()

## Rows pick the hero, the buttons decide how to play. The row no longer starts
## a run by itself: the same screen now offers solo, hosting and joining.
func choose(index: int) -> void:
	if index < 0 or index >= _ids.size():
		return
	_selected = index
	_highlight()
	hero_chosen.emit(_ids[index])

func _select(index: int) -> void:
	if index < 0 or index >= _ids.size():
		return
	_selected = index
	_highlight()

func _highlight() -> void:
	var box := get_node_or_null("Rows") as VBoxContainer
	if box == null:
		return
	for i in box.get_child_count():
		var button := box.get_child(i) as Button
		if button != null:
			button.button_pressed = i == _selected

func _wire_actions() -> void:
	var play := get_node_or_null("Actions/Play") as Button
	if play != null and not play.pressed.is_connected(_play):
		play.pressed.connect(_play)
	var host := get_node_or_null("Actions/Host") as Button
	if host != null and not host.pressed.is_connected(_host_pressed):
		host.pressed.connect(_host_pressed)
	var join := get_node_or_null("Actions/Join") as Button
	if join != null and not join.pressed.is_connected(_join_pressed):
		join.pressed.connect(_join_pressed)
	var back := get_node_or_null("Actions/Back") as Button
	if back != null and not back.pressed.is_connected(_back_pressed):
		back.pressed.connect(_back_pressed)

## The title screen chooses the mode before this screen appears: solo offers the
## one action that starts a run, co-op offers hosting and joining. The rows stay
## the same either way, because the hero is picked before the role.
func set_mode(mode: String) -> void:
	_mode = mode
	var solo := mode == "solo"
	_set_visible("Actions/Play", solo)
	_set_visible("Actions/Host", not solo)
	_set_visible("Actions/Join", not solo)

func mode() -> String:
	return _mode

func _set_visible(path: String, on: bool) -> void:
	var node := get_node_or_null(path) as Control
	if node != null:
		node.visible = on

func _back_pressed() -> void:
	back_requested.emit()

func _play() -> void:
	choose(_selected)

func _host_pressed() -> void:
	if _ids.is_empty():
		return
	host_requested.emit(_ids[_selected])

func _join_pressed() -> void:
	if _ids.is_empty():
		return
	join_requested.emit(_ids[_selected])
