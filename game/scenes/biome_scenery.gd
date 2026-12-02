extends RefCounted
class_name BiomeScenery

## Terrain props share the meadow's faceted, vertex-coloured mesh pipeline.
var _meshes: Dictionary = {}

func prop(id: StringName) -> Mesh:
	if _meshes.has(id):
		return _meshes[id]
	var mesh := LowPolyMesh.new()
	match id:
		&"reeds":
			for i in 9:
				var angle := i * 2.399963
				var start := Vector3(cos(angle), 0.0, sin(angle)) * (0.11 + i * 0.035)
				var tip := start + Vector3(cos(angle) * 0.25, 0.63 + (i % 4) * 0.24, sin(angle) * 0.24)
				mesh.segment(start, tip, 0.022, 0.012, Color("#728d52"), 4)
				mesh.oval(tip, Vector3(0.10, 0.22, 0.091), Color("#a37e59"))
				mesh.triangle(start + Vector3.UP * 0.09, start + Vector3(0.15, 0.55, -0.16),
					start + Vector3(0.07, 0.55, 0.04), Color("#466b54"))
		&"lilies":
			for i in 4:
				var at := Vector3(cos(i * 2.4), 0.05, sin(i * 2.4)) * (0.39 + i * 0.12)
				mesh.taper(at, 0.27, 0.25, 0.047, Color("#619276"), 8)
				if i % 2 == 0:
					for p in 5:
						var a := p * TAU / 5.0
						mesh.oval(at + Vector3(0.09 * cos(a), 0.045, 0.09 * sin(a)),
							Vector3(0.14, 0.074, 0.13), Color("#f5b4c8"))
					mesh.oval(at + Vector3.UP * 0.09, Vector3(0.1, 0.09, 0.1), Color("#f6d397"))
		&"willow":
			mesh.segment(Vector3.ZERO, Vector3(0.38, 3.4, -0.18), 0.28, 0.095, Color("#594a4d"), 7)
			for i in 4:
				var a := i * TAU / 4.0 + 0.3
				var bough := Vector3(cos(a) * 1.13, 2.8 + i * 0.12, sin(a) * 0.96)
				mesh.segment(Vector3(0.17, 1.74, 0), bough, 0.15, 0.033, Color("#594a4d"))
				mesh.oval(bough + Vector3.UP * 0.2, Vector3(1.84, 1.09, 1.45),
					Color("#437666").lightened(i * 0.046))
				for j in 3:
					mesh.segment(bough, bough + Vector3((j - 1) * 0.54, -1.25 + j * 0.13, 0.36),
						0.13, 0.014, Color("#759575"), 5)
		&"obelisk":
			mesh.taper(Vector3(0, 0.19, 0), 0.81, 0.64, 0.41, Color("#676b7b"), 6)
			mesh.taper(Vector3(0, 0.48, 0), 0.63, 0.51, 0.22, Color("#788a97"), 6)
			mesh.taper(Vector3(0, 1.06, 0), 0.39, 0.30, 1.04, Color("#7b8494"), 5,
				Vector3(0.10, 0.33, -0.12))
			mesh.taper(Vector3(0.05, 1.68, 0.02), 0.30, 0.02, 0.37, Color("#9db1b4"), 5)
			mesh.box(Vector3(0.02, 1.17, 0.29), Vector3(0.17, 0.31, 0.065), Color("#a3e2d5"),
				Vector3(0, 0.14, -0.21))
		&"spires":
			for i in 5:
				var a := i * 2.399963
				var point := Vector3(cos(a), 0, sin(a)) * (0.17 + i * 0.31)
				var height := 1.13 + (i % 3) * 0.77
				mesh.segment(point, point + Vector3(point.x * 0.23, height, point.z * 0.28),
					0.45 + 0.04 * i, 0.04, Color("#535264").lightened(i * 0.038), 5)
				mesh.segment(point + Vector3(0.11, 0.35, 0.14),
					point + Vector3(0.31, height * 0.86, 0.29), 0.16, 0.008, Color("#bc7066"), 5)
		&"deadwood":
			var bark := Color("#54464a")
			mesh.segment(Vector3.ZERO, Vector3(0.38, 2.7, -0.19), 0.27, 0.045, bark, 7)
			for i in 5:
				var a := i * 2.399963
				var start := Vector3(0.16, 0.85 + i * 0.27, -0.08)
				var end := start + Vector3(cos(a) * 1.0, 0.72, sin(a) * 0.87)
				mesh.segment(start, end, 0.11, 0.021, bark)
				mesh.segment(end, end + Vector3(cos(a) * 0.16, 0.47, sin(a) * 0.17),
					0.025, 0.003, Color("#9b7565"))
		&"embers":
			for i in 7:
				var a := i * 2.399963
				var point := Vector3(cos(a), 0.10, sin(a)) * (0.1 + i * 0.064)
				mesh.oval(point, Vector3(0.32, 0.25, 0.22), Color("#6f4f51"))
				mesh.taper(point + Vector3.UP * 0.20, 0.088, 0.009, 0.28,
					Color("#f0a762") if i % 2 == 0 else Color("#b96556"), 5)
	var baked := mesh.bake()
	_meshes[id] = baked
	return baked
