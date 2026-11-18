extends Node3D

const SEED := 73019

var _random := RandomNumberGenerator.new()
var _plant: ShaderMaterial
var _scenery: ShaderMaterial
var _shadow: ShaderMaterial

func _ready() -> void:
	_random.seed = SEED
	_plant = ShaderMaterial.new()
	_plant.shader = preload("res://shaders/foliage.gdshader")
	_scenery = ShaderMaterial.new()
	_scenery.shader = preload("res://shaders/foliage.gdshader")
	_scenery.set_shader_parameter("wind", 0.0)
	_shadow = ShaderMaterial.new()
	_shadow.shader = preload("res://shaders/contact_shadow.gdshader")
	_grass()
	_wildflowers()
	_rocks()
	_trees()

func _grass() -> void:
	var grass := LowPolyMesh.new()
	var blades := [
		Color("#527e32"), Color("#779438"), Color("#385d31"),
		Color("#628330"), Color("#8c9b37"), Color("#628b49"),
	]
	for i in 8:
		var angle := i * 2.39996
		var at := Vector3(cos(angle), 0, sin(angle)) * _random.randf_range(0.035, 0.24)
		var side := Vector3(-sin(angle), 0, cos(angle)) * _random.randf_range(0.026, 0.044)
		var bend := Vector3(cos(angle) * 0.095, _random.randf_range(0.18, 0.50), sin(angle) * 0.095)
		grass.triangle(at - side, at + side, at + bend * 0.56 + side * 0.54, blades[i % blades.size()])
		grass.triangle(at - side, at + bend * 0.56 + side * 0.54, at + bend, blades[i % blades.size()].lightened(0.10))
	var transforms: Array[Transform3D] = []
	for i in 3100:
		var point := _scatter(53.0)
		var path := sin(point.x * 0.107) * 4.2 + point.x * 0.36 + 3.0
		if absf(point.z - path) < 0.88 and _random.randf() < 0.78:
			continue
		var size := _random.randf_range(0.54, 1.18)
		if point.length_squared() > 39.0 * 39.0:
			size *= 1.4
		transforms.append(_transform(point, Vector3(size, size, size)))
	_batch(&"MeadowGrass", grass.bake(), _plant, transforms)

func _wildflowers() -> void:
	var petals := [Color("#fff3d7"), Color("#f4ba49"), Color("#c3a3ec")]
	for group in petals.size():
		var flower := LowPolyMesh.new()
		var color: Color = petals[group]
		for i in 3:
			var at := Vector3(-0.19 + i * 0.17, 0, 0.09 * (i % 2))
			var top := at + Vector3(0.032 * (i - 1), 0.26 + 0.071 * i, 0.065)
			flower.segment(at, top, 0.016, 0.008, Color("#4f7136"), 4)
			flower.oval(at + Vector3(0.042, 0.113 + i * 0.041, 0), Vector3(0.132, 0.035, 0.068), Color("#648f43"), Vector3(0, 0.45, 0.38))
			for j in 5:
				var angle := j * TAU / 5.0
				var petal := top + Vector3(cos(angle) * 0.060, 0.019, sin(angle) * 0.060)
				flower.oval(petal, Vector3(0.116, 0.037, 0.070), color, Vector3(0, -angle, 0))
			flower.oval(top + Vector3.UP * 0.031, Vector3(0.081, 0.046, 0.081), Color("#b98526") if group == 1 else Color("#e9aa34"))
		var transforms: Array[Transform3D] = []
		for i in 100:
			var center := _scatter(43.0)
			for j in 3:
				var point := center + _scatter(1.56)
				var size := _random.randf_range(0.59, 1.35)
				transforms.append(_transform(point, Vector3.ONE * size))
		_batch(StringName("Wildflowers%d" % group), flower.bake(), _plant, transforms)

func _rocks() -> void:
	var stone := LowPolyMesh.new()
	stone.oval(Vector3(0, 0.19, 0), Vector3(0.93, 0.57, 0.83), Color("#727b78"), Vector3(0.11, 0.12, 0.12))
	stone.oval(Vector3(0.28, 0.11, -0.24), Vector3(0.62, 0.33, 0.61), Color("#8b8f80"), Vector3(0.19, 0.24, -0.22))
	stone.oval(Vector3(-0.16, 0.369, -0.08), Vector3(0.55, 0.17, 0.49), Color("#687b42"), Vector3(0.09, 0, 0.18))
	var transforms: Array[Transform3D] = []
	var shadows: Array[Transform3D] = []
	for i in 134:
		var point := _scatter(42.0) if i < 92 else _ring(42.3, 48.0)
		if point.length_squared() < 16.0:
			continue
		var size := _random.randf_range(0.27, 0.90) if i < 92 else _random.randf_range(1.1, 2.5)
		transforms.append(_transform(point, Vector3(size * 1.18, size, size)))
		shadows.append(_shadow_at(point, size * 1.58, size * 1.37))
	# Low mossy stones make an easy-to-recognize landmark beside the path.
	for i in 7:
		var angle := TAU * i / 7.0
		var point := Vector3(-5.5 + cos(angle) * 1.48, 0, -6.1 + sin(angle) * 1.37)
		var size := _random.randf_range(0.91, 1.5)
		transforms.append(_transform(point, Vector3(size, 0.79 * size, size)))
		shadows.append(_shadow_at(point, size * 1.68, size * 1.39))
	_batch(&"MossyStones", stone.bake(), _scenery, transforms)
	_add_shadows(&"StoneShadows", shadows)

func _trees() -> void:
	var tree := LowPolyMesh.new()
	var bark := Color("#63503e")
	tree.segment(Vector3.ZERO, Vector3(0.15, 3.38, -0.15), 0.22, 0.10, bark, 7)
	tree.segment(Vector3(0, 1.39, -0.06), Vector3(-0.89, 2.88, 0.19), 0.13, 0.035, bark)
	tree.segment(Vector3(0.06, 1.48, -0.02), Vector3(0.86, 2.65, 0.43), 0.13, 0.04, bark)
	tree.oval(Vector3(0.08, 3.35, -0.21), Vector3(2.29, 2.16, 2.06), Color("#496e3c"))
	tree.oval(Vector3(-0.87, 2.87, 0.15), Vector3(1.86, 1.70, 1.82), Color("#648345"))
	tree.oval(Vector3(0.8, 2.75, 0.34), Vector3(1.86, 1.63, 1.87), Color("#557544"))
	tree.oval(Vector3(0.32, 4.1, -0.25), Vector3(1.40, 1.42, 1.42), Color("#78944a"))
	var transforms: Array[Transform3D] = []
	var shadows: Array[Transform3D] = []
	for i in 92:
		var point := _ring(45.7, 65.0)
		var size := _random.randf_range(0.77, 1.58)
		transforms.append(_transform(point, Vector3.ONE * size))
		shadows.append(_shadow_at(point + Vector3(0.31, 0, -0.38), size * 4.95, size * 4.25))
	_batch(&"Woodland", tree.bake(), _scenery, transforms)
	_add_shadows(&"TreeShadows", shadows)

func _scatter(radius: float) -> Vector3:
	return _ring(0.0, radius)

func _ring(inner: float, outer: float) -> Vector3:
	var angle := _random.randf() * TAU
	var distance := sqrt(_random.randf_range(inner * inner, outer * outer))
	return Vector3(cos(angle) * distance, 0, sin(angle) * distance)

func _transform(at: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled_local(size), at)

func _shadow_at(at: Vector3, width: float, length: float) -> Transform3D:
	var basis := Basis(Vector3.RIGHT, -PI * 0.5).scaled_local(Vector3(width, length, 1.0))
	return Transform3D(basis, at + Vector3.UP * 0.017)

func _add_shadows(id: StringName, transforms: Array[Transform3D]) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_batch(id, quad, _shadow, transforms)

func _batch(id: StringName, mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
	var instances := MultiMeshInstance3D.new()
	instances.name = id
	instances.multimesh = batch
	instances.material_override = material
	instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instances)
