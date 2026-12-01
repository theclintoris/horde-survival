extends Node3D
class_name ZoneVisual

## Gravity Well's ground and Time Warp's: one translucent disc, a boundary ring
## and a ring of orbs. A pull well's orbs fall inward and loop; a slow field adds
## a colder tint, a second ring closer in and orbs that circle at a fixed radius
## while both rings counter-rotate. Code-only primitives keep the field
## asset-free and buildable in a headless test; `SpellZones` owns the clock and
## calls `tick(delta, fraction)` with the share of the field's life still left.
##
## `configure` runs before the node is added, so the geometry is built once per
## cast rather than on every tick.

const FADE_IN := 0.15
const FADE_OUT := 0.4
const ORB_COUNT := 8
const ORB_PERIOD := 1.6
const SPIN := 0.5
## A slow field turns slower and colder than a well: the two grounds should read
## apart at the game camera's distance before any orb moves.
const SLOW_SPIN := 0.22
const SLOW_TINT := Color(0.52, 0.86, 1.0)
const SLOW_INNER := 0.55
const SLOW_ORBIT := 0.66
const RING_SEGMENTS := 48
const DISC_Y := 0.02
const ORB_Y := 0.32
## A delayed strike's band wakes up as the promise comes due: dim and dull on
## the cast, bright and emissive just before the land.
const URGENCY_ALPHA_MIN := 0.3
const URGENCY_ALPHA_MAX := 0.95
const URGENCY_EMISSION_MIN := 0.15
const URGENCY_EMISSION_MAX := 2.4

var _radius := 1.0
var _duration := 1.0
var _kind := "pull"
var _tint := Color.WHITE
var _age := 0.0
var _spin := 0.0
var _orb_phase := 0.0
var _disc: MeshInstance3D
var _ring: MeshInstance3D
var _inner_ring: MeshInstance3D
var _pattern: MeshInstance3D
var _band_material: StandardMaterial3D
var _orbs: Array[MeshInstance3D] = []
var _parts: Array[MeshInstance3D] = []

func configure(radius: float, duration: float, tint: Color, kind := "pull") -> void:
	_radius = maxf(radius, 0.05)
	_duration = maxf(duration, 0.001)
	_kind = kind
	# A slow field reads cold even when the caster's element tint is warm.
	_tint = tint.lerp(SLOW_TINT, 0.55) if _kind == "slow" else tint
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
	_band_material = _material(0.8)
	if _kind == "delayed":
		# A calmer band that `set_urgency` wakes up; no other kind touches it.
		_band_material.emission_enabled = true
		_band_material.emission = _tint
		_band_material.emission_energy_multiplier = URGENCY_EMISSION_MIN
	_ring = _mesh_instance(ring.bake(), _band_material)
	add_child(_ring)
	_parts.append(_ring)

	var pattern_plane := PlaneMesh.new()
	pattern_plane.size = Vector2.ONE * _radius * 2.0
	var pattern_material := ShaderMaterial.new()
	pattern_material.shader = preload("res://shaders/spell_glow.gdshader")
	pattern_material.set_shader_parameter("profile", 3)
	_pattern = _mesh_instance(pattern_plane, pattern_material)
	_pattern.position.y = 0.049
	_pattern.set_instance_shader_parameter("glow_color",
			Color(_tint.r, _tint.g, _tint.b, 0.55 if _kind == "delayed" else 0.72))
	add_child(_pattern)
	_parts.append(_pattern)

	# A slow field owns a second ring inside the boundary, so its ground reads
	# as a held clock face rather than a well mouth.
	if _kind == "slow":
		var inner := LowPolyMesh.new()
		var inner_radius := _radius * SLOW_INNER
		for i in RING_SEGMENTS:
			var a := TAU * float(i) / float(RING_SEGMENTS)
			var b := TAU * float(i + 1) / float(RING_SEGMENTS)
			inner.segment(Vector3(cos(a) * inner_radius, 0.04, sin(a) * inner_radius),
					Vector3(cos(b) * inner_radius, 0.04, sin(b) * inner_radius),
					0.05, 0.05, Color.WHITE, 4)
		_inner_ring = _mesh_instance(inner.bake(), _material(0.55))
		add_child(_inner_ring)
		_parts.append(_inner_ring)

	# A delayed strike is a promise, not a well: the disc and the band are the
	# whole picture, so no orbs are built and none are ticked.
	if _kind == "delayed":
		return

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

## A delayed strike's countdown: `fraction` runs from 0 on the cast to 1 as the
## rock is about to land. Only the band's material changes — plain
## `StandardMaterial3D` properties, no shader of its own — so the promise gets
## louder without rebuilding any geometry.
func set_urgency(fraction: float) -> void:
	if _band_material == null:
		return
	var urgency := clampf(fraction, 0.0, 1.0)
	_band_material.albedo_color.a = lerpf(URGENCY_ALPHA_MIN, URGENCY_ALPHA_MAX, urgency)
	_band_material.emission_energy_multiplier = lerpf(URGENCY_EMISSION_MIN,
			URGENCY_EMISSION_MAX, urgency)

func tick(delta: float, fraction: float) -> void:
	_age += delta
	_spin += delta * (SLOW_SPIN if _kind == "slow" else SPIN)
	_orb_phase = fmod(_orb_phase + delta / ORB_PERIOD, 1.0)
	# The fade-in and the last 0.4 s of the field's life share one alpha, so the
	# cast blooms in and the expiry dims out instead of popping.
	var fade_in := clampf(_age / FADE_IN, 0.0, 1.0)
	if _kind == "delayed":
		# A promise is at its loudest when it lands: no generic fade-out, or the
		# final tick would erase the band `set_urgency` just woke up.
		_apply_alpha(fade_in)
	else:
		var fade_out := clampf(fraction * _duration / FADE_OUT, 0.0, 1.0)
		_apply_alpha(minf(fade_in, fade_out))
	_ring.rotation.y = _spin
	var progress := 1.0 - clampf(fraction, 0.0, 1.0)
	_pattern.set_instance_shader_parameter("beat_clock", Vector2(_age, progress))
	_pattern.rotation.y = -_spin * 1.4
	if _kind == "delayed":
		var size := lerpf(0.53, 1.0, progress * progress)
		_pattern.scale = Vector3(size, 1.0, size)
	if _kind == "slow":
		_tick_slow()
	elif _kind != "delayed":
		_tick_pull()

## Orbs circle a fixed inner radius while the two rings counter-rotate: nothing
## is being dragged anywhere, time is just being held.
func _tick_slow() -> void:
	if is_instance_valid(_inner_ring):
		_inner_ring.rotation.y = -_spin * 1.4
	for i in _orbs.size():
		var phase := fmod(_orb_phase + float(i) / float(_orbs.size()), 1.0)
		var angle := TAU * float(i) / float(_orbs.size()) + _spin
		var distance := _radius * SLOW_ORBIT
		_orbs[i].position = Vector3(cos(angle) * distance,
				ORB_Y + sin(phase * TAU) * 0.06, sin(angle) * distance)
		_orbs[i].scale = Vector3.ONE * (0.75 + 0.25 * sin(phase * TAU))

## The well: orbs travel from the rim to the middle, growing as they fall, and
## loop. Pinched at both ends so an orb appears on the rim and is gone by the
## time it reaches the middle.
func _tick_pull() -> void:
	for i in _orbs.size():
		var phase := fmod(_orb_phase + float(i) / float(_orbs.size()), 1.0)
		var angle := TAU * float(i) / float(_orbs.size()) + _spin + phase * 2.1
		var distance := _radius * (1.0 - phase * phase)
		var y := ORB_Y + 0.48 * sin(phase * PI)
		_orbs[i].position = Vector3(cos(angle) * distance, y, sin(angle) * distance)
		_orbs[i].scale = Vector3.ONE * sin(phase * PI)

func _apply_alpha(alpha: float) -> void:
	var clarity := clampf(alpha, 0.0, 1.0)
	for part in _parts:
		part.transparency = 1.0 - clarity
