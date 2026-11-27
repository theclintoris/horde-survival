extends RefCounted
class_name LowPolyMesh

static var _primitives: Dictionary = {}
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()

func box(at: Vector3, size: Vector3, color: Color, angles := Vector3.ZERO) -> void:
	if not _primitives.has("box"):
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		_primitives["box"] = mesh.surface_get_arrays(0)
	_append(_primitives["box"], Transform3D(Basis.from_euler(angles).scaled_local(size), at), color)

func oval(at: Vector3, size: Vector3, color: Color, angles := Vector3.ZERO) -> void:
	if not _primitives.has("oval"):
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = 8
		mesh.rings = 3
		_primitives["oval"] = mesh.surface_get_arrays(0)
	_append(_primitives["oval"], Transform3D(Basis.from_euler(angles).scaled_local(size), at), color)

func taper(at: Vector3, bottom: float, top: float, height: float, color: Color, sides := 8, angles := Vector3.ZERO) -> void:
	_taper(Transform3D(Basis.from_euler(angles).scaled_local(Vector3(1.0, height, 1.0)), at), bottom, top, color, sides)

func segment(start: Vector3, end: Vector3, bottom: float, top: float, color: Color, sides := 6) -> void:
	var difference := end - start
	var basis := Basis(Quaternion(Vector3.UP, difference.normalized()))
	var transform := Transform3D(basis.scaled_local(Vector3(1.0, difference.length(), 1.0)), (start + end) * 0.5)
	_taper(transform, bottom, top, color, sides)

func _taper(transform: Transform3D, bottom: float, top: float, color: Color, sides: int) -> void:
	var key := Vector3(bottom, top, sides)
	if not _primitives.has(key):
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = bottom
		mesh.top_radius = top
		mesh.height = 1.0
		mesh.radial_segments = sides
		_primitives[key] = mesh.surface_get_arrays(0)
	_append(_primitives[key], transform, color)

func _append(source: Array, transform: Transform3D, color: Color) -> void:
	var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	for i in range(0, indices.size(), 3):
		triangle(transform * points[indices[i]], transform * points[indices[i + 1]], transform * points[indices[i + 2]], color)

func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() <= 0.000000001:
		return
	normal = normal.normalized()
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	var linear := color.srgb_to_linear()
	for i in 3:
		_normals.append(normal)
		_colors.append(linear)

func bake() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
