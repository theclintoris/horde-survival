extends PanelContainer
class_name SpellHelp

## The `?` box: what the local player's spells actually do.
##
## Built in code and mounted on both screens from one place, so the level-up
## screen and the in-run HUD can never disagree about a spell. It reads the
## build's own context dictionary — the same one a card screen opens with — so
## nothing here is authored twice.

const PANEL_WIDTH := 396.0
const BUTTON_SIZE := 28.0
const BUTTON_TOP := 24.0
const PANEL_TOP := 62.0
const MARGIN := 26.0
const ICON_SIZE := 40.0
const SEPARATION := 10.0
## The width every wrapping label gets: the panel minus its margins, the icon
## and the gap beside it. Fixing it lets the box measure its own height before
## a frame of layout has run.
const TEXT_WIDTH := PANEL_WIDTH - 28.0 - ICON_SIZE - SEPARATION

const MUTED := Color(0.62, 0.75, 0.79)
const HEADLINE := Color(0.86, 0.91, 0.9)
const LEVEL := Color(0.64, 0.87, 0.9)
const TAG := Color(0.55, 0.78, 0.84)
const PANEL_BG := Color(0.045, 0.075, 0.095, 0.94)
const BORDER := Color(0.28, 0.43, 0.47)

var button: Button

var _rows: VBoxContainer
var _context: Dictionary = {}
var _open := false

## Creates the button and the panel under `parent` and returns the panel.
static func mount(parent: Control) -> SpellHelp:
	var help := SpellHelp.new()
	help.name = "SpellHelp"
	parent.add_child(help)
	help._install()
	return help

## One line per held spell, in slot order. Only the box's contents change, so a
## refresh while it is open keeps the reader's place in the list.
func show_context(context: Dictionary) -> void:
	_context = context
	refresh()

func refresh() -> void:
	if not is_instance_valid(_rows):
		return
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var held: Array = _context.get("abilities", [])
	if held.is_empty():
		_rows.add_child(_make_line("No spells yet", MUTED))
	else:
		for entry in held:
			if entry is Dictionary:
				_rows.add_child(row_for(entry))
	_reflow()

func toggle() -> void:
	if _open:
		close()
	else:
		show_help()

func show_help() -> void:
	if _is_blank():
		return
	_open = true
	show()
	_reflow()

func close() -> void:
	_open = false
	hide()

func is_open() -> bool:
	return _open

## The end-of-run overlay owns the screen; the box goes away with the run.
func set_available(available: bool) -> void:
	if is_instance_valid(button):
		button.visible = available
	if not available:
		close()

func row_count() -> int:
	return _rows.get_child_count() if is_instance_valid(_rows) else 0

func _install() -> void:
	_place(self, PANEL_TOP)
	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 10)
	add_child(content)
	var title := _make_line("Your spells", MUTED)
	title.add_theme_font_size_override("font_size", 15)
	content.add_child(title)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", 14)
	content.add_child(_rows)

	button = Button.new()
	button.name = "HelpButton"
	button.text = "?"
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color(0.78, 0.88, 0.90))
	_style(button)
	var parent := get_parent()
	if parent != null:
		parent.add_child(button)
		_place_button(button)
	button.pressed.connect(toggle)
	hide()

func _place(panel: Control, top: float) -> void:
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -MARGIN - PANEL_WIDTH
	panel.offset_right = -MARGIN
	panel.offset_top = top
	panel.offset_bottom = top
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	style_panel(panel)

## The one panel skin the spell readouts share: the `?` box and the bar's hover
## tip, so a spell's words look the same wherever they surface.
static func style_panel(target: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 14.0
	target.add_theme_stylebox_override("panel", style)

func _place_button(target: Button) -> void:
	target.anchor_left = 1.0
	target.anchor_right = 1.0
	target.offset_left = -MARGIN - BUTTON_SIZE
	target.offset_right = -MARGIN
	target.offset_top = BUTTON_TOP
	target.offset_bottom = BUTTON_TOP + BUTTON_SIZE

func _style(target: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = PANEL_BG
	normal.border_color = BORDER
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.12, 0.20, 0.24, 0.98)
	hover.border_color = Color(0.47, 0.84, 0.88)
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.16, 0.28, 0.32, 0.98)
	target.add_theme_stylebox_override("normal", normal)
	target.add_theme_stylebox_override("hover", hover)
	target.add_theme_stylebox_override("pressed", pressed)
	target.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

static func row_for(entry: Dictionary, definition: AbilityDef = null) -> HBoxContainer:
	var id := str(entry.get("ability_id", ""))
	var ranks: Dictionary = entry.get("aspects", {})
	var row := HBoxContainer.new()
	row.name = "Row_%s" % id
	row.add_theme_constant_override("separation", int(SEPARATION))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var icon := TextureRect.new()
	# Without IGNORE_SIZE a TextureRect's minimum is the art's own 256 px, and
	# the badge would dwarf the row it belongs to.
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.texture = IconSet.ability_icon(id)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)

	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 2)
	text.custom_minimum_size = Vector2(TEXT_WIDTH, 0.0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)

	if definition == null:
		definition = ClassKit.any_definition(id)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(head)
	var name_label := _make_solid(_display_name(definition, id), HEADLINE)
	name_label.add_theme_font_size_override("font_size", 18)
	head.add_child(name_label)
	var push := Control.new()
	push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	push.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(push)
	var level := _make_solid("%d" % level_of(ranks), LEVEL)
	level.add_theme_font_size_override("font_size", 15)
	head.add_child(level)

	var imbue := str(entry.get("imbue", ""))
	var effect := _make_plain(SpellText.effect_line(definition, ranks), MUTED)
	effect.add_theme_font_size_override("font_size", 16)
	text.add_child(effect)
	var tags := SpellText.tag_line(ranks)
	if tags != "":
		var tag_label := _make_plain(tags, TAG)
		tag_label.add_theme_font_size_override("font_size", 14)
		text.add_child(tag_label)

	for element in [imbue, str(entry.get("second_imbue", ""))]:
		var note := SpellText.imbue_note(element)
		if note == "":
			continue
		var imbue_label := _make_plain(note, ElementFx.color(element))
		imbue_label.add_theme_font_size_override("font_size", 14)
		text.add_child(imbue_label)
	return row

## One muted 12 px line that wraps inside the panel's text column.
static func _make_line(body: String, colour: Color) -> Label:
	var label := _make_plain(body, colour)
	label.custom_minimum_size = Vector2(TEXT_WIDTH, 0.0)
	return label

## A wrapping label with no width of its own: it takes the column it is given,
## so a row's name and level can share one line and the effect text can wrap
## under them without widening the panel.
static func _make_plain(body: String, colour: Color) -> Label:
	var label := _make_solid(body, colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

## A label that keeps its natural width — names and levels must never break
## mid-word, and an HBox would otherwise squeeze a wrapping label to nothing.
static func _make_solid(body: String, colour: Color) -> Label:
	var label := Label.new()
	label.text = body
	label.add_theme_color_override("font_color", colour)
	label.add_theme_font_size_override("font_size", 12)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

## The build's displayed level for one spell: one plus every rank it holds.
static func level_of(ranks: Dictionary) -> int:
	var total := 1
	for rank in ranks.values():
		total += int(rank)
	return total

static func _display_name(definition: AbilityDef, id: String) -> String:
	if definition == null:
		return id.replace("_", " ").capitalize()
	return definition.display_name

## Nothing to explain is not something to open: the button stays dead until the
## build actually holds a spell.
func _is_blank() -> bool:
	return _context.get("abilities", []).is_empty()

## The box is as tall as its contents; anchors keep its right edge still.
## Wrapped labels only know their height once a layout pass has run, so this
## measures on the next frame rather than in the same call that built the rows.
func _reflow() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	offset_bottom = offset_top + get_combined_minimum_size().y
