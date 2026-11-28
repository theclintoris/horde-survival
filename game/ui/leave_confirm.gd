class_name LeaveConfirm
extends Control

## The "leave this run?" panel. It is built in code and owned by `Main` so the
## arena scene needs no new node. It runs while the tree is paused, which is how
## it can freeze a run and still answer Escape to stay.

signal leave_requested
signal stay_requested

const FADE := Color(0.02, 0.03, 0.04, 0.72)
const PANEL_FILL := Color(0.045, 0.075, 0.095, 0.96)
const PANEL_BORDER := Color(0.28, 0.43, 0.47)
const BTN_IDLE := Color(0.115, 0.18, 0.22)
const BTN_HOVER := Color(0.18, 0.28, 0.33)

var leave_button: Button = null
var stay_button: Button = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()

func _build() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = FADE
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.name = "Centre"
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", _panel_style())
	centre.add_child(panel)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 16)
	panel.add_child(rows)
	var title := Label.new()
	title.name = "Title"
	title.text = "Leave this run?"
	title.add_theme_font_size_override("font_size", 24)
	rows.add_child(title)
	var note := Label.new()
	note.name = "Note"
	note.text = "The run's progress is lost."
	note.add_theme_font_size_override("font_size", 15)
	note.modulate = Color(0.75, 0.82, 0.84)
	rows.add_child(note)
	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(buttons)
	stay_button = _make_button(buttons, "Stay", "Stay")
	leave_button = _make_button(buttons, "Leave", "Leave")
	stay_button.pressed.connect(func() -> void: stay_requested.emit())
	leave_button.pressed.connect(func() -> void: leave_requested.emit())

func _make_button(parent: Control, label: String, node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = label
	button.custom_minimum_size = Vector2(120.0, 38.0)
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_stylebox_override("normal", _button_style(BTN_IDLE))
	button.add_theme_stylebox_override("hover", _button_style(BTN_HOVER))
	button.add_theme_stylebox_override("pressed", _button_style(BTN_HOVER))
	button.add_theme_stylebox_override("focus", _button_style(BTN_HOVER))
	parent.add_child(button)
	return button

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_FILL
	style.border_color = PANEL_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 18.0
	style.content_margin_bottom = 18.0
	return style

func _button_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(6)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style

## Escape means stay: the panel only exists because the player asked to leave.
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.keycode == KEY_ESCAPE:
		stay_requested.emit()
		get_viewport().set_input_as_handled()

func open() -> void:
	visible = true
	if is_inside_tree() and stay_button != null:
		stay_button.grab_focus.call_deferred()
