extends RefCounted
class_name EnemyModels

## Faceted, vertex-coloured bodies using the existing six animated pivots.
const INK := Color("#252332")
const BONE := Color("#d5c9a6")

static func parts(kind: int) -> Dictionary:
	match kind:
		3: return _archer()
		4: return _skitter()
		5: return _toad()
		6: return _wisp()
		7: return _sentinel()
		8: return _mender()
		9: return _shardback()
		10: return _imp()
		11: return _stalker()
	return {}

static func hollow_king() -> Dictionary:
	var parts := {}
	var obsidian := Color("#363044")
	var iron := Color("#575267")
	var velvet := Color("#67406e")
	var gold := Color("#d7a45a")
	var ice := Color("#8af3db")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.97, 0), 0.57, 0.36, 1.12, velvet, 8)
	body.taper(Vector3(0, 1.39, 0), 0.40, 0.49, 0.55, obsidian, 6)
	body.taper(Vector3(0, 0.46, 0), 0.58, 0.54, 0.14, gold, 8)
	body.box(Vector3(0, 1.13, 0.36), Vector3(0.71, 0.12, 0.10), gold)
	body.box(Vector3(0, 1.40, 0.42), Vector3(0.22, 0.31, 0.12), gold, Vector3(0, 0, 0.56))
	body.oval(Vector3(0, 1.41, 0.49), Vector3(0.18, 0.21, 0.13), ice)
	for side: float in [-1.0, 1.0]:
		body.segment(Vector3(side * 0.14, 1.73, -0.22), Vector3(side * 0.61, 0.30, -0.48), 0.14, 0.22, velvet, 5)
		body.segment(Vector3(side * 0.27, 1.69, -0.26), Vector3(side * 0.53, 0.31, -0.54), 0.035, 0.025, gold, 5)
	_part(parts, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.03, 0), Vector3(0.57, 0.48, 0.45), iron)
	head.box(Vector3(0, -0.16, 0.10), Vector3(0.35, 0.20, 0.30), BONE)
	head.box(Vector3(0, -0.02, 0.20), Vector3(0.45, 0.25, 0.09), BONE)
	_eyes(head, 0.12, 0.028, 0.25, ice)
	head.taper(Vector3(0, 0.20, -0.035), 0.31, 0.33, 0.14, gold, 8)
	for i in 7:
		var angle := i * TAU / 7.0
		var at := Vector3(cos(angle), 0, sin(angle)) * 0.27
		head.segment(at + Vector3.UP * 0.20, at * 1.22 + Vector3.UP * (0.43 + 0.10 * (i % 2)), 0.077, 0.008, gold, 5)
	head.oval(Vector3(0, 0.26, 0.28), Vector3(0.14, 0.16, 0.09), ice)
	_part(parts, &"head", Vector3(0, 1.91, 0.015), head)
	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.oval(Vector3.ZERO, Vector3(0.57, 0.45, 0.63), gold)
		arm.oval(Vector3(0, 0.066, 0.025), Vector3(0.48, 0.42, 0.59), obsidian)
		arm.segment(Vector3.ZERO, Vector3(side * 0.14, -0.49, 0.14), 0.17, 0.13, iron)
		arm.oval(Vector3(side * 0.14, -0.52, 0.15), Vector3(0.27, 0.29, 0.27), BONE)
		if side > 0.0:
			arm.segment(Vector3(0.12, -0.92, 0.22), Vector3(0.12, 0.64, 0.24), 0.076, 0.096, velvet)
			arm.box(Vector3(0.12, -0.41, 0.22), Vector3(0.53, 0.10, 0.13), gold)
			arm.segment(Vector3(0.12, -0.41, 0.23), Vector3(0.12, 0.78, 0.24), 0.17, 0.08, iron, 4)
			arm.segment(Vector3(0.12, 0.55, 0.24), Vector3(0.12, 1.0, 0.24), 0.10, 0.005, ice, 4)
		else:
			for i in 3:
				var finger := Vector3(-0.24 + i * 0.075, -0.54, 0.21)
				arm.segment(finger, finger + Vector3(-0.02, -0.19, 0.08), 0.035, 0.007, gold, 4)
		_part(parts, _side("arm", side), Vector3(side * 0.46, 1.53, 0.005), arm)
		_part(parts, _side("leg", side), Vector3(side * 0.24, 0.68, 0), _boot(0.55, 0.17, obsidian, iron))
	return parts

static func _part(result: Dictionary, key: StringName, pivot: Vector3, mesh: LowPolyMesh) -> void:
	result[key] = {"pivot": pivot, "mesh": mesh.bake()}

static func _side(slot: String, side: float) -> StringName:
	return StringName(slot + ("_left" if side < 0.0 else "_right"))

static func _eyes(mesh: LowPolyMesh, x: float, y: float, z: float, tint: Color) -> void:
	for side: float in [-1.0, 1.0]:
		mesh.oval(Vector3(side * x, y, z), Vector3(0.12, 0.10, 0.07), INK)
		mesh.oval(Vector3(side * x, y, z + 0.035), Vector3(0.052, 0.055, 0.028), tint)

static func _archer() -> Dictionary:
	var result := {}
	var leather := Color("#4f5141")
	var wood := Color("#9d653b")
	var body := LowPolyMesh.new()
	body.segment(Vector3(0, 0.68, 0), Vector3(0, 1.48, 0), 0.16, 0.23, leather)
	for i in 4:
		body.box(Vector3(0, 1.06 + i * 0.10, 0.112), Vector3(0.37, 0.055, 0.14), BONE)
	body.segment(Vector3(-0.17, 0.84, -0.22), Vector3(0.28, 1.54, -0.24), 0.11, 0.14, wood)
	for i in 4:
		var top := Vector3(0.23 + 0.055 * i, 1.68 + 0.025 * i, -0.26)
		body.segment(top - Vector3(0.15, 0.53, 0), top, 0.021, 0.021, BONE)
		body.box(top, Vector3(0.06, 0.14, 0.065), Color("#c19850"))
	_part(result, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.oval(Vector3.ZERO, Vector3(0.44, 0.45, 0.40), leather)
	head.box(Vector3(0, -0.07, 0.165), Vector3(0.29, 0.21, 0.16), BONE)
	_eyes(head, 0.079, 0.015, 0.242, Color("#ffd272"))
	_part(result, &"head", Vector3(0, 1.59, 0.045), head)
	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.07, -0.41, 0.15), 0.064, 0.053, BONE)
		if side < 0.0:
			var hand := Vector3(-0.13, -0.36, 0.24)
			var lower := hand + Vector3(0, -0.55, -0.15)
			var upper := hand + Vector3(0, 0.55, -0.15)
			arm.segment(lower, hand, 0.025, 0.045, wood)
			arm.segment(hand, upper, 0.045, 0.025, wood)
			arm.segment(lower, upper, 0.010, 0.010, BONE, 4)
		_part(result, _side("arm", side), Vector3(side * 0.25, 1.37, 0), arm)
		_part(result, _side("leg", side), Vector3(side * 0.15, 0.70, 0), _boot(0.63, 0.12, BONE, leather))
	return result

static func _boot(height: float, width: float, shank: Color, foot: Color) -> LowPolyMesh:
	var mesh := LowPolyMesh.new()
	mesh.segment(Vector3.ZERO, Vector3(0, -height, 0.04), width, width * 0.82, shank)
	mesh.oval(Vector3(0, -height - width * 0.15, width * 0.42),
		Vector3(width * 2.2, width * 1.15, width * 3.2), foot)
	return mesh

static func _skitter() -> Dictionary:
	var result := {}
	var shell := Color("#5a6e43")
	var stripe := Color("#aff273")
	var body := LowPolyMesh.new()
	body.oval(Vector3(0, 0.58, -0.23), Vector3(0.69, 0.58, 0.98), shell)
	body.oval(Vector3(0, 0.75, -0.25), Vector3(0.24, 0.24, 0.79), stripe)
	_part(result, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.oval(Vector3.ZERO, Vector3(0.55, 0.36, 0.44), INK)
	_eyes(head, 0.16, 0.038, 0.19, stripe)
	for side: float in [-1.0, 1.0]:
		head.segment(Vector3(side * 0.14, -0.03, 0.11), Vector3(side * 0.31, -0.08, 0.38), 0.07, 0.003, shell, 5)
	_part(result, &"head", Vector3(0, 0.49, 0.32), head)
	for side: float in [-1.0, 1.0]:
		for row in 2:
			var part := LowPolyMesh.new()
			for leg in 2:
				var start := Vector3(0, 0, leg * 0.19)
				var knee := start + Vector3(side * 0.43, 0.21, 0.08 - row * 0.21)
				part.segment(start, knee, 0.047, 0.037, shell)
				part.segment(knee, knee + Vector3(side * 0.19, -0.61, 0.14), 0.038, 0.013, INK)
			_part(result, _side("arm" if row == 0 else "leg", side),
				Vector3(side * 0.23, 0.44, 0.19 - row * 0.48), part)
	return result

static func _toad() -> Dictionary:
	var result := {}
	var moss := Color("#368985")
	var belly := Color("#bbc474")
	var body := LowPolyMesh.new()
	body.oval(Vector3(0, 0.56, -0.18), Vector3(1.13, 0.88, 1.24), moss)
	body.oval(Vector3(0, 0.35, 0.27), Vector3(0.83, 0.63, 0.62), belly)
	for i in 3:
		body.oval(Vector3((i - 1) * 0.28, 0.93 - absf(i - 1) * 0.08, -0.34),
			Vector3(0.18, 0.13, 0.2), Color("#68ab91"))
	_part(result, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.oval(Vector3.ZERO, Vector3(1.09, 0.54, 0.64), moss)
	head.box(Vector3(0, -0.10, 0.233), Vector3(0.77, 0.06, 0.2), INK)
	for side: float in [-1.0, 1.0]:
		head.oval(Vector3(side * 0.34, 0.21, 0.03), Vector3(0.33, 0.33, 0.33), belly)
	_eyes(head, 0.34, 0.22, 0.19, Color("#fff4a0"))
	_part(result, &"head", Vector3(0, 0.78, 0.38), head)
	for side: float in [-1.0, 1.0]:
		for row in 2:
			var foot := LowPolyMesh.new()
			foot.oval(Vector3(side * 0.05, -0.05, 0), Vector3(0.40, 0.38, 0.54), moss)
			foot.segment(Vector3.ZERO, Vector3(side * 0.20, -0.28, 0.21), 0.16, 0.095, belly)
			_part(result, _side("arm" if row == 0 else "leg", side),
				Vector3(side * 0.42, 0.34, 0.37 - row * 0.78), foot)
	return result

static func _wisp() -> Dictionary:
	var result := {}
	var spirit := Color("#85ccf8")
	var dark := Color("#42567c")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.79, 0), 0.04, 0.31, 0.83, dark, 7)
	body.oval(Vector3(0, 1.14, 0), Vector3(0.62, 0.72, 0.6), spirit)
	_part(result, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.taper(Vector3.ZERO, 0.26, 0.28, 0.35, INK, 6)
	head.box(Vector3(0, 0.02, 0.22), Vector3(0.24, 0.22, 0.09), Color("#b5f4ff"))
	head.taper(Vector3(0, 0.25, 0), 0.32, 0.07, 0.23, spirit, 6)
	_part(result, &"head", Vector3(0, 1.55, 0), head)
	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.44, -0.28, -0.16), 0.115, 0.008, spirit, 5)
		_part(result, _side("arm", side), Vector3(side * 0.18, 1.18, 0), arm)
		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(side * 0.12, -0.38, -0.21), 0.085, 0.005, dark, 5)
		_part(result, _side("leg", side), Vector3(side * 0.10, 0.75, 0), leg)
	return result

static func _sentinel() -> Dictionary:
	var result := {}
	var stone := Color("#687888")
	var light := Color("#9cabb2")
	var core := Color("#ffb964")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 1.25, 0), 0.45, 0.60, 0.99, stone, 6)
	body.box(Vector3(0, 1.30, 0.41), Vector3(0.32, 0.43, 0.12), INK)
	body.taper(Vector3(0, 1.30, 0.49), 0.14, 0.14, 0.11, core, 4, Vector3(PI * 0.5, 0, 0))
	_part(result, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.box(Vector3.ZERO, Vector3(0.55, 0.40, 0.48), stone)
	head.box(Vector3(0, 0.027, 0.25), Vector3(0.41, 0.07, 0.07), core)
	head.box(Vector3(0, 0.18, 0), Vector3(0.63, 0.13, 0.51), light)
	_part(result, &"head", Vector3(0, 1.98, 0), head)
	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.oval(Vector3.ZERO, Vector3(0.63, 0.60, 0.69), light)
		arm.box(Vector3(side * 0.10, -0.43, 0.065), Vector3(0.44, 0.78, 0.46),
			stone, Vector3(-0.12, 0, side * 0.13))
		arm.oval(Vector3(side * 0.14, -0.75, 0.16), Vector3(0.62, 0.47, 0.60), light)
		_part(result, _side("arm", side), Vector3(side * 0.63, 1.57, 0), arm)
		_part(result, _side("leg", side), Vector3(side * 0.32, 0.82, 0), _boot(0.68, 0.23, stone, light))
	return result

static func _mender() -> Dictionary:
	var result := {}
	var bark := Color("#6f5541")
	var moss := Color("#459166")
	var bloom := Color("#f4b5dc")
	var body := LowPolyMesh.new()
	body.segment(Vector3(0, 0.63, 0.04), Vector3(0, 1.51, -0.04), 0.25, 0.34, bark)
	body.oval(Vector3(0, 1.32, -0.13), Vector3(0.81, 0.40, 0.74), moss)
	_part(result, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.taper(Vector3(0, -0.01, 0), 0.18, 0.27, 0.45, bark, 7)
	_eyes(head, 0.095, 0.05, 0.22, Color("#c1ffab"))
	for i in 5:
		var angle := i * TAU / 5.0
		var petal := Vector3(cos(angle) * 0.28, 0.25, sin(angle) * 0.28)
		head.oval(petal, Vector3(0.44, 0.16, 0.24), bloom, Vector3(0, -angle, 0))
	head.oval(Vector3(0, 0.30, 0), Vector3(0.34, 0.26, 0.34), Color("#efd478"))
	_part(result, &"head", Vector3(0, 1.64, 0.02), head)
	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.20, -0.51, 0.13), 0.12, 0.082, bark)
		if side < 0.0:
			arm.segment(Vector3(-0.24, -1.18, 0.15), Vector3(-0.24, 0.50, 0.15), 0.057, 0.089, bark)
			arm.oval(Vector3(-0.24, 0.55, 0.15), Vector3(0.34, 0.40, 0.30), bloom)
		_part(result, _side("arm", side), Vector3(side * 0.34, 1.33, 0), arm)
		_part(result, _side("leg", side), Vector3(side * 0.19, 0.73, 0), _boot(0.66, 0.14, bark, moss))
	return result

static func _shardback() -> Dictionary:
	var result := {}
	var shell := Color("#543965")
	var crystal := Color("#d599e3")
	var body := LowPolyMesh.new()
	body.oval(Vector3(0, 0.65, -0.17), Vector3(1.34, 0.82, 1.52), shell)
	for i in 5:
		var x := (i - 2) * 0.23
		var foot := Vector3(x, 0.89, -0.17 - absf(x) * 0.38)
		body.segment(foot, foot + Vector3(x * 0.45, 0.69 - absf(x), -0.24), 0.16, 0.004, crystal, 5)
	_part(result, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.oval(Vector3.ZERO, Vector3(0.62, 0.43, 0.53), INK)
	_eyes(head, 0.15, 0.015, 0.247, Color("#f1acf0"))
	for side: float in [-1.0, 1.0]:
		head.segment(Vector3(side * 0.16, -0.09, 0.14), Vector3(side * 0.33, 0.10, 0.54),
			0.08, 0.004, crystal, 5)
	_part(result, &"head", Vector3(0, 0.55, 0.58), head)
	for side: float in [-1.0, 1.0]:
		for row in 2:
			var foot := LowPolyMesh.new()
			var knee := Vector3(side * 0.26, -0.10, 0.03)
			foot.segment(Vector3.ZERO, knee, 0.118, 0.11, shell)
			foot.segment(knee, knee + Vector3(side * 0.13, -0.39, 0.15), 0.105, 0.05, crystal)
			_part(result, _side("arm" if row == 0 else "leg", side),
				Vector3(side * 0.48, 0.49, 0.35 - row * 0.76), foot)
	return result

static func _imp() -> Dictionary:
	var result := {}
	var ember := Color("#cb553e")
	var horn := Color("#e9ab5c")
	var body := LowPolyMesh.new()
	body.oval(Vector3(0, 0.62, 0), Vector3(0.5, 0.57, 0.42), ember)
	for side: float in [-1.0, 1.0]:
		body.triangle(Vector3(side * 0.14, 0.51, -0.11), Vector3(side * 0.63, 0.94, -0.30),
			Vector3(side * 0.23, 0.98, -0.14), INK)
	_part(result, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.oval(Vector3.ZERO, Vector3(0.51, 0.47, 0.49), ember)
	for side: float in [-1.0, 1.0]:
		head.segment(Vector3(side * 0.14, 0.12, 0), Vector3(side * 0.30, 0.45, -0.06),
			0.09, 0.004, horn, 6)
	_eyes(head, 0.113, 0.047, 0.23, horn)
	_part(result, &"head", Vector3(0, 0.98, 0.07), head)
	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.15, -0.29, 0.19), 0.078, 0.056, ember)
		if side > 0.0:
			arm.oval(Vector3(side * 0.19, -0.28, 0.25), Vector3(0.25, 0.29, 0.25), horn)
		_part(result, _side("arm", side), Vector3(side * 0.22, 0.75, 0), arm)
		_part(result, _side("leg", side), Vector3(side * 0.14, 0.42, 0), _boot(0.36, 0.065, ember, INK))
	return result

static func _stalker() -> Dictionary:
	var result := {}
	var dusk := Color("#4f436b")
	var violet := Color("#917bb0")
	var blade := Color("#a7cada")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 1.19, 0), 0.30, 0.24, 0.78, dusk, 6)
	body.taper(Vector3(0, 1.53, -0.01), 0.27, 0.40, 0.24, violet, 6)
	body.segment(Vector3(-0.31, 1.57, -0.16), Vector3(-0.49, 1.99, -0.30), 0.17, 0.025, dusk, 5)
	body.segment(Vector3(0.31, 1.57, -0.16), Vector3(0.49, 1.99, -0.30), 0.17, 0.025, dusk, 5)
	_part(result, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.taper(Vector3.ZERO, 0.19, 0.23, 0.43, dusk, 6)
	head.box(Vector3(0, 0.052, 0.19), Vector3(0.25, 0.08, 0.13), INK)
	_eyes(head, 0.077, 0.051, 0.243, Color("#ff9bcd"))
	_part(result, &"head", Vector3(0, 1.84, 0), head)
	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		var joint := Vector3(side * 0.25, -0.52, 0.09)
		arm.segment(Vector3.ZERO, joint, 0.11, 0.079, dusk)
		arm.segment(joint, joint + Vector3(side * 0.23, -0.07, 0.45), 0.13, 0.008, blade, 4)
		_part(result, _side("arm", side), Vector3(side * 0.31, 1.50, 0), arm)
		_part(result, _side("leg", side), Vector3(side * 0.17, 0.83, 0), _boot(0.73, 0.12, dusk, violet))
	return result
