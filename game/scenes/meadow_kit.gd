extends RefCounted
class_name MeadowKit

## The meadow's shapes, baked once and shared by every streamed cell. A cell is
## `Torus.CELL` metres on a side, so each recipe is authored at real-world scale
## and then scattered by `WorldStream`.

const BLADES := [
	Color("#527e32"), Color("#779438"), Color("#385d31"),
	Color("#628330"), Color("#8c9b37"), Color("#628b49"),
]
const PETALS := [Color("#fff3d7"), Color("#f4ba49"), Color("#c3a3ec")]

var _random := RandomNumberGenerator.new()
var _grass: Mesh = null
var _flowers: Array[Mesh] = []
var _rock: Mesh = null
var _tree: Mesh = null

func _init() -> void:
	_random.seed = 73019

func grass() -> Mesh:
	if _grass == null:
		_grass = _grass_mesh()
	return _grass

func flower(index: int) -> Mesh:
	while _flowers.size() < PETALS.size():
		_flowers.append(_flower_mesh(_flowers.size()))
	return _flowers[clampi(index, 0, PETALS.size() - 1)]

func flower_count() -> int:
	return PETALS.size()

func rock() -> Mesh:
	if _rock == null:
		_rock = _rock_mesh()
	return _rock

func tree() -> Mesh:
	if _tree == null:
		_tree = _tree_mesh()
	return _tree

func _grass_mesh() -> Mesh:
	var grass := LowPolyMesh.new()
	for i in 8:
		var angle := i * 2.39996
		var at := Vector3(cos(angle), 0, sin(angle)) * _random.randf_range(0.035, 0.24)
		var side := Vector3(-sin(angle), 0, cos(angle)) * _random.randf_range(0.026, 0.044)
		var bend := Vector3(cos(angle) * 0.095, _random.randf_range(0.18, 0.50), sin(angle) * 0.095)
		grass.triangle(at - side, at + side, at + bend * 0.56 + side * 0.54, BLADES[i % BLADES.size()])
		grass.triangle(at - side, at + bend * 0.56 + side * 0.54, at + bend,
			BLADES[i % BLADES.size()].lightened(0.10))
	return grass.bake()

func _flower_mesh(group: int) -> Mesh:
	var flower := LowPolyMesh.new()
	var color: Color = PETALS[group]
	for i in 3:
		var at := Vector3(-0.19 + i * 0.17, 0, 0.09 * (i % 2))
		var top := at + Vector3(0.032 * (i - 1), 0.26 + 0.071 * i, 0.065)
		flower.segment(at, top, 0.016, 0.008, Color("#4f7136"), 4)
		flower.oval(at + Vector3(0.042, 0.113 + i * 0.041, 0), Vector3(0.132, 0.035, 0.068),
			Color("#648f43"), Vector3(0, 0.45, 0.38))
		for j in 5:
			var angle := j * TAU / 5.0
			var petal := top + Vector3(cos(angle) * 0.060, 0.019, sin(angle) * 0.060)
			flower.oval(petal, Vector3(0.116, 0.037, 0.070), color, Vector3(0, -angle, 0))
		flower.oval(top + Vector3.UP * 0.031, Vector3(0.081, 0.046, 0.081),
			Color("#b98526") if group == 1 else Color("#e9aa34"))
	return flower.bake()

func _rock_mesh() -> Mesh:
	var stone := LowPolyMesh.new()
	stone.oval(Vector3(0, 0.19, 0), Vector3(0.93, 0.57, 0.83), Color("#727b78"), Vector3(0.11, 0.12, 0.12))
	stone.oval(Vector3(0.28, 0.11, -0.24), Vector3(0.62, 0.33, 0.61), Color("#8b8f80"), Vector3(0.19, 0.24, -0.22))
	stone.oval(Vector3(-0.16, 0.369, -0.08), Vector3(0.55, 0.17, 0.49), Color("#687b42"), Vector3(0.09, 0, 0.18))
	return stone.bake()

func _tree_mesh() -> Mesh:
	var tree := LowPolyMesh.new()
	var bark := Color("#63503e")
	tree.segment(Vector3.ZERO, Vector3(0.15, 3.38, -0.15), 0.22, 0.10, bark, 7)
	tree.segment(Vector3(0, 1.39, -0.06), Vector3(-0.89, 2.88, 0.19), 0.13, 0.035, bark)
	tree.segment(Vector3(0.06, 1.48, -0.02), Vector3(0.86, 2.65, 0.43), 0.13, 0.04, bark)
	tree.oval(Vector3(0.08, 3.35, -0.21), Vector3(2.29, 2.16, 2.06), Color("#496e3c"))
	tree.oval(Vector3(-0.87, 2.87, 0.15), Vector3(1.86, 1.70, 1.82), Color("#648345"))
	tree.oval(Vector3(0.8, 2.75, 0.34), Vector3(1.86, 1.63, 1.87), Color("#557544"))
	tree.oval(Vector3(0.32, 4.1, -0.25), Vector3(1.40, 1.42, 1.42), Color("#78944a"))
	return tree.bake()
