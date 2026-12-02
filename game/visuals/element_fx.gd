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
var _impact_meshes := {}
var _burst_kind: Array[String] = []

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
	node.scale = Vector3.ONE * 0.32
	node.visible = true
	var kind := element if COLORS.has(element) else ""
	node.mesh = _impact_meshes[kind]
	node.rotation.y = float(i) * 2.39996
	var tint := color(element)
	_burst_mats[i].albedo_color = tint.lightened(0.16)
	_burst_mats[i].emission = tint
	_burst_life[i] = BURST_LIFE
	_burst_at[i] = at
	_burst_kind[i] = kind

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
			next += side * jitter * (0.87 if i == 1 else -0.73)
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
	var dir := (to - from).normalized()
	var up := Vector3.BACK if absf(dir.y) > 0.98 else Vector3.UP
	node.basis = Basis.looking_at(dir, up)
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
		var kind := _burst_kind[i]
		var expansion := 1.0 - pow(1.0 - progress, 3.0)
		var spread := lerpf(0.32, 1.22, expansion)
		var height := spread
		if kind == "Death":
			spread *= lerpf(1.25, 0.27, progress)
		elif kind in ["Fire", "Light"]:
			height *= lerpf(0.78, 1.48, expansion)
		_bursts[i].scale = Vector3(spread, height, spread)
		_bursts[i].rotation.y += delta * (7.0 if kind == "Death" else 2.4)
		_bursts[i].position = _burst_at[i] + Vector3.UP * expansion * 0.32
		_burst_mats[i].albedo_color.a = 1.0 - smoothstep(0.13, 1.0, progress)
	for i in _arcs.size():
		if not _arcs[i].visible:
			continue
		_arc_life[i] -= delta
		if _arc_life[i] <= 0.0:
			_arcs[i].visible = false
			continue
		var share := _arc_life[i] / ARC_LIFE
		var pulse := 0.68 + 0.32 * cos(share * TAU * 1.6 + float(i) * 0.88)
		var width := maxf(0.23, share) * pulse
		_arcs[i].scale.x = width
		_arcs[i].scale.y = width
		_arc_mats[i].albedo_color.a = sqrt(share)

func rebase(shift: Vector3) -> void:
	for i in _bursts.size():
		if _burst_life[i] > 0.0:
			_burst_at[i] += shift
			_bursts[i].position += shift
	for i in _arcs.size():
		if _arc_life[i] > 0.0:
			_arcs[i].position += shift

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
		for element in COLORS:
			_impact_meshes[element] = _impact_mesh(element)
		_impact_meshes[""] = _impact_mesh("")
		for i in BURST_POOL:
			var node := MeshInstance3D.new()
			node.mesh = _impact_meshes[""]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = false
			var material := _glow_material()
			node.material_override = material
			add_child(node)
			_bursts.append(node)
			_burst_mats.append(material)
			_burst_life.append(0.0)
			_burst_at.append(Vector3.ZERO)
			_burst_kind.append("")
	if _arcs.is_empty():
		var crystal := LowPolyMesh.new()
		crystal.segment(Vector3.FORWARD * 0.5, Vector3.BACK * 0.5, 0.05, 0.035, Color.WHITE, 4)
		var arc_mesh := crystal.bake()
		for i in ARC_POOL:
			var node := MeshInstance3D.new()
			node.mesh = arc_mesh
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = false
			var material := _glow_material()
			node.material_override = material
			add_child(node)
			_arcs.append(node)
			_arc_mats.append(material)
			_arc_life.append(0.0)

func _impact_mesh(element: String) -> ArrayMesh:
	var builder := LowPolyMesh.new()
	var count := 5 if element == "Lightning" else 8
	for i in count:
		var theta := float(i) * TAU / float(count)
		var radial := Vector3(cos(theta), 0.0, sin(theta))
		var offset := 0.75 + 0.13 * float(i % 3)
		match element:
			"Water":
				var drop := radial * offset * 0.68 + Vector3.UP * (0.11 + float(i % 3) * 0.11)
				builder.oval(drop, Vector3(0.24, 0.19, 0.24), Color.WHITE)
				builder.segment(radial * 0.29, drop, 0.049, 0.014, Color.WHITE, 4)
			"Acid", "Poison":
				var mote := radial * offset * (0.95 if element == "Acid" else 0.65)
				mote.y = float(i % 3) * (0.13 if element == "Acid" else 0.24)
				builder.oval(mote, Vector3.ONE * (0.17 + 0.07 * float(i % 3)), Color.WHITE)
			"Death":
				var hook := radial.rotated(Vector3.UP, 0.37) * offset * 0.72
				builder.segment(radial * 0.28, hook + Vector3.UP * 0.54,
						0.065, 0.009, Color.WHITE, 4)
			_:
				var rise := 0.25 + 0.12 * float(i % 3)
				if element in ["Fire", "Light"]:
					rise *= 2.2
				var tip := radial * offset + Vector3.UP * rise
				builder.segment(radial * 0.19, tip, 0.086 if element == "Ice" else 0.046,
						0.004, Color.WHITE, 4)
	builder.oval(Vector3.ZERO, Vector3.ONE * 0.44, Color.WHITE)
	return builder.bake()

func _glow_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission_energy_multiplier = 2.4
	return material
