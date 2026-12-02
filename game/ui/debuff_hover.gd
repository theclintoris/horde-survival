extends PanelContainer

const TEXT := {
	"charmed": ["Charmed", "Follows the Bard without attacking."],
	"burn": ["Burn", "Deals fire damage over time."],
	"poison": ["Poison", "Deals damage over time.\nEach stack adds its own damage."],
	"chilled": ["Chilled", "Slows movement and attacks."],
	"corroded": ["Corroded", "Marks the target with acid.\nArmour reduction is pending."],
	"soaked": ["Soaked", "Marks the target with water.\nThis mark has no additional effect."],
}
const WIDTH := 260.0

var _title: Label
var _detail: Label
var _status := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 6
	SpellHelp.style_panel(self)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.custom_minimum_size.x = WIDTH
	content.add_theme_constant_override("separation", 3)
	add_child(content)
	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_color_override("font_color", SpellHelp.HEADLINE)
	content.add_child(_title)
	_detail = Label.new()
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.add_theme_font_size_override("font_size", 14)
	_detail.add_theme_color_override("font_color", SpellHelp.MUTED)
	content.add_child(_detail)
	hide()

func _process(_delta: float) -> void:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d()
	if camera == null or get_tree().paused or viewport.gui_get_hovered_control() != null:
		hide()
		return
	var cursor := viewport.get_mouse_position()
	var badge := badge_at(camera, cursor, get_tree().get_nodes_in_group(IconSet.DEBUFF_BADGES))
	if badge == null:
		hide()
		return
	var status := str(badge.get_meta(&"debuff", ""))
	if not TEXT.has(status):
		hide()
		return
	if status != _status:
		_status = status
		_title.text = TEXT[status][0]
		_detail.text = TEXT[status][1]
		reset_size()
	var bounds := viewport.get_visible_rect()
	var extent := size.max(get_combined_minimum_size())
	var next := cursor + Vector2(17, 19)
	if next.y + extent.y > bounds.end.y:
		next.y = cursor.y - extent.y - 14
	next = next.clamp(bounds.position, (bounds.end - extent).max(bounds.position))
	global_position = get_canvas_transform().affine_inverse() * next
	show()

## Sprite offsets are in texture pixels, along the billboard's camera axes.
## Use the drawn badge to pick the hit area, without interacting with physics.
static func badge_at(camera: Camera3D, cursor: Vector2, badges: Array) -> Sprite3D:
	var nearest: Sprite3D
	var depth := INF
	var view := camera.get_camera_transform()
	for node in badges:
		var badge := node as Sprite3D
		if badge == null or not badge.is_visible_in_tree() or badge.texture == null:
			continue
		if camera.is_position_behind(badge.global_position):
			continue
		var rect := badge_rect(camera, badge, view.basis)
		if not rect.has_point(cursor):
			continue
		var distance := view.basis.z.dot(view.origin - badge.global_position)
		if distance < depth:
			depth = distance
			nearest = badge
	return nearest

static func badge_rect(camera: Camera3D, badge: Sprite3D, axes: Basis) -> Rect2:
	var right := axes.x * badge.pixel_size
	var up := axes.y * badge.pixel_size
	var centre := badge.global_position + right * badge.offset.x + up * badge.offset.y
	var half := badge.texture.get_size() * 0.5
	var first := camera.unproject_position(centre - right * half.x + up * half.y)
	var last := camera.unproject_position(centre + right * half.x - up * half.y)
	return Rect2(first, last - first).abs()
