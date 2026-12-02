extends Control
class_name SpellSlot

## One equipped spell on the bar: the art, a cooldown arc around it, and — when
## the pointer is over it — the same four lines the `?` box prints.
##
## Drawn rather than composed from nodes: an icon plus an arc is two draw calls,
## and the slot keeps its 76 px footprint whatever the spell is called.

const SIZE := 76.0
const ICON_SIZE := 68.0
const ARC_RADIUS := 35.0
const ARC_WIDTH := 3.0
const IMBUE_RADIUS := 33.0
const IMBUE_WIDTH := 2.0
const TIP_GAP := 10.0

const ARC := Color(0.31, 0.75, 0.78)
## Cooling uses a dim, desaturated tint rather than alpha: half-transparent art
## over bright grass turns to mud.
const COOLING_TINT := Color(0.60, 0.66, 0.70, 0.95)

var ability: Ability = null
var entry: Dictionary = {}
var tip: PanelContainer = null

var _texture: Texture2D = null
var _imbue := ""
var _fraction := 1.0

## `ability` may be null in tests; the slot still lays out and stays clickable.
func setup(source: Ability, imbue := "") -> void:
	ability = source
	_imbue = imbue
	custom_minimum_size = Vector2(SIZE, SIZE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	var id := ""
	if source != null and source.definition != null:
		id = source.definition.id
	_texture = IconSet.ability_icon(id) if id != "" else null
	entry = {
		"ability_id": id,
		"aspects": source.ranks if source != null else {},
		"imbue": imbue,
	}
	_build_tip()
	mouse_entered.connect(_show_tip)
	mouse_exited.connect(_hide_tip)

func icon() -> Texture2D:
	return _texture

func imbue() -> String:
	return _imbue

func fraction() -> float:
	return _fraction

func is_ready() -> bool:
	return _fraction >= 1.0

func set_fraction(value: float) -> void:
	_fraction = clampf(value, 0.0, 1.0)
	queue_redraw()

## No plate: the emblems carry their own ink outline and glow, so the bar reads
## the same way the cards do — art floating over the meadow. A ready spell draws
## nothing at all; the arc only appears while it is actually cooling down, which
## keeps a full bar of ready spells completely bare.
func _draw() -> void:
	var centre := size * 0.5
	if _texture != null:
		var tint := Color.WHITE if is_ready() else COOLING_TINT
		var rect := Rect2(centre - Vector2(ICON_SIZE, ICON_SIZE) * 0.5,
				Vector2(ICON_SIZE, ICON_SIZE))
		draw_texture_rect(_texture, rect, false, tint)
	if _imbue != "":
		var dot := centre + Vector2(SIZE * 0.30, SIZE * 0.30)
		draw_circle(dot, IMBUE_RADIUS * 0.28 + 1.5, Color(0.02, 0.04, 0.05, 0.8), true, -1.0, true)
		draw_circle(dot, IMBUE_RADIUS * 0.28, ElementFx.color(_imbue), true, -1.0, true)
	var sweep := TAU * _fraction
	if sweep > 0.0 and sweep < TAU - 0.001:
		draw_arc(centre, ARC_RADIUS, -PI * 0.5, -PI * 0.5 + sweep, 48, ARC,
				ARC_WIDTH, true)

## The tip floats above the slot and never takes the pointer: moving towards it
## leaves the slot, which is exactly when it should close.
func _build_tip() -> void:
	tip = PanelContainer.new()
	tip.name = "Tip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.custom_minimum_size = Vector2(SpellHelp.PANEL_WIDTH, 0.0)
	tip.anchor_left = 0.5
	tip.anchor_right = 0.5
	tip.anchor_top = 0.0
	tip.anchor_bottom = 0.0
	tip.offset_left = -SpellHelp.PANEL_WIDTH * 0.5
	tip.offset_right = SpellHelp.PANEL_WIDTH * 0.5
	tip.offset_top = -TIP_GAP
	tip.offset_bottom = -TIP_GAP
	tip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tip.z_index = 5
	SpellHelp.style_panel(tip)
	tip.add_child(SpellHelp.row_for(entry, ability.definition if ability != null else null))
	tip.hide()
	add_child(tip)

func _show_tip() -> void:
	if is_instance_valid(tip):
		tip.show()

func _hide_tip() -> void:
	if is_instance_valid(tip):
		tip.hide()
