extends Control
class_name HistoryScreen

signal closed

const METRICS := {
	"runs": "Runs finished", "wins": "Victories", "kills": "Enemies defeated",
	"level_ups": "Level-ups", "highest_level": "Highest level", "most_kills": "Most kills in a run",
	"current_streak": "Current win streak", "best_streak": "Best win streak", "gold_earned": "Gold earned",
	"damage_dealt": "Damage dealt", "damage_received": "Damage received", "healing_given": "Healing given",
	"healing_received": "Healing received", "seconds_played": "Time played", "longest_run": "Longest run",
}
const GOLD := Color("#ffda7a")
const AQUA := Color("#a3e0d8")

@export var tile_style: StyleBox

var _history: AccountHistory
var _roster: Dictionary
var selected_id := ""
var _values: Dictionary = {}

func bind(history: AccountHistory, roster: Dictionary) -> void:
	_history = history
	_roster = roster
	var tabs := %Tabs as VBoxContainer
	var group := ButtonGroup.new()
	for key in [""] + roster.keys():
		var tab := Button.new()
		tab.custom_minimum_size.y = 42
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.toggle_mode = true
		tab.button_group = group
		tab.add_theme_font_size_override("font_size", 21)
		tab.text = _tab_name(key)
		tab.pressed.connect(show_totals.bind(key))
		tabs.add_child(tab)
	for key: String in METRICS:
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tile.add_theme_stylebox_override("panel", tile_style)
		%Metrics.add_child(tile)
		var items := VBoxContainer.new()
		items.alignment = BoxContainer.ALIGNMENT_CENTER
		items.add_theme_constant_override("separation", 4)
		tile.add_child(items)
		var caption := Label.new()
		caption.text = METRICS[key]
		caption.add_theme_color_override("font_color", Color("#aec4ca"))
		caption.add_theme_font_size_override("font_size", 19)
		items.add_child(caption)
		var value := Label.new()
		value.add_theme_font_size_override("font_size", 27)
		value.add_theme_color_override("font_color", GOLD if key in ["gold_earned", "best_streak", "highest_level"] else AQUA)
		items.add_child(value)
		_values[key] = value
	%Back.pressed.connect(closed.emit)
	(tabs.get_child(0) as Button).set_pressed_no_signal(true)
	show_totals("")
	if is_inside_tree():
		tabs.get_child(0).grab_focus()

func show_totals(class_id: String) -> void:
	selected_id = class_id
	var totals := _history.totals(class_id)
	%Heading.text = _tab_name(class_id)
	%Empty.visible = int(totals["runs"]) == 0
	for key: String in METRICS:
		var value := float(totals[key])
		var label := _values[key] as Label
		if key in AccountHistory.TIME_FIELDS:
			label.text = _duration(value)
		elif key in RunScore.FIELDS:
			label.text = "%.1f" % value
		else:
			label.text = str(int(value))

func _tab_name(class_id: String) -> String:
	if class_id.is_empty():
		return "All characters"
	return str(_roster[class_id].get("name", class_id.capitalize()))

static func _duration(seconds: float) -> String:
	var whole := floori(seconds)
	if whole >= 3600:
		return "%dh %02dm %02ds" % [whole / 3600, (whole / 60) % 60, whole % 60]
	return "%dm %02ds" % [whole / 60, whole % 60]
