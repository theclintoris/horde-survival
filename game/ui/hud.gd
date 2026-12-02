extends Control
class_name Hud

signal restart_requested
signal play_menu_requested

const DEBUFF_HOVER := preload("res://ui/debuff_hover.gd")

@onready var clock_label: Label = $Top/Content/Clock
@onready var level_label: Label = $Stats/Content/Level
@onready var ability_label: Label = $Stats/Content/Ability
@onready var health_bar: ProgressBar = $Stats/Content/Health
@onready var health_value: Label = $Stats/Content/Health/Value
@onready var xp_bar: ProgressBar = $Stats/Content/Xp
@onready var frames_label: Label = $Frames
@onready var result: Control = $Result
@onready var result_title: Label = $Result/Panel/Content/Title
@onready var result_detail: Label = $Result/Panel/Content/Detail
@onready var restart: Button = $Result/Panel/Content/Actions/Restart

var clock: RunClock
var xp: XpPool
var player: Wizard
var build: BuildState
## The build's whole equipped list, pushed by `Main._sync_abilities()` whenever
## the kit changes. Empty means no build has been synced yet, and the label
## falls back to the opener the HUD always used to print.
var ability_text := ""
## The live abilities behind the bar, pushed by `Main` on every sync. The bar
## reads their readiness itself each frame.
var abilities: Array = []
## The spell bar, built on first push so `hud.tscn` keeps only the fixed readouts.
var spell_bar: SpellBar = null
## The `?` box, mounted on the first push for the same reason. `hud.tscn` stays
## a fixed readout and both the button and the panel are code.
var spell_help: SpellHelp = null
var boss_name := ""
var _arrow: Polygon2D = null
var _arrow_label: Label = null
## The second player's two lines. They are built in `_ready` rather than in the
## scene so a solo `hud.tscn` stays exactly as it was; both start hidden.
var _partner_label: Label = null
var _partner_revive: Label = null
var boss_fraction := 0.0

func _ready() -> void:
	_ensure_partner_labels()
	_ensure_help()
	var debuff_hover := DEBUFF_HOVER.new()
	debuff_hover.name = "DebuffHover"
	add_child(debuff_hover)
	# The bar now carries the equipped names, so the old one-line readout in the
	# stats stack is retired. Its text stays available for the tests and for the
	# unsynced fallback a bare HUD still prints.
	if is_instance_valid(ability_label):
		ability_label.visible = false

## Builds the spell bar a single time and hangs it along the bottom-centre.
func _ensure_bar() -> SpellBar:
	if is_instance_valid(spell_bar):
		return spell_bar
	spell_bar = SpellBar.new()
	spell_bar.name = "SpellBar"
	spell_bar.anchor_left = 0.5
	spell_bar.anchor_right = 0.5
	spell_bar.anchor_top = 1.0
	spell_bar.anchor_bottom = 1.0
	spell_bar.offset_left = -320.0
	spell_bar.offset_right = 320.0
	# Tall enough for the 76 px icons; the bar reads as art now, not a caption
	# strip, so it sits 60 px clear of the bottom edge.
	spell_bar.offset_top = -136.0
	spell_bar.offset_bottom = -60.0
	spell_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(spell_bar)
	return spell_bar

## Replaces the bar's slots with the run's equipped abilities. `imbue` is the
## build's current element, printed on the weapon slot only.
func set_abilities(next: Array, imbue := "") -> void:
	abilities = next.duplicate()
	_ensure_bar().refresh(abilities, imbue)
	refresh_help()

## Mounts the `?` box once and points it at the bound build.
func _ensure_help() -> SpellHelp:
	if is_instance_valid(spell_help):
		return spell_help
	spell_help = SpellHelp.mount(self)
	return spell_help

## Re-reads the build, so a spell learned or ranked in this run shows up the
## next time the box is opened. A HUD driven without a build (a test) keeps the
## button hidden rather than explaining nothing.
func refresh_help() -> void:
	if build == null:
		return
	_ensure_help().show_context(build.as_context())

## Builds the partner labels inside the normal stats stack, so the scene needs
## no new node and a test-driven HUD can create them off-tree too.
func _ensure_partner_labels() -> void:
	if not is_instance_valid(_partner_label):
		_partner_label = _make_partner_label("Partner")
	if not is_instance_valid(_partner_revive):
		_partner_revive = _make_partner_label("PartnerRevive")

func _make_partner_label(node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.add_theme_font_size_override("font_size", 12)
	label.visible = false
	var content := get_node_or_null("Stats/Content")
	if content != null:
		content.add_child(label)
	else:
		add_child(label)
	return label

## The second player's health and, while they are down, how far their revive bar
## has filled: "Down 62%" is the share of `Party.REVIVE_SECONDS` a helper has
## already stood for. A negative fraction means there is no partner at all.
func show_partner(health_fraction: float, state: int, revive_progress: float) -> void:
	_ensure_partner_labels()
	if health_fraction < 0.0:
		hide_partner()
		return
	_partner_label.text = "Partner %d%%" % int(round(clampf(health_fraction, 0.0, 1.0) * 100.0))
	_partner_label.show()
	if state == PartyMember.State.DOWNED:
		var filled := clampf(revive_progress / Party.REVIVE_SECONDS, 0.0, 1.0)
		_partner_revive.text = "Down %d%%" % int(round(filled * 100.0))
		_partner_revive.show()
	else:
		_partner_revive.hide()

## No second player in the run: both partner lines go away.
func hide_partner() -> void:
	if is_instance_valid(_partner_label):
		_partner_label.hide()
	if is_instance_valid(_partner_revive):
		_partner_revive.hide()

func bind(new_clock: RunClock, new_xp: XpPool, new_player: Wizard, new_build: BuildState) -> void:
	clock = new_clock
	xp = new_xp
	player = new_player
	build = new_build

func _process(_delta: float) -> void:
	if clock == null:
		return
	var seconds := int(clock.time)
	clock_label.text = "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	level_label.text = "Level %d" % xp.level
	var element := "" if build.imbue.is_empty() else "  /  " + build.imbue
	# A synced build prints its own list; an unsynced one falls back to the
	# opener, which is what a HUD driven without `Main` (a test) sees.
	if is_instance_valid(ability_label):
		if ability_text != "":
			ability_label.text = ability_text
		else:
			ability_label.text = "Arcane Bolt %d%s" % [build.ability_level, element]
	if is_instance_valid(spell_bar):
		spell_bar.tick(_delta)
	health_bar.max_value = player.max_health
	health_bar.value = player.health
	health_value.text = "HP  %d / %d" % [ceili(player.health), ceili(player.max_health)]
	xp_bar.max_value = xp.next_threshold()
	xp_bar.value = xp.experience
	frames_label.visible = OS.is_debug_build()
	if frames_label.visible:
		frames_label.text = "%d fps" % Engine.get_frames_per_second()

func show_result(survived: bool, kills: int, personal: Dictionary = {}, gold := 0, elapsed := -1.0, unlocked_arena := "") -> void:
	_process(0.0)
	if is_instance_valid(spell_help):
		spell_help.set_available(false)
	result_title.text = "Run complete" if survived else "Run ended"
	var seconds := elapsed if elapsed >= 0.0 else (clock.time if clock != null else 0.0)
	var duration := "%d:%02d" % [floori(seconds / 60.0), floori(seconds) % 60]
	result_detail.text = "%s  ·  %d enemies defeated" % [
		"Time survived " + duration if survived else "Hero fell at " + duration, kills]
	var totals := RunScore.validated(personal)
	for field: StringName in RunScore.FIELDS:
		var value := $Result/Panel/Content/Stats.get_node(NodePath(field)) as Label
		value.text = "%.1f" % totals[field]
	_show_ability_damage(totals["abilities"], seconds)
	$Result/Panel/Content/Gold.text = "%d Gold earned" % gold
	var unlock := $Result/Panel/Content/ArenaUnlocked as Label
	unlock.visible = not unlocked_arena.is_empty()
	unlock.text = "%s unlocked" % unlocked_arena
	result.show()
	if is_inside_tree():
		restart.grab_focus()

func _show_ability_damage(damage: Dictionary, seconds: float) -> void:
	var section := $Result/Panel/Content/Breakdown as VBoxContainer
	var rows := $Result/Panel/Content/Breakdown/Scroll/Rows as VBoxContainer
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	section.visible = not damage.is_empty()
	var ids := damage.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return damage[a] > damage[b] if damage[a] != damage[b] else a < b
	)
	for id: String in ids:
		var name_text := str(ClassKit.any_row(id).get("name", "Other damage" if id == "other" else id.capitalize()))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		rows.add_child(line)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(34, 34)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = IconSet.ability_icon(id)
		icon.tooltip_text = name_text
		line.add_child(icon)
		var name_label := Label.new()
		name_label.text = name_text
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		var total := float(damage[id])
		var dps := total / seconds if seconds > 0.0 else 0.0
		for value: float in [total, dps]:
			var label := Label.new()
			label.custom_minimum_size.x = 95
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			label.text = "%.1f" % value
			line.add_child(label)

## Points at the nearest scroll when it is off screen: the arrow rides the frame
## edge closest to it, so a scroll dropped behind the camera is still findable.
## `camera` may be null in a headless test, in which case the arrow hides.
func show_scroll_arrow(pickup: Node3D, camera: Camera3D, player_at: Vector3, span := Torus.SPAN) -> void:
	var arrow := _ensure_arrow()
	# A screen driven outside the tree (a headless test) has no camera to project
	# with, so the arrow simply stays hidden.
	if pickup == null or camera == null or not is_inside_tree() or not camera.is_inside_tree():
		arrow.visible = false
		if _arrow_label != null:
			_arrow_label.visible = false
		return
	var screen := camera.unproject_position(pickup.global_position)
	var size := get_viewport_rect().size
	var margin := 34.0
	var inside := Rect2(Vector2(margin, margin), size - Vector2(margin, margin) * 2.0).has_point(screen)
	arrow.visible = not inside
	if arrow.visible:
		var edge := edge_point(screen - size * 0.5, size, margin)
		arrow.position = edge["position"]
		arrow.rotation = edge["rotation"]
		var away := Torus.wrap_point(pickup.global_position - player_at, span).length()
		var label := _ensure_arrow_label()
		label.text = distance_text(away)
		label.position = edge["position"] + Vector2(-14.0, 14.0)
		label.visible = true
	elif _arrow_label != null:
		_arrow_label.visible = false

## "34 m" rather than "34.4 m": the arrow is a signpost, not an instrument.
static func distance_text(meters: float) -> String:
	return "%d m" % int(round(meters))

func _ensure_arrow_label() -> Label:
	if _arrow_label == null or not is_instance_valid(_arrow_label):
		_arrow_label = Label.new()
		_arrow_label.name = "ScrollDistance"
		_arrow_label.add_theme_font_size_override("font_size", 15)
		_arrow_label.add_theme_color_override("font_color", Color(1.0, 0.87, 0.55))
		_arrow_label.visible = false
		add_child(_arrow_label)
	return _arrow_label

## Where an off-screen direction hits the frame: the position on the inset
## rectangle closest to the target, and the angle the arrow should point.
static func edge_point(direction: Vector2, size: Vector2, margin: float) -> Dictionary:
	var half := size * 0.5 - Vector2(margin, margin)
	var reach := INF
	if absf(direction.x) > 0.001:
		reach = minf(reach, half.x / absf(direction.x))
	if absf(direction.y) > 0.001:
		reach = minf(reach, half.y / absf(direction.y))
	if reach == INF:
		reach = 0.0
	return {
		"position": size * 0.5 + direction * reach,
		"rotation": direction.angle(),
	}

func _ensure_arrow() -> Polygon2D:
	if _arrow == null or not is_instance_valid(_arrow):
		_arrow = Polygon2D.new()
		_arrow.name = "ScrollArrow"
		_arrow.polygon = PackedVector2Array([
			Vector2(16, 0), Vector2(-10, -11), Vector2(-5, 0), Vector2(-10, 11),
		])
		_arrow.color = Color(1.0, 0.87, 0.55)
		_arrow.visible = false
		add_child(_arrow)
	return _arrow

func show_boss(new_name: String, fraction: float) -> void:
	boss_name = new_name
	boss_fraction = fraction
	var boss := get_node_or_null("Top/Content/Boss") as Label
	if boss != null:
		boss.text = new_name
		boss.show()
	var bar := get_node_or_null("Top/Content/BossBar") as ProgressBar
	if bar != null:
		bar.value = fraction
		bar.show()

func show_boss_cast(phase: int, attack: String) -> void:
	var label := get_node_or_null("Top/Content/BossCast") as Label
	if label != null:
		label.text = "Phase %d" % phase if attack == "" else "Phase %d · %s" % [phase, attack]
		label.show()
		var map_label := get_node_or_null("MapName") as Label
		if map_label != null:
			map_label.hide()

func hide_boss() -> void:
	var cast := get_node_or_null("Top/Content/BossCast") as Label
	if cast != null:
		cast.hide()
	var map_label := get_node_or_null("MapName") as Label
	if map_label != null:
		map_label.show()
	boss_name = ""
	boss_fraction = 0.0
	var boss := get_node_or_null("Top/Content/Boss") as Label
	if boss != null:
		boss.text = ""
		boss.hide()
	var bar := get_node_or_null("Top/Content/BossBar") as ProgressBar
	if bar != null:
		bar.hide()

func _on_restart_pressed() -> void:
	restart_requested.emit()

func _on_play_menu_pressed() -> void:
	play_menu_requested.emit()
