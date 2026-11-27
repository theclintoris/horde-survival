extends Node3D
class_name WorldStream

## Streams the meadow in `Torus.CELL`-sized tiles around the player, so the
## grass never runs out and the map loops: a cell's contents come from its
## folded coordinate, which means walking a full lap brings back the same
## meadow with the same rocks.

const VIEW := 2  # cells in each direction: a 5x5 window, 300 m across
const SEED := 73019

var kit: MeadowKit = null
var _cells: Dictionary = {}
var _center_cell := Vector2i(1 << 30, 1 << 30)
var _plant: ShaderMaterial = null
var _scenery: ShaderMaterial = null
var _shadow: ShaderMaterial = null

func _ready() -> void:
	_prepare_materials()

func _prepare_materials() -> void:
	if _plant != null:
		return
	_plant = ShaderMaterial.new()
	_plant.shader = preload("res://shaders/foliage.gdshader")
	_scenery = ShaderMaterial.new()
	_scenery.shader = preload("res://shaders/foliage.gdshader")
	_scenery.set_shader_parameter("wind", 0.0)
	_shadow = ShaderMaterial.new()
	_shadow.shader = preload("res://shaders/contact_shadow.gdshader")

## Rebuilds only when the player crosses a cell boundary: a lap of the meadow is
## 25 tile batches, and moving one cell builds at most five and frees five.
func update(center: Vector3) -> void:
	_prepare_materials()
	if kit == null:
		kit = MeadowKit.new()
	var cell := Torus.cell_of(center)
	if cell == _center_cell:
		return
	_center_cell = cell
	var live := {}
	for dz in range(-VIEW, VIEW + 1):
		for dx in range(-VIEW, VIEW + 1):
			var at := cell + Vector2i(dx, dz)
			live[at] = true
			if not _cells.has(at):
				_build(at)
	for at in _cells.keys():
		if not live.has(at):
			_free(at)

func _build(cell: Vector2i) -> void:
	var root := Node3D.new()
	root.name = "Cell%d_%d" % [cell.x, cell.y]
	add_child(root)
	_cells[cell] = root
	var rng := RandomNumberGenerator.new()
	rng.seed = Torus.cell_seed(cell)
	var origin := Vector3(cell.x * Torus.CELL, 0.0, cell.y * Torus.CELL)
	_grass(root, rng, origin)
	_flowers(root, rng, origin)
	_rocks(root, rng, origin)
	_trees(root, rng, origin)

func _free(cell: Vector2i) -> void:
	var root: Node3D = _cells.get(cell, null)
	_cells.erase(cell)
	if is_instance_valid(root):
		root.queue_free()

func _grass(root: Node3D, rng: RandomNumberGenerator, origin: Vector3) -> void:
	var transforms: Array[Transform3D] = []
	for i in 120:
		var at := origin + Vector3(rng.randf() * Torus.CELL, 0.0, rng.randf() * Torus.CELL)
		transforms.append(_transform(rng, at, Vector3.ONE * rng.randf_range(0.6, 1.25)))
	_batch(root, &"Grass", kit.grass(), _plant, transforms)

func _flowers(root: Node3D, rng: RandomNumberGenerator, origin: Vector3) -> void:
	for group in kit.flower_count():
		var transforms: Array[Transform3D] = []
		for i in 6:
			var center := origin + Vector3(rng.randf() * Torus.CELL, 0.0, rng.randf() * Torus.CELL)
			for j in 3:
				var at := center + Vector3(rng.randf_range(-1.6, 1.6), 0.0, rng.randf_range(-1.6, 1.6))
				transforms.append(_transform(rng, at, Vector3.ONE * rng.randf_range(0.6, 1.3)))
		_batch(root, StringName("Flowers%d" % group), kit.flower(group), _plant, transforms)

func _rocks(root: Node3D, rng: RandomNumberGenerator, origin: Vector3) -> void:
	var transforms: Array[Transform3D] = []
	var shadows: Array[Transform3D] = []
	for i in 7:
		var at := origin + Vector3(rng.randf() * Torus.CELL, 0.0, rng.randf() * Torus.CELL)
		var size := rng.randf_range(0.3, 1.2)
		transforms.append(_transform(rng, at, Vector3(size * 1.18, size, size)))
		shadows.append(_shadow_at(at, size * 1.58, size * 1.37))
	_batch(root, &"Rocks", kit.rock(), _scenery, transforms)
	_add_shadows(root, &"RockShadows", shadows)

func _trees(root: Node3D, rng: RandomNumberGenerator, origin: Vector3) -> void:
	var transforms: Array[Transform3D] = []
	var shadows: Array[Transform3D] = []
	for i in 4:
		var at := origin + Vector3(rng.randf() * Torus.CELL, 0.0, rng.randf() * Torus.CELL)
		var size := rng.randf_range(0.8, 1.6)
		transforms.append(_transform(rng, at, Vector3.ONE * size))
		shadows.append(_shadow_at(at + Vector3(0.31, 0.0, -0.38), size * 4.95, size * 4.25))
	_batch(root, &"Trees", kit.tree(), _scenery, transforms)
	_add_shadows(root, &"TreeShadows", shadows)

func _transform(rng: RandomNumberGenerator, at: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(size), at)

func _shadow_at(at: Vector3, width: float, length: float) -> Transform3D:
	var basis := Basis(Vector3.RIGHT, -PI * 0.5).scaled_local(Vector3(width, length, 1.0))
	return Transform3D(basis, at + Vector3.UP * 0.017)

func _add_shadows(root: Node3D, id: StringName, transforms: Array[Transform3D]) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_batch(root, id, quad, _shadow, transforms)

func _batch(root: Node3D, id: StringName, mesh: Mesh, material: Material,
		transforms: Array[Transform3D]) -> void:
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
	root.add_child(instances)
