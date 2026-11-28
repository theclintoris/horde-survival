extends Node3D
class_name ZoneVisual

## Gravity Well's ground: one translucent disc, a boundary ring and a ring of
## orbs that fall inward and loop. Code-only primitives keep the field asset-free
## and buildable in a headless test; `SpellZones` owns the clock and calls
## `tick(delta, fraction)` with the share of the field's life still left.
##
## `configure` runs before the node is added, so the geometry is built once per
## cast rather than on every tick.

const FADE_IN := 0.15
const FADE_OUT := 0.4
const ORB_COUNT := 8
const ORB_PERIOD := 1.6
const SPIN := 0.5
const RING_SEGMENTS := 48
const DISC_Y := 0.02
const ORB_Y := 0.32

var _radius := 1.0
var _duration := 1.0
var _tint := Color.WHITE
var _age := 0.0
var _spin := 0.0
var _orb_phase := 0.0
var _disc: MeshInstance3D
var _ring: MeshInstance3D
var _orbs: Array[MeshInstance3D] = []
var _parts: Array[MeshInstance3D] = []

func configure(radius: float, duration: float, tint: Color) -> void:
	_radius = maxf(radius, 0.05)
	_duration = maxf(duration, 0.001)
	_tint = tint
	_build()
	_apply_alpha(0.0)

## A field is a disc the horde walks over, a band at the radius the arm reads as
## the boundary, and orbs that visibly travel from that boundary to the middle:
## at the game camera's distance a flat tint would read as a decal, not a well.
func _build() -> void:
	var disc := LowPolyMesh.new()
	disc.taper(Vector3(0.0, DISC_Y, 0.0), _radius, _radius * 0.98, 0.02,
			Color.WHITE, 48)
	_disc = _mesh_instance(disc.bake(), _material(0.16))
	add_child(_disc)
	_parts.append(_disc)

	var ring := LowPolyMesh.new()
	for i in RING_SEGMENTS:
		var a := TAU * float(i) / float(RING_SEGMENTS)
		var b := TAU * float(i + 1) / float(RING_SEGMENTS)
		ring.segment(Vector3(cos(a) * _radius, 0.03, sin(a) * _radius),
				Vector3(cos(b) * _radius, 0.03, sin(b) * _radius),
				0.07, 0.07, Color.WHITE, 4)
	_ring = _mesh_instance(ring.bake(), _material(0.8))
	add_child(_ring)
	_parts.append(_ring)

	var orb := LowPolyMesh.new()
	orb.oval(Vector3.ZERO, Vector3(0.3, 0.3, 0.3), Color.WHITE)
	var orb_mesh := orb.bake()
	var orb_material := _material(0.9)
	for i in ORB_COUNT:
		var node := _mesh_instance(orb_mesh, orb_material)
		_orbs.append(node)
		_parts.append(node)
		add_child(node)

func _mesh_instance(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

## Unshaded so the field reads at night, alpha-blended so the meadow shows
## through it, and double-sided so the disc is visible from the low camera.
func _material(alpha: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color(_tint.r, _tint.g, _tint.b, alpha)
	return material

func tick(delta: float, fraction: float) -> void:
	_age += delta
	_spin += delta * SPIN
	_orb_phase = fmod(_orb_phase + delta / ORB_PERIOD, 1.0)
	# The fade-in and the last 0.4 s of the field's life share one alpha, so the
	# cast blooms in and the expiry dims out instead of popping.
	var fade_in := clampf(_age / FADE_IN, 0.0, 1.0)
	var fade_out := clampf(fraction * _duration / FADE_OUT, 0.0, 1.0)
	_apply_alpha(minf(fade_in, fade_out))
	_ring.rotation.y = _spin
	for i in _orbs.size():
		var phase := fmod(_orb_phase + float(i) / float(_orbs.size()), 1.0)
		var angle := TAU * float(i) / float(_orbs.size()) + _spin
		var distance := _radius * (1.0 - phase)
		_orbs[i].position = Vector3(cos(angle) * distance, ORB_Y, sin(angle) * distance)
		# Pinched at both ends of the loop, so an orb appears on the rim, grows
		# as it falls, and is gone by the time it reaches the middle.
		_orbs[i].scale = Vector3.ONE * sin(phase * PI)

func _apply_alpha(alpha: float) -> void:
	var clarity := clampf(alpha, 0.0, 1.0)
	for part in _parts:
		part.transparency = 1.0 - clarity
