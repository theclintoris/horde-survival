extends RefCounted
class_name ActorModels

const INK := Color("#252034")
const BONE := Color("#e9d9a7")
const GOLD := Color("#e8ac58")
const STEEL := Color("#b3c5ce")

static func wizard() -> Dictionary:
	var parts := {}
	var robe := Color("#334582")
	var blue := Color("#5264ad")
	var trim := Color("#e0b764")
	var leather := Color("#453043")
	var skin := Color("#e3aa83")
	var silver := Color("#e5e6eb")
	var cloth := LowPolyMesh.new()
	cloth.taper(Vector3(0, 0.66, 0), 0.45, 0.26, 0.79, robe, 10)
	cloth.taper(Vector3(0, 0.31, 0), 0.45, 0.429, 0.075, trim, 10)
	cloth.taper(Vector3(0, 1.16, 0), 0.27, 0.365, 0.43, blue)
	cloth.taper(Vector3(0, 1.01, 0), 0.302, 0.304, 0.12, leather)
	cloth.box(Vector3(0, 1.01, 0.298), Vector3(0.16, 0.15, 0.043), trim)
	cloth.box(Vector3(0, 1.01, 0.329), Vector3(0.095, 0.09, 0.026), leather)
	cloth.oval(Vector3(0, 1.36, 0.05), Vector3(0.66, 0.19, 0.55), Color("#487da0"))
	cloth.box(Vector3(0, 1.335, 0.338), Vector3(0.105, 0.105, 0.035), GOLD, Vector3(0, 0, PI / 4.0))
	# The cloak extends from the shoulders into a flared, split hem.
	var cape := Color("#253464")
	_double_face(cloth, Vector3(-0.34, 1.34, -0.22), Vector3(0.35, 1.34, -0.22), Vector3(0.0, 0.46, -0.53), cape)
	_double_face(cloth, Vector3(-0.34, 1.34, -0.22), Vector3(0, 0.46, -0.53), Vector3(-0.48, 0.30, -0.50), Color("#3d4e91"))
	_double_face(cloth, Vector3(0.35, 1.34, -0.22), Vector3(0.48, 0.30, -0.50), Vector3(0, 0.46, -0.53), robe)
	_part(parts, &"body", Vector3.ZERO, cloth)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.035, 0), Vector3(0.45, 0.46, 0.42), skin)
	head.oval(Vector3(0, -0.048, -0.096), Vector3(0.49, 0.43, 0.31), silver)
	head.oval(Vector3(0, -0.144, 0.17), Vector3(0.37, 0.39, 0.26), silver)
	head.oval(Vector3(0, -0.041, 0.202), Vector3(0.12, 0.10, 0.13), skin)
	for side: float in [-1.0, 1.0]:
		head.oval(Vector3(0.105 * side, 0.025, 0.184), Vector3(0.058, 0.044, 0.033), INK)
		head.oval(Vector3(0.113 * side, 0.084, 0.187), Vector3(0.106, 0.045, 0.043), silver, Vector3(0, 0, side * 0.15))
		head.oval(Vector3(0.216 * side, -0.012, 0.017), Vector3(0.10, 0.14, 0.12), skin)
	var hat := Color("#3b4d97")
	head.taper(Vector3(0, 0.235, 0), 0.603, 0.56, 0.085, hat, 12, Vector3(0, 0, 0.09))
	head.taper(Vector3(-0.02, 0.312, -0.01), 0.38, 0.348, 0.11, trim, 10, Vector3(0, 0, 0.09))
	head.segment(Vector3(-0.03, 0.35, -0.015), Vector3(-0.105, 0.67, -0.055), 0.34, 0.207, hat, 9)
	head.segment(Vector3(-0.105, 0.67, -0.055), Vector3(-0.25, 0.88, -0.11), 0.208, 0.076, blue, 9)
	head.segment(Vector3(-0.25, 0.88, -0.11), Vector3(-0.405, 0.9, -0.115), 0.082, 0.006, hat, 8)
	head.box(Vector3(0.04, 0.325, 0.35), Vector3(0.12, 0.105, 0.027), Color("#f8df96"), Vector3(0, 0, 0.12))
	_part(parts, &"head", Vector3(0, 1.57, 0.018), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.13, -0.38, 0.07), 0.167, 0.143, blue, 8)
		arm.taper(Vector3(side * 0.13, -0.358, 0.066), 0.15, 0.15, 0.07, trim)
		arm.oval(Vector3(side * 0.14, -0.425, 0.077), Vector3(0.20, 0.22, 0.21), skin)
		if side < 0.0:
			var wood := Color("#62412f")
			arm.segment(Vector3(-0.175, -1.17, 0.105), Vector3(-0.175, 0.44, 0.22), 0.047, 0.066, wood)
			arm.segment(Vector3(-0.175, 0.32, 0.218), Vector3(-0.175, 0.49, 0.232), 0.096, 0.101, GOLD, 7)
			arm.oval(Vector3(-0.174, 0.562, 0.234), Vector3(0.219, 0.27, 0.219), Color("#82f5e3"))
			arm.taper(Vector3(-0.175, -0.95, 0.12), 0.053, 0.053, 0.074, trim)
		_part(parts, _side("arm", side), Vector3(side * 0.34, 1.33, 0.01), arm)

		var boot := LowPolyMesh.new()
		boot.oval(Vector3(0, -0.18, 0.095), Vector3(0.273, 0.225, 0.44), leather)
		boot.taper(Vector3(0, -0.009, 0.018), 0.102, 0.12, 0.30, leather)
		boot.box(Vector3(0, -0.1, 0.215), Vector3(0.135, 0.05, 0.05), trim)
		_part(parts, _side("leg", side), Vector3(side * 0.20, 0.29, 0), boot)
	return parts

static func raider() -> Dictionary:
	var parts := {}
	var old_bone := Color("#bcaa7d")
	var rust := Color("#a44435")
	var slate := Color("#473d43")
	var body := LowPolyMesh.new()
	body.segment(Vector3(0, 0.63, -0.035), Vector3(0, 1.37, -0.035), 0.094, 0.103, old_bone)
	body.oval(Vector3(0, 0.69, 0), Vector3(0.48, 0.28, 0.26), old_bone)
	for i in 4:
		var level := 0.925 + i * 0.098
		body.oval(Vector3(0, level, 0.022), Vector3(0.49 - (3 - i) * 0.033, 0.076, 0.329), BONE)
		body.box(Vector3(0, level, 0.12), Vector3(0.20, 0.074, 0.11), old_bone)
	body.oval(Vector3(0, 1.36, 0.035), Vector3(0.55, 0.20, 0.4), rust)
	body.oval(Vector3(0.28, 1.25, -0.015), Vector3(0.22, 0.14, 0.21), slate)
	body.box(Vector3(-0.20, 1.16, -0.05), Vector3(0.13, 0.39, 0.14), rust, Vector3(0.15, 0.12, -0.12))
	_part(parts, &"body", Vector3.ZERO, body)
	var skull := LowPolyMesh.new()
	skull.oval(Vector3(0, 0.09, 0), Vector3(0.46, 0.43, 0.40), BONE)
	skull.box(Vector3(0, -0.111, 0.07), Vector3(0.315, 0.13, 0.24), old_bone)
	skull.box(Vector3(0, -0.119, 0.202), Vector3(0.245, 0.052, 0.027), INK)
	for side: float in [-1.0, 1.0]:
		skull.oval(Vector3(side * 0.11, 0.07, 0.158), Vector3(0.16, 0.142, 0.10), INK)
		skull.oval(Vector3(side * 0.11, 0.065, 0.207), Vector3(0.046, 0.044, 0.028), Color("#ef9042"))
		skull.box(Vector3(side * 0.10, -0.12, 0.221), Vector3(0.036, 0.051, 0.028), BONE)
	skull.oval(Vector3(0, -0.024, 0.185), Vector3(0.096, 0.086, 0.07), INK)
	skull.taper(Vector3(0, 0.221, -0.005), 0.235, 0.208, 0.09, rust, 8, Vector3(0.03, 0, 0.13))
	_part(parts, &"head", Vector3(0, 1.50, 0.04), skull)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.oval(Vector3.ZERO, Vector3(0.194, 0.20, 0.19), old_bone)
		arm.segment(Vector3.ZERO, Vector3(side * 0.075, -0.278, 0.028), 0.071, 0.055, BONE)
		arm.segment(Vector3(side * 0.075, -0.278, 0.028), Vector3(side * 0.086, -0.48, 0.17), 0.068, 0.066, old_bone)
		arm.oval(Vector3(side * 0.087, -0.48, 0.17), Vector3(0.143, 0.142, 0.158), BONE)
		if side > 0.0:
			arm.segment(Vector3(0.08, -0.59, 0.17), Vector3(0.08, -0.36, 0.17), 0.052, 0.052, slate)
			arm.box(Vector3(0.08, -0.34, 0.17), Vector3(0.25, 0.07, 0.081), rust)
			arm.box(Vector3(0.08, -0.08, 0.17), Vector3(0.114, 0.47, 0.053), STEEL)
			arm.segment(Vector3(0.08, 0.15, 0.17), Vector3(0.08, 0.278, 0.17), 0.057, 0.001, STEEL, 4)
		_part(parts, _side("arm", side), Vector3(side * 0.276, 1.253, 0), arm)

		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(0, -0.285, 0.052), 0.081, 0.073, BONE)
		leg.segment(Vector3(0, -0.285, 0.052), Vector3(0, -0.57, -0.008), 0.073, 0.065, old_bone)
		leg.oval(Vector3(0, -0.606, 0.071), Vector3(0.225, 0.157, 0.32), slate)
		_part(parts, _side("leg", side), Vector3(side * 0.156, 0.69, 0), leg)
	return parts

static func hound() -> Dictionary:
	var parts := {}
	var bark := Color("#873e2c")
	var rust := Color("#af5435")
	var dark := Color("#512f38")
	var spines := Color("#d07844")
	var body := LowPolyMesh.new()
	body.oval(Vector3(0, 0.58, -0.05), Vector3(0.65, 0.54, 1.23), bark)
	body.oval(Vector3(0, 0.66, 0.30), Vector3(0.60, 0.64, 0.59), rust)
	for i in 3:
		body.taper(Vector3(0, 0.87 - i * 0.049, 0.26 - i * 0.226), 0.119, 0.006, 0.24, spines, 5, Vector3(-0.48, 0, 0))
	_part(parts, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.oval(Vector3.ZERO, Vector3(0.55, 0.48, 0.56), rust)
	head.oval(Vector3(0, -0.093, 0.269), Vector3(0.374, 0.284, 0.527), dark)
	head.oval(Vector3(0, -0.022, 0.475), Vector3(0.235, 0.133, 0.133), INK)
	for side: float in [-1.0, 1.0]:
		head.taper(Vector3(side * 0.167, 0.236, -0.065), 0.113, 0.009, 0.355, bark, 4, Vector3(-0.17, 0, -side * 0.33))
		head.oval(Vector3(side * 0.222, 0.042, 0.181), Vector3(0.099, 0.065, 0.124), Color("#ffd07b"))
		head.taper(Vector3(side * 0.17, -0.187, 0.334), 0.009, 0.046, 0.154, BONE, 5)
	_part(parts, &"head", Vector3(0, 0.775, 0.47), head)
	var tail := LowPolyMesh.new()
	tail.segment(Vector3.ZERO, Vector3(0, 0.128, -0.295), 0.126, 0.088, bark)
	tail.segment(Vector3(0, 0.128, -0.295), Vector3(0.06, 0.23, -0.526), 0.089, 0.013, spines)
	_part(parts, &"tail", Vector3(0, 0.641, -0.55), tail)

	for row: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			var leg := LowPolyMesh.new()
			leg.segment(Vector3.ZERO, Vector3(side * 0.039, -0.224, -row * 0.106), 0.119, 0.082, bark)
			leg.segment(Vector3(side * 0.039, -0.224, -row * 0.106), Vector3(side * 0.06, -0.48, 0.075), 0.076, 0.058, dark)
			leg.oval(Vector3(side * 0.063, -0.48, 0.133), Vector3(0.185, 0.143, 0.243), dark)
			leg.box(Vector3(side * 0.063, -0.49, 0.237), Vector3(0.095, 0.05, 0.051), BONE)
			_part(parts, _side("arm" if row > 0.0 else "leg", side), Vector3(side * 0.235, 0.535, row * 0.392), leg)
	return parts

static func guard() -> Dictionary:
	var parts := {}
	var rock := Color("#4d4258")
	var shadow := Color("#463945")
	var clay := Color("#986451")
	var ore := Color("#ec9861")
	var body := LowPolyMesh.new()
	body.oval(Vector3(0, 1.19, 0), Vector3(1.13, 1.02, 0.88), rock)
	body.oval(Vector3(0, 0.74, 0), Vector3(0.75, 0.56, 0.63), shadow)
	body.box(Vector3(0, 1.15, 0.42), Vector3(0.30, 0.34, 0.082), clay, Vector3(0, 0, PI / 4.0))
	body.box(Vector3(0, 1.15, 0.48), Vector3(0.126, 0.171, 0.038), ore, Vector3(0, 0, PI / 4.0))
	for side: float in [-1.0, 1.0]:
		body.oval(Vector3(side * 0.52, 1.53, -0.039), Vector3(0.51, 0.49, 0.66), clay, Vector3(0, 0, side * 0.33))
		body.taper(Vector3(side * 0.55, 1.81, -0.08), 0.125, 0.016, 0.37, rock, 5, Vector3(0, 0, -side * 0.47))
	_part(parts, &"body", Vector3.ZERO, body)
	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.04, 0), Vector3(0.68, 0.58, 0.43), rock)
	head.box(Vector3(0, 0.015, 0.199), Vector3(0.35, 0.135, 0.109), shadow)
	head.box(Vector3(0, 0.103, 0.20), Vector3(0.52, 0.14, 0.15), clay, Vector3(0.12, 0, 0))
	for side: float in [-1.0, 1.0]:
		head.box(Vector3(side * 0.119, 0.021, 0.271), Vector3(0.107, 0.07, 0.038), Color("#ffd687"), Vector3(0, 0, side * -0.26))
		head.taper(Vector3(side * 0.24, -0.05, 0.146), 0.067, 0.007, 0.24, BONE, 5, Vector3(0.25, 0, -side * 0.17))
	_part(parts, &"head", Vector3(0, 1.69, 0.174), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.oval(Vector3(side * 0.045, -0.175, 0), Vector3(0.44, 0.56, 0.47), rock)
		arm.oval(Vector3(side * 0.086, -0.533, 0.105), Vector3(0.57, 0.64, 0.51), clay)
		arm.box(Vector3(side * 0.096, -0.543, 0.339), Vector3(0.13, 0.28, 0.07), shadow, Vector3(0, 0, side * 0.34))
		arm.oval(Vector3(side * 0.085, -0.743, 0.12), Vector3(0.44, 0.39, 0.43), rock)
		_part(parts, _side("arm", side), Vector3(side * 0.559, 1.46, 0), arm)
		var leg := LowPolyMesh.new()
		leg.oval(Vector3(0, -0.30, 0.05), Vector3(0.405, 0.58, 0.43), rock)
		leg.oval(Vector3(0, -0.53, 0.177), Vector3(0.441, 0.231, 0.62), shadow)
		_part(parts, _side("leg", side), Vector3(side * 0.31, 0.66, 0), leg)
	return parts

static func cleric() -> Dictionary:
	var parts := {}
	var robe := Color("#3a3060")
	var deep := Color("#2a2247")
	var stole := Color("#efe2c2")
	var trim := Color("#d9b364")
	var skin := Color("#e3aa83")
	# Robe: wider at the hem and longer than the wizard's, with a stole down the front.
	var cloth := LowPolyMesh.new()
	cloth.taper(Vector3(0, 0.62, 0), 0.52, 0.30, 0.84, robe, 10)
	cloth.taper(Vector3(0, 0.22, 0), 0.52, 0.50, 0.10, trim, 10)
	cloth.taper(Vector3(0, 1.14, 0), 0.30, 0.40, 0.46, robe)
	cloth.box(Vector3(-0.10, 0.92, 0.275), Vector3(0.075, 0.50, 0.03), stole)
	cloth.box(Vector3(0.10, 0.92, 0.275), Vector3(0.075, 0.50, 0.03), stole)
	cloth.oval(Vector3(0, 1.335, 0.04), Vector3(0.70, 0.22, 0.58), stole)
	cloth.box(Vector3(0, 1.315, 0.315), Vector3(0.10, 0.10, 0.03), trim, Vector3(0, 0, PI / 4.0))
	_part(parts, &"body", Vector3.ZERO, cloth)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.04, 0), Vector3(0.45, 0.46, 0.42), skin)
	for side: float in [-1.0, 1.0]:
		head.oval(Vector3(side * 0.145, 0.02, 0.17), Vector3(0.075, 0.10, 0.05), Color("#2a2135"))
	# Mitre: flat-topped, tall, with a vertical gold band - never a wizard cone.
	head.taper(Vector3(0, 0.28, 0), 0.30, 0.44, 0.40, stole, 8)
	head.taper(Vector3(0, 0.50, 0), 0.26, 0.30, 0.20, deep, 8)
	head.box(Vector3(0, 0.30, 0.205), Vector3(0.085, 0.42, 0.03), trim)
	head.oval(Vector3(0, -0.10, -0.14), Vector3(0.30, 0.20, 0.16), stole)
	_part(parts, &"head", Vector3(0, 1.44, 0), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.taper(Vector3(0, -0.20, 0), 0.155, 0.135, 0.46, robe, 8)
		arm.oval(Vector3(0, -0.44, 0), Vector3(0.15, 0.17, 0.15), skin)
		if side > 0.0:
			# Mace in the right hand: short haft, blocky flanged head.
			arm.taper(Vector3(0.02, -0.52, 0.10), 0.05, 0.05, 0.40, Color("#5a4632"), 6)
			arm.box(Vector3(0.02, -0.50, 0.33), Vector3(0.17, 0.17, 0.17), STEEL)
			arm.box(Vector3(0.02, -0.50, 0.33), Vector3(0.21, 0.07, 0.07), trim)
			arm.box(Vector3(0.02, -0.50, 0.33), Vector3(0.07, 0.21, 0.07), trim)
		_part(parts, StringName("arm_%s" % ("right" if side > 0.0 else "left")),
			Vector3(side * 0.30, 1.24, 0.0), arm)

	for side: float in [-1.0, 1.0]:
		var leg := LowPolyMesh.new()
		leg.taper(Vector3(0, -0.20, 0), 0.17, 0.15, 0.44, deep, 6)
		leg.box(Vector3(0, -0.42, 0.05), Vector3(0.17, 0.10, 0.24), Color("#3a2f2a"))
		_part(parts, StringName("leg_%s" % ("right" if side > 0.0 else "left")),
			Vector3(side * 0.15, 0.46, 0.0), leg)

	return parts

static func _side(part: String, side: float) -> StringName:
	return StringName(part + ("_left" if side < 0.0 else "_right"))

static func _part(parts: Dictionary, id: StringName, pivot: Vector3, design: LowPolyMesh) -> void:
	parts[id] = {"pivot": pivot, "mesh": design.bake()}

static func _double_face(design: LowPolyMesh, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	design.triangle(a, b, c, color)
	design.triangle(c, b, a, color.darkened(0.12))
