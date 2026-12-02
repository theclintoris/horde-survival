extends Control
class_name HeroSelect

signal hero_chosen(class_id: String)
signal host_requested(class_id: String)
signal join_requested(class_id: String)
signal back_requested
signal arena_selected(id: int)
signal unlock_requested(class_id: String)

const PREVIEW := preload("res://ui/hero_preview.tscn")

var _ids: Array[String] = []
var _rows: Dictionary = {}
var _selected := 0
var _mode := "solo"
var _arena := ArenaCatalog.Map.MEADOW
var _motion: Tween
var _profile := MetaProgress.new()
var _cards: Array[HeroPreview] = []

func bind(rows: Dictionary, profile: MetaProgress = null) -> void:
	if profile != null:
		_profile = profile
	_ids.clear()
	for class_id: String in MetaProgress.STARTER_HEROES:
		if rows.has(class_id):
			_ids.append(class_id)
	for class_id: String in rows:
		if class_id not in MetaProgress.STARTER_HEROES:
			_ids.append(class_id)
	_rows = rows
	if _cards.is_empty():
		for position in [-1, 0, 1]:
			var card := PREVIEW.instantiate() as HeroPreview
			if position == 0:
				card.custom_minimum_size = Vector2(355, 420)
			$Carousel/Cards.add_child(card)
			card.pressed.connect(_step.bind(position))
			_cards.append(card)
	_wire_actions()
	_bind_arenas()
	_select(0)

func set_profile(profile: MetaProgress) -> void:
	_profile = profile
	select_arena(_arena)
	_select(_selected)
	if is_inside_tree() and _hero_available() and (_mode != "solo" or _can_play_solo()):
		var action := $Actions/Play if _mode == "solo" else $Actions/Join
		action.grab_focus()

func show_unlock_error() -> void:
	$UnlockError.text = "Could not save the unlock. Please try again."

func choose(index: int) -> void:
	if index < 0 or index >= _ids.size():
		return
	_select(index)
	if _can_play_solo():
		hero_chosen.emit(_ids[_selected])

func _step(direction: int) -> void:
	if _ids.is_empty() or direction == 0:
		return
	_select(posmod(_selected + direction, _ids.size()))
	if is_inside_tree():
		if _motion != null:
			_motion.kill()
		var cards := $Carousel/Cards as HBoxContainer
		cards.position.x = 64.0 * direction
		_motion = create_tween()
		_motion.tween_property(cards, "position:x", 0.0, 0.19).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _select(index: int) -> void:
	_selected = index
	for i in _cards.size():
		var card := _cards[i]
		card.visible = not _ids.is_empty() and (i == 1 or _ids.size() > 1)
		if not card.visible:
			continue
		var class_id := _ids[posmod(_selected + i - 1, _ids.size())]
		var row: Dictionary = _rows[class_id]
		card.bind(class_id, str(row.get("name", class_id)), _details(class_id, row),
				not _profile.hero_unlocked(class_id), i == 1)
	var available := _hero_available()
	_refresh_launch_actions()
	var unlock := $Actions/Unlock as Button
	unlock.visible = not available and not _ids.is_empty()
	var price := MetaProgress.HERO_UNLOCK_COST
	unlock.text = "Unlock for %d Gold" % price
	unlock.disabled = _profile.gold < price
	unlock.tooltip_text = "Need %d more Gold." % (price - _profile.gold) if unlock.disabled else "Unlock this hero for all future runs."
	$Gold.text = "%d Gold" % _profile.gold
	$UnlockError.text = ""
	$Position.text = "%d / %d" % [_selected + 1, _ids.size()] if not _ids.is_empty() else ""
	$Previous.disabled = _ids.size() < 2
	$Next.disabled = _ids.size() < 2

func _refresh_launch_actions() -> void:
	var available := _hero_available()
	var arena_ready := _profile.arena_unlocked(_arena)
	$Actions/Play.disabled = not _can_play_solo()
	var needs_party := _coop_hero()
	$Actions/Play.tooltip_text = "The Bard supports teammates. Choose Co-op from the Play menu." if needs_party else ""
	$HeroMode.text = "Co-op support" if needs_party else ""
	$Actions/Host.disabled = not (available and arena_ready)
	# The remote party uses its host's selection. The guest checks its own
	# progress against that arena when the host sends it.
	$Actions/Join.disabled = not available

func _coop_hero() -> bool:
	return not _ids.is_empty() and bool(_rows[_ids[_selected]].get("coop_only", false))

func _can_play_solo() -> bool:
	return _hero_available() and _profile.arena_unlocked(_arena) and not _coop_hero()

func _hero_available() -> bool:
	return not _ids.is_empty() and _profile.hero_unlocked(_ids[_selected])

func _details(class_id: String, row: Dictionary) -> String:
	var lines: PackedStringArray = [str(row.get("name", class_id))]
	lines.append("HP %d  ·  Armour %d  ·  Move %d" % [
		int(row.get("max_hp", 0.0)), int(row.get("armour", 0.0)), int(row.get("move_speed", 100.0))])
	lines.append("Damage %d  ·  Cast %d  ·  Crit %d%%" % [
		int(row.get("class_damage", 100.0)), int(row.get("cast_speed", 100.0)), int(row.get("crit_chance", 5.0))])
	for innate in row.get("innates", []):
		lines.append(str(innate.get("label", "")) + ("  (soon)" if innate.get("deferred", false) else ""))
	if bool(row.get("coop_only", false)):
		lines.append("Co-op support · No attacks")
	if not _profile.hero_unlocked(class_id):
		lines.append("Locked · Unlock for %d Gold" % MetaProgress.HERO_UNLOCK_COST)
	return "\n".join(lines)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed:
		return
	var arena := $Detail/Arena as OptionButton
	if arena.get_popup().visible:
		return
	if event.keycode == KEY_LEFT or event.keycode == KEY_RIGHT:
		_step(-1 if event.keycode == KEY_LEFT else 1)
		get_viewport().set_input_as_handled()

func _scroll(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	match event.button_index:
		MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_UP:
			_step(-1)
		MOUSE_BUTTON_WHEEL_RIGHT, MOUSE_BUTTON_WHEEL_DOWN:
			_step(1)
		_:
			return
	get_viewport().set_input_as_handled()

func _bind_arenas() -> void:
	var selector := get_node_or_null("Detail/Arena") as OptionButton
	if selector == null or selector.item_count > 0:
		return
	for title: String in ArenaCatalog.NAMES:
		selector.add_item(title)
	selector.item_selected.connect(_select_arena)
	select_arena(_arena)

func select_arena(id: int) -> void:
	var selector := get_node_or_null("Detail/Arena") as OptionButton
	if selector != null and ArenaCatalog.valid(id):
		_arena = id as ArenaCatalog.Map
		for map in ArenaCatalog.NAMES.size():
			var open := _profile.arena_unlocked(map)
			selector.set_item_text(map, ArenaCatalog.NAMES[map] + ("" if open else " · Locked"))
			selector.set_item_tooltip(map, "" if open else ArenaCatalog.unlock_hint(map))
		selector.select(id)
		$Detail/ArenaDescription.text = "%d m per lap. %s" % [int(ArenaCatalog.span_for(id)), ArenaCatalog.NOTES[id]]
		$Detail/ArenaLocked.text = "" if _profile.arena_unlocked(id) else ArenaCatalog.unlock_hint(id)
		_refresh_launch_actions()

func _select_arena(id: int) -> void:
	select_arena(id)
	arena_selected.emit(id)

func _wire_actions() -> void:
	if not $Previous.pressed.is_connected(_step.bind(-1)):
		$Previous.pressed.connect(_step.bind(-1))
		$Next.pressed.connect(_step.bind(1))
		for card in _cards:
			card.gui_input.connect(_scroll)
		$Carousel.gui_input.connect(_scroll)
	if not $Actions/Unlock.pressed.is_connected(_request_unlock):
		$Actions/Unlock.pressed.connect(_request_unlock)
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
## one action that starts a run, co-op offers hosting and joining.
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
	if not _hero_available() or not _profile.arena_unlocked(_arena):
		return
	host_requested.emit(_ids[_selected])

func _join_pressed() -> void:
	if not _hero_available():
		return
	join_requested.emit(_ids[_selected])

func _request_unlock() -> void:
	if not _ids.is_empty() and not _hero_available() and _profile.gold >= MetaProgress.HERO_UNLOCK_COST:
		unlock_requested.emit(_ids[_selected])
