extends Control
class_name CardScreen

signal reroll_requested
signal banish_requested
signal lock_requested
signal finalise_requested

const CARD_VIEW := preload("res://ui/card_view.tscn")
## The shared Finalise button locks the spell build once all four slots are
## held: it stops Learn and Replace for the rest of the run.
const LOCK_LABEL := "Lock in spells"

var model: CardScreenModel = null
var hovered_index := -1
## The `?` box, mounted on the first bind. Its button rides the top-right corner
## so a player choosing a card can check what a spell already does.
var spell_help: SpellHelp = null

func bind(new_model: CardScreenModel) -> void:
	# Guard the rebind: connecting `_close` to the same signal twice logs
	# "Signal 'picked' is already connected", and leaving the old model
	# connected would tick a dead timer behind the live screen.
	if model != null:
		model.picked.disconnect(_close)
		model.timed_out.disconnect(_close)
	model = new_model
	model.picked.connect(_close)
	model.timed_out.connect(_close)
	_connect_actions()
	_build_offers()
	refresh_actions()
	refresh_help()

## Mounts the `?` box once and points it at the offers' own build context.
func _ensure_help() -> SpellHelp:
	if is_instance_valid(spell_help):
		return spell_help
	spell_help = SpellHelp.mount(self)
	return spell_help

func refresh_help() -> void:
	if model == null:
		return
	_ensure_help().show_context(model.state)

## True only while the build can still change shape: every slot held and the
## run not yet locked in. Reads the screen's own state, so a rebind keeps it
## honest, and a locked build hides the button for good.
func lock_visible() -> bool:
	if model == null:
		return false
	var state := model.state
	if bool(state.get("finalised", false)):
		return false
	var held: Array = state.get("abilities", [])
	# A guest's context may carry only the count; the array is preferred when
	# it is there because the model does not trust the caller to keep the two
	# in sync.
	var count := held.size() if not held.is_empty() else int(state.get("ability_count", 0))
	return count >= int(state.get("slots", 4))

## Points the shared Finalise button at the lock-in. Safe on every draw and
## after a finalise: it only re-states the label and visibility, so it never
## adds children or leaves a stale button behind.
func refresh_actions() -> void:
	if not has_node("Actions/Finalise"):
		return
	var button: Button = get_node("Actions/Finalise")
	button.text = LOCK_LABEL
	button.visible = lock_visible()

## A guest only picks: the draft actions change the offer set, which the host
## owns in co-op. Hiding the row leaves the buttons connected but unreachable.
func set_actions_visible(visible: bool) -> void:
	if not has_node("Actions"):
		return
	var actions: Control = get_node("Actions")
	actions.visible = visible

func _connect_actions() -> void:
	# The scene's _ready does not fire in the headless harness, so the action
	# buttons are wired here; a rebind must not connect them twice.
	if not has_node("Actions"):
		return
	_link_button("Actions/Reroll", _on_reroll)
	_link_button("Actions/Banish", _on_banish)
	_link_button("Actions/Lock", _on_lock)
	_link_button("Actions/Finalise", _on_finalise)
	for stat in ["Reroll", "Banish", "Lock"]:
		var button := get_node("Actions/" + stat) as Button
		button.icon = IconSet.meta_stat_icon(stat)
		button.add_theme_constant_override("icon_max_width", 30)
		button.tooltip_text = Shop.DESCRIPTIONS[stat]

func _link_button(path: String, handler: Callable) -> void:
	var button: Button = get_node(path)
	if not button.pressed.is_connected(handler):
		button.pressed.connect(handler)

func bind_scrolls(rows: Array, on_pick: Callable) -> void:
	# A scroll is not a card: a catalogue row has no `stat`, `base` or `rarity`,
	# so CardText.face would print `+0%` and the card model's auto-pick would
	# emit an empty pick. The screen's shell is reused without a model, which
	# also leaves `_process` and `_update_countdown` with nothing to tick.
	if is_instance_valid(spell_help):
		spell_help.set_available(false)
	var actions: Control = get_node("Actions")
	actions.hide()
	var countdown: Control = get_node("Countdown")
	countdown.hide()
	var title: Label = get_node("Title")
	title.text = "Choose a scroll"
	var box: HBoxContainer = get_node("Offers")
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for i in rows.size():
		var row: Dictionary = rows[i]
		var button := Button.new()
		button.text = "%s - %s %s" % [
			str(row.get("name", "")),
			str(row.get("kind", "")),
			CardText.fmt(float(row.get("value", 0.0))),
		]
		box.add_child(button)
		button.pressed.connect(on_pick.bind(i))
		if i == 0 and button.is_inside_tree():
			button.grab_focus()

func _build_offers() -> void:
	var box: HBoxContainer = get_node("Offers")
	for child in box.get_children():
		# A reroll rebinds in the same frame; removing right away keeps the
		# stale cards from sharing the row with the fresh ones.
		box.remove_child(child)
		child.queue_free()
	hovered_index = -1
	for i in model.offers.size():
		var view: CardView = CARD_VIEW.instantiate()
		box.add_child(view)
		view.bind(model.offers[i], model.state)
		view.pressed.connect(choose.bind(i))
		view.mouse_entered.connect(_on_hover.bind(i))
		if i == 0 and view.is_inside_tree():
			view.grab_focus()
	_update_countdown()

func _on_hover(index: int) -> void:
	hovered_index = index

func _on_reroll() -> void:
	reroll_requested.emit()

func _on_banish() -> void:
	banish_requested.emit()

func _on_lock() -> void:
	lock_requested.emit()

func _on_finalise() -> void:
	finalise_requested.emit()

func _update_countdown() -> void:
	var countdown: Label = $Countdown
	countdown.text = "Auto-pick in %d s" % ceili(maxf(0.0, model.seconds_left))

func _process(delta: float) -> void:
	if model != null:
		model.tick(delta)
		_update_countdown()

func choose(index: int) -> void:
	if model != null:
		model.choose(index)

func _close(_card: Dictionary) -> void:
	hide()
	queue_free()
