extends Node3D
class_name ElementFx

## Short-lived element effects: an impact burst at every hit and an arc for two
## bodies a chain jumps between. Both pools are pure code (no scene, no art) so a
## run always has them. Colours are the element's own so a blind-read screenshot
## still tells you what landed.

const BURST_POOL := 32
const ARC_POOL := 48
const BURST_LIFE := 0.28
const ARC_LIFE := 0.14

const COLORS := {
	"Fire": Color(1.0, 0.45, 0.16),
	"Water": Color(0.42, 0.72, 1.0),
	"Lightning": Color(0.70, 0.86, 1.0),
	"Poison": Color(0.52, 0.86, 0.36),
	"Acid": Color(0.78, 0.90, 0.28),
	"Ice": Color(0.72, 0.94, 1.0),
	"Light": Color(1.0, 0.92, 0.62),
	"Death": Color(0.62, 0.32, 0.78),
}

var _bursts: Array[MeshInstance3D] = []
var _burst_mats: Array[StandardMaterial3D] = []
var _burst_life: Array[float] = []
var _burst_at: Array[Vector3] = []
var _burst_next := 0

var _arcs: Array[MeshInstance3D] = []
var _arc_mats: Array[StandardMaterial3D] = []
var _arc_life: Array[float] = []
var _arc_next := 0

static func color(element: String) -> Color:
	return COLORS.get(element, Color(0.92, 0.94, 1.0))

func _ready() -> void:
	_ensure()

## A hit landed: a small ball of the element's colour swells and fades at the
## point of impact.
func burst(at: Vector3, element: String) -> void:
	_ensure()
	var i := _burst_next % BURST_POOL
	_burst_next += 1
	var node := _bursts[i]
	node.position = at
	node.scale = Vector3.ONE * 0.22
	node.visible = true
	var tint := color(element)
	_burst_mats[i].albedo_color = tint
	_burst_mats[i].emission = tint
	_burst_life[i] = BURST_LIFE
	_burst_at[i] = at

## A chain jumped from one body to another: a jagged bolt made of three short
## segments, so the eye reads lightning rather than a straight bar.
func arc(from: Vector3, to: Vector3, element: String = "Lightning") -> void:
	var span := from.distance_to(to)
	if span < 0.02:
		return
	_ensure()
	var direction := (to - from) / span
	var side := direction.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = direction.cross(Vector3.RIGHT)
	side = side.normalized()
	var jitter := maxf(0.05, span * 0.10)
	var previous := from
	for i in 4:
		var next := to if i == 3 else from + direction * (span * float(i + 1) / 4.0)
		if i > 0 and i < 3:
			next += side * randf_range(-jitter, jitter)
		_draw_segment(previous, next, element)
		previous = next

func _draw_segment(from: Vector3, to: Vector3, element: String) -> void:
	var i := _arc_next % ARC_POOL
	_arc_next += 1
	var node := _arcs[i]
	var tint := color(element)
	_arc_mats[i].albedo_color = tint
	_arc_mats[i].emission = tint
	node.position = (from + to) * 0.5
	node.look_at_from_position(node.position, to, Vector3.UP)
	node.scale = Vector3(1.0, 1.0, maxf(0.05, from.distance_to(to)))
	node.visible = true
	_arc_life[i] = ARC_LIFE

func tick(delta: float) -> void:
	for i in _bursts.size():
		if not _bursts[i].visible:
			continue
		_burst_life[i] -= delta
		if _burst_life[i] <= 0.0:
			_bursts[i].visible = false
			continue
		var progress := 1.0 - _burst_life[i] / BURST_LIFE
		_bursts[i].scale = Vector3.ONE * (0.22 + 0.72 * progress)
		_bursts[i].position = _burst_at[i] + Vector3.UP * (0.9 * progress)
		_burst_mats[i].albedo_color.a = 1.0 - progress
	for i in _arcs.size():
		if not _arcs[i].visible:
			continue
		_arc_life[i] -= delta
		if _arc_life[i] <= 0.0:
			_arcs[i].visible = false
			continue
		_arc_mats[i].albedo_color.a = _arc_life[i] / ARC_LIFE

func active_bursts() -> int:
	var total := 0
	for node in _bursts:
		if node.visible:
			total += 1
	return total

func active_arcs() -> int:
	var total := 0
	for node in _arcs:
		if node.visible:
			total += 1
	return total

func _ensure() -> void:
	if _bursts.is_empty():
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 10
		sphere.rings = 6
		for i in BURST_POOL:
			var node := MeshInstance3D.new()
			node.mesh = sphere
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = false
			var material := _glow_material()
			node.material_override = material
			add_child(node)
			_bursts.append(node)
			_burst_mats.append(material)
			_burst_life.append(0.0)
			_burst_at.append(Vector3.ZERO)
	if _arcs.is_empty():
		var box := BoxMesh.new()
		box.size = Vector3(0.07, 0.07, 1.0)
		for i in ARC_POOL:
			var node := MeshInstance3D.new()
			node.mesh = box
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = false
			var material := _glow_material()
			node.material_override = material
			add_child(node)
			_arcs.append(node)
			_arc_mats.append(material)
			_arc_life.append(0.0)

func _glow_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission_energy_multiplier = 2.4
	material.no_depth_test = true
	return material
