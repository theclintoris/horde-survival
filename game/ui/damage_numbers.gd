extends Node3D
class_name DamageNumbers

## Floating combat text at a world position: what a hit took off an enemy, and
## what a body lost or a shield soaked. A fixed pool of billboarded labels, so a
## hundred simultaneous hits never allocate mid-frame.

const POOL := 32
const LIFE := 0.7
const RISE := 1.1
## Height above the hit point the number starts at, so it does not sit in the body.
const LIFT := 1.0
const DOT_LIMIT := 12
const DOT_COLORS := {"burn": Color(1.0, 0.54, 0.24), "poison": Color(0.66, 1.0, 0.33)}

const COLOR_DEALT := Color(1.0, 1.0, 1.0)
const COLOR_CRIT := Color(1.0, 0.62, 0.2)
const COLOR_LOST := Color(1.0, 0.35, 0.32)
const COLOR_SOAK := Color(0.45, 0.75, 1.0)

var _labels: Array[Label3D] = []
var _colors: Array[Color] = []
var _origins: Array[Vector3] = []
var _life: Array[float] = []
var _next := 0
var _is_dot: Array[bool] = []

func _ready() -> void:
	_ensure_pool()

func show_hit(at: Vector3, amount: float, crit := false) -> void:
	if amount <= 0.0:
		return
	_show(at, "%d" % roundi(amount), COLOR_CRIT if crit else COLOR_DEALT, 52 if crit else 40)

func show_status_hit(at: Vector3, amount: float, status: String) -> void:
	if not DOT_COLORS.has(status) or amount <= 0.0:
		return
	var active := 0
	for i in _life.size():
		if _life[i] > 0.0 and _is_dot[i]:
			active += 1
	if active >= DOT_LIMIT or active_count() >= POOL:
		return
	var offset := -0.56 if status == "burn" else 0.56
	var shown := str(roundi(amount)) if is_equal_approx(amount, roundf(amount)) else ("%.1f" % maxf(amount, 0.1))
	_show(at + Vector3(offset, 0.95, 0.0), shown, DOT_COLORS[status], 36, true)

func show_taken(at: Vector3, lost: float, absorbed: float) -> void:
	if lost > 0.0:
		_show(at, "%d" % roundi(lost), COLOR_LOST, 34)
	if absorbed > 0.0:
		_show(at + Vector3(0.42, 0.0, 0.0), "%d" % roundi(absorbed), COLOR_SOAK, 28)

func tick(delta: float) -> void:
	for index in _labels.size():
		if _life[index] <= 0.0:
			continue
		_life[index] = maxf(0.0, _life[index] - delta)
		var progress := 1.0 - _life[index] / LIFE
		var label := _labels[index]
		label.position = _origins[index] + Vector3(0.0, RISE * progress, 0.0)
		var color := _colors[index]
		label.modulate = Color(color.r, color.g, color.b, maxf(0.0, 1.0 - progress * progress))
		if _life[index] <= 0.0:
			label.visible = false

func rebase(shift: Vector3) -> void:
	for i in _labels.size():
		if _life[i] > 0.0:
			_origins[i] += shift
			_labels[i].position += shift

func active_count() -> int:
	var live := 0
	for remaining in _life:
		if remaining > 0.0:
			live += 1
	return live

func label_text(index: int) -> String:
	return _labels[index].text if index >= 0 and index < _labels.size() else ""

func label_position(index: int) -> Vector3:
	return _labels[index].position if index >= 0 and index < _labels.size() else Vector3.ZERO

func _show(at: Vector3, text: String, color: Color, font_size: int, dot := false) -> void:
	_ensure_pool()
	var index := _claim()
	var label := _labels[index]
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.010 if dot else 0.0025
	label.modulate = color
	_colors[index] = color
	_is_dot[index] = dot
	_origins[index] = at + Vector3(0.0, LIFT, 0.0)
	_life[index] = LIFE
	label.position = _origins[index]
	label.visible = true

func _ensure_pool() -> void:
	if _labels.size() == POOL:
		return
	for index in POOL:
		var label := Label3D.new()
		label.name = "Damage%d" % index
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.outline_size = 8
		label.pixel_size = 0.0025
		label.font_size = 40
		label.visible = false
		add_child(label)
		_labels.append(label)
		_colors.append(COLOR_DEALT)
		_origins.append(Vector3.ZERO)
		_life.append(0.0)
		_is_dot.append(false)

## The oldest free slot, or the one the round robin points at when all are busy.
func _claim() -> int:
	for step in POOL:
		var index := (_next + step) % POOL
		if _life[index] <= 0.0:
			_next = (index + 1) % POOL
			return index
	var busy := _next
	_next = (_next + 1) % POOL
	return busy
