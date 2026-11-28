extends Node3D
class_name SpellFx

## The shared spell player. A recipe hands it a list of beats (small named
## shapes) and it poses pooled nodes for them until each beat's life runs out.
## Nothing here animates on its own: the caller ticks it, so a paused run
## freezes cleanly and nothing is allocated while a spell is on screen.

const MAX_EFFECTS := 12
const POOLS := {
	"ring": 8,
	"disc": 6,
	"dome": 3,
	"beam": 4,
	"orb": 10,
	"shard": 16,
	"streak": 16,
	"glyph": 4,
	"rock": 2,
	"ghost": 6,
	"slash": 4,
}

## Shapes whose rim should soften out instead of ending on a hard polygon edge.
const SOFT_EDGE := {"disc": 1.0, "dome": 1.0}
## Shape-specific proportions that survive the beat's own scale.
const BASE_SCALE := {"dome": Vector3(1.0, 0.45, 1.0)}

## `beam` and `streak` run along +Z: a beat's size is the length, and the lateral
## thickness is a fixed number of metres (a beat's `width` overrides it). The two
## meshes are not both 1 m across, so the mesh's own cross-section is divided out
## and the `width` key stays a real thickness.
const THICKNESS := {"beam": 0.35, "streak": 0.12}
const CROSS_SECTION := {"beam": 1.0, "streak": 0.24}

## Caster-relative anchors, in metres above the caster's feet.
const BODY_HEIGHT := 0.95
const MUZZLE_HEIGHT := 1.25
const OVERHEAD_HEIGHT := 1.9
const MUZZLE_FORWARD := 0.45

const DEFAULT_CONTEXT := {
	"origin": Vector3.ZERO,
	"aim": Vector3.FORWARD,
	"target": Vector3.ZERO,
	"radius": 3.0,
	"reach": 14.0,
}

const GLOW_SHADER := preload("res://shaders/spell_glow.gdshader")

var _context := DEFAULT_CONTEXT.duplicate()
var _pools := {}
var _free := {}
var _effects: Array[Dictionary] = []
var _skipped := 0

func _ready() -> void:
	_build_pools()

## Where the cast comes from: the caller stashes it once per cast, before play().
func set_context(ctx: Dictionary) -> void:
	_context = DEFAULT_CONTEXT.duplicate()
	_context.merge(ctx, true)

## Plays one whole effect: every beat in the list is fired by this call (or
## carries its own delay). Refused past MAX_EFFECTS so a busy frame cannot
## grow the node count.
func play(beats: Array, tint: Color) -> void:
	_build_pools()
	if beats.is_empty() or active_effects() >= MAX_EFFECTS:
		return
	var effect := _make_effect(beats, tint)
	if effect.is_empty():
		return
	_effects.append(effect)
	_step(effect)

func tick(delta: float) -> void:
	for i in range(_effects.size() - 1, -1, -1):
		var effect: Dictionary = _effects[i]
		effect["age"] = float(effect["age"]) + delta
		_step(effect)
		if float(effect["age"]) >= float(effect["duration"]):
			_finish(effect)
			_effects.remove_at(i)

func active_effects() -> int:
	return _effects.size()

func live_beats() -> int:
	var total := 0
	for effect in _effects:
		total += int(effect["live"])
	return total

func skipped_beats() -> int:
	return _skipped

func clear() -> void:
	_effects.clear()
	_skipped = 0
	for shape in _pools:
		var nodes: Array = _pools[shape]
		for node in nodes:
			var mesh := node as MeshInstance3D
			mesh.visible = false
			mesh.transparency = 0.0
		_free[shape] = nodes.duplicate()

## One play() is one effect: its beats share an age and die with the last one.
func _make_effect(beats: Array, tint: Color) -> Dictionary:
	var records: Array[Dictionary] = []
	var duration := 0.0
	for source in beats:
		if not (source is Dictionary):
			continue
		var shape := str(source.get("shape", ""))
		if not POOLS.has(shape):
			# A bad recipe must not vanish: every unknown beat is counted.
			_skipped += 1
			continue
		var delay: float = maxf(float(source.get("delay", 0.0)), 0.0)
		var life: float = maxf(float(source.get("life", 0.35)), 0.0)
		duration = maxf(duration, delay + life)
		var color := tint
		var beat_tint: Variant = source.get("tint", "spell")
		if beat_tint is Color:
			color = beat_tint
		var width := 1.0
		if THICKNESS.has(shape):
			width = maxf(float(source.get("width", THICKNESS[shape])), 0.0) \
					/ float(CROSS_SECTION[shape])
		records.append({
			"shape": shape,
			"delay": delay,
			"life": life,
			"at": _anchor(source.get("at", "feet")),
			"dir": _direction(source.get("dir", "")),
			"size": maxf(float(source.get("size", 1.0)), 0.0),
			"width": width,
			"grow": float(source.get("grow", 1.0)),
			"rise": float(source.get("rise", 0.0)),
			"spin": float(source.get("spin", 0.0)),
			"alpha": clampf(float(source.get("alpha", 1.0)), 0.0, 1.0),
			"arc": float(source.get("arc", 0.0)),
			"tint": color,
			"node": null,
			"dead": false,
		})
	if records.is_empty() or duration <= 0.0:
		return {}
	return {"age": 0.0, "duration": duration, "beats": records, "live": 0}

func _step(effect: Dictionary) -> void:
	var age: float = effect["age"]
	for beat in effect["beats"]:
		if beat["dead"]:
			continue
		if beat["node"] == null:
			if age < float(beat["delay"]):
				continue
			var node := _take(str(beat["shape"]))
			if node == null:
				_skipped += 1
				beat["dead"] = true
				continue
			beat["node"] = node
			_dress(beat, node)
			effect["live"] = int(effect["live"]) + 1
		var t: float = age - float(beat["delay"])
		if t >= float(beat["life"]):
			_release(beat)
			effect["live"] = int(effect["live"]) - 1
			continue
		_pose(beat, t)

func _dress(beat: Dictionary, node: MeshInstance3D) -> void:
	node.visible = true
	node.transparency = 0.0
	node.set_instance_shader_parameter("glow_color", beat["tint"])

func _pose(beat: Dictionary, t: float) -> void:
	var node: MeshInstance3D = beat["node"]
	var u: float = clampf(t / float(beat["life"]), 0.0, 1.0)
	var shape: String = beat["shape"]
	var growth: float = lerpf(1.0, float(beat["grow"]), u)
	var grown: Vector3
	if THICKNESS.has(shape):
		# A beam's size is its length; it never gets as thick as it is long.
		grown = Vector3(float(beat["width"]), float(beat["width"]),
				float(beat["size"]) * growth)
	else:
		grown = BASE_SCALE.get(shape, Vector3.ONE) * (float(beat["size"]) * growth)
	var spin: float = deg_to_rad(float(beat["spin"])) * t
	var rotation: Basis
	if shape == "beam" or shape == "streak":
		var dir: Vector3 = beat["dir"]
		var facing: Basis = _facing(dir) if dir != Vector3.ZERO else Basis.IDENTITY
		rotation = facing * Basis(Vector3.BACK, spin)
	else:
		rotation = Basis(Vector3.UP, spin)
	# Scale and rotation share the basis, so they have to be set together:
	# assigning basis on its own would drop the beat's size.
	node.basis = rotation * Basis.from_scale(grown)
	var at: Vector3 = beat["at"]
	if float(beat["rise"]) != 0.0:
		at += Vector3.UP * (float(beat["rise"]) * u)
	if float(beat["arc"]) != 0.0:
		at += Vector3.UP * (float(beat["arc"]) * sin(PI * u))
	node.position = at
	node.transparency = 1.0 - float(beat["alpha"]) * _envelope(u)

## Bright at the middle of its life, gone at both ends.
func _envelope(u: float) -> float:
	return sin(PI * u)

func _release(beat: Dictionary) -> void:
	var node: MeshInstance3D = beat["node"]
	node.visible = false
	node.transparency = 0.0
	var free_nodes: Array = _free[beat["shape"]]
	free_nodes.append(node)
	beat["node"] = null
	beat["dead"] = true

func _finish(effect: Dictionary) -> void:
	for beat in effect["beats"]:
		if beat["node"] != null:
			_release(beat)
	effect["live"] = 0

func _take(shape: String) -> MeshInstance3D:
	var free_nodes: Array = _free[shape]
	if free_nodes.is_empty():
		return null
	return free_nodes.pop_back() as MeshInstance3D

func _anchor(at: Variant) -> Vector3:
	if at is Vector3:
		return at
	var origin: Vector3 = _context["origin"]
	match str(at):
		"muzzle":
			return origin + Vector3.UP * MUZZLE_HEIGHT + _aim() * MUZZLE_FORWARD
		"body":
			return origin + Vector3.UP * BODY_HEIGHT
		"overhead":
			return origin + Vector3.UP * OVERHEAD_HEIGHT
		"target":
			return _context["target"]
		"aim_end":
			return origin + _aim() * float(_context["reach"])
		_:
			return origin

func _direction(dir: Variant) -> Vector3:
	if dir is Vector3:
		var vector: Vector3 = dir
		return vector.normalized() if vector.length_squared() > 0.000001 else Vector3.ZERO
	if str(dir) == "aim":
		return _aim()
	return Vector3.ZERO

func _aim() -> Vector3:
	var aim: Vector3 = _context["aim"]
	if aim.length_squared() < 0.000001:
		return Vector3.FORWARD
	return aim.normalized()

func _facing(dir: Vector3) -> Basis:
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.99:
		up = Vector3.BACK
	# The beam and streak meshes run along +Z, so the model front faces the dir.
	return Basis.looking_at(dir, up, true)

func _build_pools() -> void:
	if not _pools.is_empty():
		return
	var meshes := _meshes()
	for shape in POOLS:
		var material := _material(shape)
		var nodes: Array[MeshInstance3D] = []
		for i in int(POOLS[shape]):
			var node := MeshInstance3D.new()
			node.mesh = meshes[shape]
			node.material_override = material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = false
			add_child(node)
			nodes.append(node)
		_pools[shape] = nodes
		_free[shape] = nodes.duplicate()

func _material(shape: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GLOW_SHADER
	if SOFT_EDGE.has(shape):
		material.set_shader_parameter("soft_edge", SOFT_EDGE[shape])
	return material

func _meshes() -> Dictionary:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.86
	ring.outer_radius = 1.0
	ring.rings = 24
	ring.ring_segments = 8

	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	# A Z-facing plane turned -90 degrees about X lies flat in the ground plane.
	plane.orientation = PlaneMesh.FACE_Z
	var disc := _baked(plane, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))

	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 2.0
	dome.radial_segments = 16
	dome.rings = 8

	var beam := LowPolyMesh.new()
	beam.box(Vector3(0.0, 0.0, 0.5), Vector3(1.0, 1.0, 1.0), Color.WHITE)

	var streak := LowPolyMesh.new()
	streak.box(Vector3(0.0, 0.0, 0.5), Vector3(0.24, 0.24, 1.0), Color.WHITE)

	var orb := SphereMesh.new()
	orb.radius = 0.5
	orb.height = 1.0
	orb.radial_segments = 6
	orb.rings = 4

	var shard := BoxMesh.new()
	shard.size = Vector3(0.18, 0.5, 0.18)

	var glyph := LowPolyMesh.new()
	for i in 8:
		var angle := TAU * float(i) / 8.0
		glyph.box(Vector3(cos(angle), 0.0, sin(angle)),
				Vector3(0.16, 0.04, 0.4), Color.WHITE, Vector3(0.0, -angle, 0.0))

	var rock := SphereMesh.new()
	rock.radius = 0.5
	rock.height = 1.0
	rock.radial_segments = 4
	rock.rings = 2

	var ghost_cylinder := CylinderMesh.new()
	ghost_cylinder.top_radius = 0.18
	ghost_cylinder.bottom_radius = 0.55
	ghost_cylinder.height = 1.5
	ghost_cylinder.radial_segments = 5
	var ghost := _baked(ghost_cylinder, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.75, 0.0)))

	var slash := LowPolyMesh.new()
	var spread := deg_to_rad(120.0)
	var start := -spread * 0.5
	for i in 12:
		var a0 := start + spread * float(i) / 12.0
		var a1 := start + spread * float(i + 1) / 12.0
		var i0 := Vector3(cos(a0) * 0.55, 0.0, sin(a0) * 0.55)
		var i1 := Vector3(cos(a1) * 0.55, 0.0, sin(a1) * 0.55)
		var o0 := Vector3(cos(a0), 0.0, sin(a0))
		var o1 := Vector3(cos(a1), 0.0, sin(a1))
		slash.triangle(i0, o0, o1, Color.WHITE)
		slash.triangle(i0, o1, i1, Color.WHITE)

	return {
		"ring": ring,
		"disc": disc,
		"dome": dome,
		"beam": beam.bake(),
		"orb": orb,
		"shard": shard,
		"streak": streak.bake(),
		"glyph": glyph.bake(),
		"rock": rock,
		"ghost": ghost,
		"slash": slash.bake(),
	}

## Copies a primitive into an ArrayMesh under one transform, keeping its UVs.
## The shader needs those UVs for soft_edge, and the node transform is rewritten
## every tick, so the offset has to live in the mesh instead.
func _baked(mesh: Mesh, xform: Transform3D) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		vertices[i] = xform * vertices[i]
	arrays[Mesh.ARRAY_VERTEX] = vertices
	if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in normals.size():
			normals[i] = (xform.basis * normals[i]).normalized()
		arrays[Mesh.ARRAY_NORMAL] = normals
	var baked := ArrayMesh.new()
	baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return baked
