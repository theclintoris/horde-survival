extends Control
class_name HeroSelect

signal hero_chosen(class_id: String)
signal host_requested(class_id: String)
signal join_requested(class_id: String)
signal back_requested

var _ids: Array[String] = []
var _rows: Dictionary = {}
var _selected := 0
var _mode := "solo"

func bind(rows: Dictionary) -> void:
	var box: GridContainer = get_node("Rows")
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	_ids.clear()
	_rows = rows.duplicate(true)
	# `ClassRegistry.load_all` keeps the JSON array order (the roster order the
	# spec decides), so this is the deterministic row order the screen offers.
	for id in rows:
		var row: Dictionary = rows[id]
		_ids.append(str(id))
		var button := Button.new()
		button.toggle_mode = true
		button.text = str(row.get("name", str(id)))
		button.custom_minimum_size = Vector2(150.0, 40.0)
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
	var box := get_node_or_null("Rows") as GridContainer
	if box == null:
		return
	for i in box.get_child_count():
		var button := box.get_child(i) as Button
		if button != null:
			button.button_pressed = i == _selected
	_show_detail(_ids[_selected] if _selected < _ids.size() else "")

## The panel is the only place the class numbers appear before a run, so it
## reads straight from the same row the run will use. Armour is left out on
## purpose: nothing in combat consumes it yet, and a number that does nothing
## would be a promise the game does not keep. Deferred innates are marked, not
## hidden, because the row exists and the playtest should see what is coming.
func _show_detail(class_id: String) -> void:
	var name_label := get_node_or_null("Detail/DetailName") as Label
	var stats_label := get_node_or_null("Detail/DetailStats") as Label
	var innates := get_node_or_null("Detail/DetailInnates") as VBoxContainer
	if name_label == null or stats_label == null or innates == null:
		return
	for child in innates.get_children():
		innates.remove_child(child)
		child.queue_free()
	if class_id == "" or not _rows.has(class_id):
		name_label.text = ""
		stats_label.text = ""
		return
	var row: Dictionary = _rows[class_id]
	name_label.text = str(row.get("name", class_id))
	stats_label.text = "HP %d · Move %d · Damage %d · Cast %d · Crit %d%%" % [
		int(row.get("max_hp", 0.0)), int(row.get("move_speed", 100.0)),
		int(row.get("class_damage", 0.0)), int(row.get("cast_speed", 100.0)),
		int(row.get("crit_chance", 5.0)),
	]
	for innate in row.get("innates", []):
		var label := Label.new()
		label.text = str(innate.get("label", "—")) + ("  (soon)" if innate.get("deferred", false) else "")
		innates.add_child(label)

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
