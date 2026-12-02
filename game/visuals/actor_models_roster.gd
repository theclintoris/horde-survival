extends RefCounted
class_name ActorModelsRoster

## The eight launch bodies that were still design-only. They are built the same
## way the wizard and cleric are built: LowPolyMesh primitives, flat vertex
## colours, and a weapon baked into an arm mesh so `ActorVisual.pose()` swings
## it. Each silhouette is the class's one readable idea at 20 m and from behind.

const INK := Color("#252034")
const BONE := Color("#e9d9a7")
const GOLD := Color("#e8ac58")
const STEEL := Color("#b3c5ce")
const SKIN := Color("#e3aa83")

static func _side(part: String, side: float) -> StringName:
	return StringName(part + "_left") if side < 0.0 else StringName(part + "_right")

static func _part(parts: Dictionary, id: StringName, pivot: Vector3, design: LowPolyMesh) -> void:
	parts[id] = {"pivot": pivot, "mesh": design.bake()}

static func _double_face(design: LowPolyMesh, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	design.triangle(a, b, c, color)
	design.triangle(a, c, b, color)

## Broadest shoulders in the game, a cream tabard over steel, a plumed great
## helm, and a two-handed warhammer in the right hand.
static func paladin() -> Dictionary:
	var parts := {}
	var cream := Color("#efe3c3")
	var plate := Color("#a8b6c1")
	var dark := Color("#4a5160")
	var trim := Color("#e8c169")
	var skirt := LowPolyMesh.new()
	skirt.taper(Vector3(0, 0.62, 0), 0.47, 0.30, 0.86, cream, 10)
	skirt.taper(Vector3(0, 0.255, 0), 0.47, 0.445, 0.075, dark, 10)
	skirt.box(Vector3(0, 1.05, 0.30), Vector3(0.13, 0.46, 0.05), plate)
	skirt.taper(Vector3(0, 1.21, 0), 0.30, 0.40, 0.32, plate, 9)
	skirt.taper(Vector3(0, 1.02, 0), 0.36, 0.365, 0.10, trim, 9)
	skirt.box(Vector3(0, 1.02, 0.356), Vector3(0.14, 0.12, 0.045), trim)
	# The wide pauldrons are what reads from behind.
	for side: float in [-1.0, 1.0]:
		skirt.oval(Vector3(side * 0.44, 1.30, 0), Vector3(0.42, 0.30, 0.46), plate)
		skirt.oval(Vector3(side * 0.44, 1.39, 0), Vector3(0.26, 0.08, 0.30), trim)
	skirt.oval(Vector3(0, 1.36, 0.02), Vector3(0.66, 0.20, 0.50), plate)
	skirt.taper(Vector3(0, 1.44, 0.02), 0.22, 0.30, 0.10, dark, 9)
	_part(parts, &"body", Vector3.ZERO, skirt)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.02, 0), Vector3(0.44, 0.46, 0.42), plate)
	head.box(Vector3(0, -0.03, 0.20), Vector3(0.30, 0.10, 0.05), INK)
	head.box(Vector3(0, 0.10, 0.19), Vector3(0.34, 0.05, 0.06), dark)
	head.box(Vector3(0, -0.19, 0.13), Vector3(0.20, 0.09, 0.06), dark)
	# Plume: three segments swept up and back.
	head.segment(Vector3(0, 0.20, -0.02), Vector3(0, 0.42, -0.12), 0.13, 0.10, Color("#c0453f"), 7)
	head.segment(Vector3(0, 0.42, -0.12), Vector3(0, 0.60, -0.30), 0.10, 0.07, Color("#d9564b"), 7)
	head.segment(Vector3(0, 0.60, -0.30), Vector3(0, 0.70, -0.52), 0.07, 0.01, Color("#c0453f"), 6)
	_part(parts, &"head", Vector3(0, 1.60, 0.02), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.10, -0.36, 0.09), 0.155, 0.132, plate, 8)
		arm.oval(Vector3(side * 0.10, -0.40, 0.10), Vector3(0.19, 0.20, 0.19), STEEL)
		if side > 0.0:
			var haft := Color("#6b4630")
			arm.segment(Vector3(0.09, -0.02, 0.11), Vector3(0.09, 0.62, 0.20), 0.045, 0.052, haft)
			arm.box(Vector3(0.09, 0.66, 0.21), Vector3(0.34, 0.20, 0.19), STEEL)
			arm.box(Vector3(0.09, 0.66, 0.21), Vector3(0.10, 0.22, 0.21), trim)
			arm.segment(Vector3(0.09, 0.30, 0.16), Vector3(0.09, 0.42, 0.18), 0.068, 0.062, GOLD, 6)
		_part(parts, _side("arm", side), Vector3(side * 0.36, 1.28, 0.01), arm)

		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(0, -0.30, 0.03), 0.135, 0.115, plate, 8)
		leg.segment(Vector3(0, -0.30, 0.03), Vector3(0, -0.56, 0.02), 0.115, 0.105, dark, 8)
		leg.oval(Vector3(0, -0.60, 0.08), Vector3(0.24, 0.20, 0.38), dark)
		_part(parts, _side("leg", side), Vector3(side * 0.185, 0.30, 0), leg)
	return parts

## A tower-shield slab on the left arm and a flat-topped helm: the two shapes
## that say "knight" without a label.
static func knight() -> Dictionary:
	var parts := {}
	var steel := Color("#9fb0bd")
	var darksteel := Color("#66727f")
	var leather := Color("#42322c")
	var red := Color("#b23a34")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.70, 0), 0.40, 0.34, 0.74, darksteel, 9)
	body.taper(Vector3(0, 0.36, 0), 0.40, 0.385, 0.09, leather, 9)
	body.taper(Vector3(0, 1.14, 0), 0.33, 0.40, 0.40, steel, 9)
	body.box(Vector3(0, 1.12, 0.335), Vector3(0.12, 0.34, 0.05), red)
	body.box(Vector3(0, 1.30, 0.355), Vector3(0.09, 0.07, 0.04), GOLD)
	body.oval(Vector3(0, 1.32, 0.01), Vector3(0.60, 0.20, 0.46), darksteel)
	_part(parts, &"body", Vector3.ZERO, body)

	var head := LowPolyMesh.new()
	head.box(Vector3(0, 0.03, 0), Vector3(0.42, 0.36, 0.40), steel)
	head.box(Vector3(0, -0.02, 0.185), Vector3(0.32, 0.075, 0.05), INK)
	head.box(Vector3(0, 0.14, 0.13), Vector3(0.30, 0.06, 0.20), darksteel)
	head.box(Vector3(0, -0.13, 0.16), Vector3(0.16, 0.09, 0.09), darksteel)
	head.segment(Vector3(0, 0.20, -0.02), Vector3(0, 0.34, -0.18), 0.09, 0.05, red, 5)
	_part(parts, &"head", Vector3(0, 1.50, 0.01), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.09, -0.34, 0.08), 0.145, 0.125, steel, 8)
		arm.oval(Vector3(side * 0.09, -0.38, 0.09), Vector3(0.18, 0.19, 0.18), STEEL)
		if side < 0.0:
			# The tower shield: a tall slab past the knee, gold rim.
			arm.box(Vector3(-0.20, -0.42, 0.16), Vector3(0.13, 0.92, 0.55), leather)
			arm.box(Vector3(-0.245, -0.42, 0.17), Vector3(0.035, 0.98, 0.60), GOLD)
			arm.box(Vector3(-0.20, -0.42, 0.445), Vector3(0.11, 0.62, 0.03), red)
		else:
			arm.segment(Vector3(0.10, -0.30, 0.10), Vector3(0.10, 0.30, 0.20), 0.045, 0.050, leather)
			arm.box(Vector3(0.10, 0.34, 0.21), Vector3(0.24, 0.075, 0.09), GOLD)
			arm.box(Vector3(0.10, -0.02, 0.15), Vector3(0.055, 0.55, 0.05), STEEL)
		_part(parts, _side("arm", side), Vector3(side * 0.32, 1.24, 0.01), arm)

	for side: float in [-1.0, 1.0]:
		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(0, -0.30, 0.02), 0.125, 0.110, darksteel, 8)
		leg.segment(Vector3(0, -0.30, 0.02), Vector3(0, -0.55, 0.01), 0.105, 0.095, darksteel, 8)
		leg.oval(Vector3(0, -0.60, 0.07), Vector3(0.23, 0.19, 0.36), leather)
		_part(parts, _side("leg", side), Vector3(side * 0.17, 0.28, 0), leg)
	return parts

## Hood up, short cape, slim, hands low, a dagger in each hand.
static func rogue() -> Dictionary:
	var parts := {}
	var leather := Color("#4a3427")
	var moss := Color("#54683f")
	var scarf := Color("#b8593f")
	var dark := Color("#2d2a2c")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.78, 0), 0.31, 0.25, 0.66, dark, 8)
	body.taper(Vector3(0, 0.52, 0), 0.31, 0.30, 0.08, leather, 8)
	body.taper(Vector3(0, 1.14, 0), 0.25, 0.32, 0.34, moss, 8)
	body.box(Vector3(0, 1.05, 0.27), Vector3(0.30, 0.13, 0.06), leather)
	body.box(Vector3(0, 1.24, 0.02), Vector3(0.44, 0.09, 0.30), leather)
	for side: float in [-1.0, 1.0]:
		body.oval(Vector3(side * 0.30, 1.22, 0), Vector3(0.20, 0.16, 0.24), leather)
	# Short cape, split, ends mid-back.
	_double_face(body, Vector3(-0.30, 1.26, -0.16), Vector3(0.30, 1.26, -0.16), Vector3(0.0, 0.74, -0.34), moss)
	_double_face(body, Vector3(-0.30, 1.26, -0.16), Vector3(0, 0.74, -0.34), Vector3(-0.24, 0.86, -0.26), dark)
	body.box(Vector3(0, 1.10, -0.20), Vector3(0.16, 0.10, 0.08), scarf)
	_part(parts, &"body", Vector3.ZERO, body)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.03, 0), Vector3(0.42, 0.42, 0.40), SKIN)
	for side: float in [-1.0, 1.0]:
		head.oval(Vector3(side * 0.09, 0.045, 0.192), Vector3(0.055, 0.05, 0.03), INK)
	# The scarf sits at the mouth, leaving the eyes readable under the hood.
	head.box(Vector3(0, -0.10, 0.196), Vector3(0.28, 0.09, 0.05), scarf)
	head.box(Vector3(0, -0.10, 0.224), Vector3(0.09, 0.03, 0.02), dark)
	# Hood: a shell over the skull with a pointed peak.
	head.oval(Vector3(0, 0.09, -0.02), Vector3(0.50, 0.50, 0.48), moss)
	head.taper(Vector3(0, 0.26, -0.05), 0.30, 0.06, 0.24, moss, 7, Vector3(0.18, 0, 0))
	_part(parts, &"head", Vector3(0, 1.48, 0.02), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.10, -0.34, 0.09), 0.115, 0.095, moss, 7)
		arm.oval(Vector3(side * 0.11, -0.37, 0.10), Vector3(0.15, 0.16, 0.15), leather)
		# The dagger: a short curved blade low in the hand.
		arm.segment(Vector3(side * 0.12, -0.44, 0.12), Vector3(side * 0.15, -0.62, 0.30), 0.038, 0.030, dark, 5)
		arm.segment(Vector3(side * 0.15, -0.62, 0.30), Vector3(side * 0.17, -0.78, 0.42), 0.030, 0.002, STEEL, 4)
		arm.box(Vector3(side * 0.125, -0.46, 0.15), Vector3(0.10, 0.035, 0.05), GOLD)
		_part(parts, _side("arm", side), Vector3(side * 0.28, 1.20, 0.0), arm)

		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(0, -0.32, 0.03), 0.100, 0.085, dark, 7)
		leg.segment(Vector3(0, -0.32, 0.03), Vector3(0, -0.58, 0.02), 0.082, 0.076, leather, 7)
		leg.oval(Vector3(0, -0.62, 0.09), Vector3(0.20, 0.16, 0.32), leather)
		_part(parts, _side("leg", side), Vector3(side * 0.135, 0.26, 0), leg)
	return parts

## No hood: a masked face band, two long scarf tails streaming behind, and a
## single curved dagger. Near-black violet with one ember note.
static func assassin() -> Dictionary:
	var parts := {}
	var violet := Color("#2b2438")
	var shadow := Color("#1c1922")
	var ember := Color("#e07a35")
	var mask := BONE
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.76, 0), 0.30, 0.24, 0.70, shadow, 8)
	body.taper(Vector3(0, 1.14, 0), 0.24, 0.31, 0.36, violet, 8)
	body.taper(Vector3(0, 1.02, 0), 0.26, 0.265, 0.10, ember, 8)
	body.oval(Vector3(0, 1.30, 0.01), Vector3(0.52, 0.18, 0.42), violet)
	# Two long tails: the read from behind.
	_double_face(body, Vector3(-0.13, 1.24, -0.16), Vector3(0.13, 1.24, -0.16), Vector3(-0.10, 0.10, -0.62), Color("#3a3150"))
	_double_face(body, Vector3(0.13, 1.24, -0.16), Vector3(0.20, 0.16, -0.58), Vector3(-0.10, 0.10, -0.62), violet)
	_double_face(body, Vector3(-0.24, 1.20, -0.14), Vector3(-0.05, 1.20, -0.16), Vector3(-0.34, 0.22, -0.48), Color("#332b45"))
	_part(parts, &"body", Vector3.ZERO, body)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.03, 0), Vector3(0.40, 0.42, 0.38), Color("#d8cdb4"))
	head.box(Vector3(0, 0.02, 0.19), Vector3(0.30, 0.14, 0.05), mask)
	head.box(Vector3(0, 0.045, 0.213), Vector3(0.07, 0.05, 0.02), INK)
	head.oval(Vector3(0, 0.10, -0.03), Vector3(0.44, 0.40, 0.42), violet)
	head.box(Vector3(0, 0.20, 0.10), Vector3(0.12, 0.06, 0.10), ember)
	_part(parts, &"head", Vector3(0, 1.50, 0.01), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.11, -0.36, 0.08), 0.112, 0.090, violet, 7)
		arm.oval(Vector3(side * 0.11, -0.39, 0.09), Vector3(0.14, 0.15, 0.14), shadow)
		if side > 0.0:
			arm.segment(Vector3(0.12, -0.44, 0.11), Vector3(0.20, -0.60, 0.30), 0.036, 0.032, shadow, 5)
			arm.segment(Vector3(0.20, -0.60, 0.30), Vector3(0.30, -0.66, 0.46), 0.032, 0.002, STEEL, 4)
			arm.box(Vector3(0.13, -0.46, 0.13), Vector3(0.09, 0.032, 0.05), ember)
		_part(parts, _side("arm", side), Vector3(side * 0.27, 1.20, 0.0), arm)

		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(0, -0.33, 0.03), 0.098, 0.082, shadow, 7)
		leg.segment(Vector3(0, -0.33, 0.03), Vector3(0, -0.59, 0.02), 0.080, 0.072, violet, 7)
		leg.oval(Vector3(0, -0.63, 0.09), Vector3(0.19, 0.16, 0.32), shadow)
		_part(parts, _side("leg", side), Vector3(side * 0.13, 0.26, 0), leg)
	return parts

## A quiver of arrows over the shoulder and a bow held across the body.
static func ranger() -> Dictionary:
	var parts := {}
	var green := Color("#40573a")
	var ochre := Color("#9c7644")
	var leather := Color("#5a402b")
	var leaf := Color("#6b8a53")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.74, 0), 0.33, 0.27, 0.74, green, 9)
	body.taper(Vector3(0, 0.38, 0), 0.33, 0.32, 0.08, leather, 9)
	body.taper(Vector3(0, 1.13, 0), 0.27, 0.35, 0.38, leather, 9)
	body.box(Vector3(0, 1.06, 0.30), Vector3(0.24, 0.42, 0.06), ochre)
	body.oval(Vector3(0, 1.31, 0.01), Vector3(0.58, 0.19, 0.44), green)
	# Quiver: a slanted tube over the right shoulder, arrows out the top.
	body.taper(Vector3(0.22, 1.16, -0.20), 0.14, 0.11, 0.56, ochre, 7, Vector3(0.28, 0, -0.16))
	for i in 3:
		body.segment(Vector3(0.26 - i * 0.05, 1.40, -0.28), Vector3(0.30 - i * 0.05, 1.62, -0.36), 0.022, 0.016, leather, 4)
		body.taper(Vector3(0.30 - i * 0.05, 1.66, -0.38), 0.05, 0.01, 0.10, Color("#d9d2b6"), 4)
	_double_face(body, Vector3(-0.28, 1.24, -0.14), Vector3(0.02, 1.26, -0.18), Vector3(-0.18, 0.86, -0.30), leaf)
	_part(parts, &"body", Vector3.ZERO, body)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.03, 0), Vector3(0.41, 0.42, 0.39), SKIN)
	head.box(Vector3(0, -0.02, 0.185), Vector3(0.24, 0.05, 0.04), INK)
	head.oval(Vector3(0, 0.10, -0.02), Vector3(0.50, 0.48, 0.46), green)
	head.taper(Vector3(0, 0.25, -0.06), 0.32, 0.08, 0.22, leaf, 7, Vector3(0.22, 0, 0))
	head.box(Vector3(0, 0.30, -0.12), Vector3(0.05, 0.16, 0.05), ochre)
	_part(parts, &"head", Vector3(0, 1.49, 0.02), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.10, -0.35, 0.08), 0.122, 0.100, green, 7)
		arm.oval(Vector3(side * 0.11, -0.38, 0.09), Vector3(0.15, 0.16, 0.15), leather)
		if side < 0.0:
			# The bow: a vertical arc of segments held out from the hand.
			arm.segment(Vector3(-0.14, -0.70, 0.16), Vector3(-0.30, -0.36, 0.22), 0.030, 0.034, Color("#6d4a2f"), 5)
			arm.segment(Vector3(-0.30, -0.36, 0.22), Vector3(-0.36, 0.02, 0.24), 0.034, 0.030, Color("#6d4a2f"), 5)
			arm.segment(Vector3(-0.36, 0.02, 0.24), Vector3(-0.30, 0.40, 0.22), 0.030, 0.034, Color("#6d4a2f"), 5)
			arm.segment(Vector3(-0.30, 0.40, 0.22), Vector3(-0.14, 0.74, 0.16), 0.034, 0.030, Color("#8a5f3b"), 5)
			arm.segment(Vector3(-0.14, -0.70, 0.16), Vector3(-0.14, 0.74, 0.16), 0.008, 0.008, Color("#e5dfc8"), 3)
			arm.box(Vector3(-0.36, 0.02, 0.24), Vector3(0.10, 0.13, 0.09), ochre)
		_part(parts, _side("arm", side), Vector3(side * 0.29, 1.22, 0.0), arm)

		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(0, -0.31, 0.03), 0.108, 0.092, green, 7)
		leg.segment(Vector3(0, -0.31, 0.03), Vector3(0, -0.57, 0.03), 0.090, 0.082, leather, 7)
		leg.oval(Vector3(0, -0.61, 0.10), Vector3(0.21, 0.17, 0.35), leather)
		_part(parts, _side("leg", side), Vector3(side * 0.145, 0.28, 0), leg)
	return parts

## No hat and no staff: two orbs floating at shoulder height, indigo and magenta
## with a gold circlet.
static func sorcerer() -> Dictionary:
	var parts := {}
	var indigo := Color("#312a63")
	var magenta := Color("#a03b7c")
	var trim := Color("#e0b764")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.68, 0), 0.44, 0.26, 0.82, indigo, 10)
	body.taper(Vector3(0, 0.32, 0), 0.44, 0.418, 0.075, magenta, 10)
	body.taper(Vector3(0, 1.15, 0), 0.26, 0.36, 0.44, Color("#413a7d"))
	body.taper(Vector3(0, 1.02, 0), 0.30, 0.302, 0.10, trim)
	body.box(Vector3(0, 1.03, 0.30), Vector3(0.15, 0.16, 0.05), magenta)
	body.oval(Vector3(0, 1.36, 0.03), Vector3(0.62, 0.18, 0.50), magenta)
	# Robe hem is cut in three points so the silhouette is not the wizard's.
	for i in 3:
		var x := -0.26 + i * 0.26
		_double_face(body, Vector3(x - 0.14, 0.28, 0.36), Vector3(x + 0.14, 0.28, 0.36), Vector3(x, 0.06, 0.42), Color("#231e4a"))
	_part(parts, &"body", Vector3.ZERO, body)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.03, 0), Vector3(0.43, 0.44, 0.41), SKIN)
	head.box(Vector3(0, -0.02, 0.19), Vector3(0.26, 0.05, 0.045), INK)
	head.oval(Vector3(0, 0.13, -0.01), Vector3(0.47, 0.34, 0.45), Color("#3a3254"))
	# A thin gold circlet, not a hat: the class famously wears none.
	head.taper(Vector3(0, 0.22, 0), 0.30, 0.28, 0.05, trim, 10)
	head.oval(Vector3(0.0, 0.27, 0.20), Vector3(0.09, 0.13, 0.09), Color("#d94fb0"))
	_part(parts, &"head", Vector3(0, 1.56, 0.02), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.10, -0.33, 0.10), 0.128, 0.104, indigo, 7)
		arm.oval(Vector3(side * 0.11, -0.37, 0.12), Vector3(0.15, 0.16, 0.15), SKIN)
		_part(parts, _side("arm", side), Vector3(side * 0.33, 1.32, 0.01), arm)

		var leg := LowPolyMesh.new()
		leg.taper(Vector3(0, -0.14, 0.02), 0.12, 0.10, 0.24, Color("#3a3366"), 7)
		leg.oval(Vector3(0, -0.30, 0.09), Vector3(0.21, 0.17, 0.34), indigo)
		_part(parts, _side("leg", side), Vector3(side * 0.155, 0.60, 0), leg)

	# The two orbs: extra parts, static, and the reason the class reads at range.
	for side: float in [-1.0, 1.0]:
		var orb := LowPolyMesh.new()
		orb.oval(Vector3.ZERO, Vector3(0.26, 0.26, 0.26), Color("#d95db8"))
		orb.oval(Vector3(0, 0, 0), Vector3(0.12, 0.12, 0.12), Color("#ffd9f2"))
		_part(parts, StringName("orb_" + ("left" if side < 0.0 else "right")), Vector3(side * 0.66, 1.44, 0.10), orb)
	return parts

## Skull-topped staff in the left hand (the wizard's grip), tattered hem, deep
## hood, an unhealthy green cast.
static func necromancer() -> Dictionary:
	var parts := {}
	var charcoal := Color("#33333a")
	var bonecloth := Color("#b9b39a")
	var rot := Color("#7fa05a")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.62, 0), 0.42, 0.28, 0.84, charcoal, 9)
	body.taper(Vector3(0, 0.30, 0), 0.42, 0.398, 0.075, bonecloth, 9)
	body.taper(Vector3(0, 1.14, 0), 0.27, 0.34, 0.42, Color("#3f3f48"))
	body.box(Vector3(0, 1.02, 0.30), Vector3(0.11, 0.20, 0.05), rot)
	body.oval(Vector3(0, 1.35, 0.02), Vector3(0.60, 0.18, 0.46), bonecloth)
	# Tattered hem: uneven points hanging below the robe.
	for i in 5:
		var x := -0.28 + i * 0.14
		_double_face(body, Vector3(x - 0.09, 0.32, 0.38), Vector3(x + 0.09, 0.32, 0.38), Vector3(x, 0.12 + (i % 2) * 0.07, 0.42), Color("#26262c"))
	_part(parts, &"body", Vector3.ZERO, body)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.03, 0), Vector3(0.36, 0.40, 0.36), BONE)
	head.box(Vector3(0, -0.05, 0.16), Vector3(0.22, 0.10, 0.06), INK)
	head.box(Vector3(-0.055, 0.06, 0.16), Vector3(0.045, 0.045, 0.03), rot)
	head.box(Vector3(0.055, 0.06, 0.16), Vector3(0.045, 0.045, 0.03), rot)
	# Deep hood over the skull.
	head.oval(Vector3(0, 0.12, -0.02), Vector3(0.52, 0.50, 0.48), charcoal)
	head.taper(Vector3(0, 0.26, -0.05), 0.34, 0.10, 0.20, charcoal, 7, Vector3(0.20, 0, 0))
	_part(parts, &"head", Vector3(0, 1.50, 0.01), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.10, -0.34, 0.08), 0.115, 0.092, charcoal, 7)
		arm.oval(Vector3(side * 0.11, -0.38, 0.09), Vector3(0.14, 0.15, 0.14), bonecloth)
		if side < 0.0:
			var wood := Color("#4a4038")
			arm.segment(Vector3(-0.16, -1.10, 0.12), Vector3(-0.16, 0.40, 0.20), 0.042, 0.058, wood)
			arm.segment(Vector3(-0.16, 0.34, 0.20), Vector3(-0.16, 0.50, 0.21), 0.085, 0.090, GOLD, 6)
			# The skull that tops it.
			arm.oval(Vector3(-0.16, 0.60, 0.22), Vector3(0.20, 0.22, 0.19), BONE)
			arm.box(Vector3(-0.16, 0.545, 0.31), Vector3(0.09, 0.06, 0.04), INK)
			arm.box(Vector3(-0.205, 0.625, 0.31), Vector3(0.035, 0.035, 0.03), rot)
			arm.box(Vector3(-0.115, 0.625, 0.31), Vector3(0.035, 0.035, 0.03), rot)
		_part(parts, _side("arm", side), Vector3(side * 0.33, 1.28, 0.01), arm)

		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(0, -0.30, 0.02), 0.115, 0.098, charcoal, 7)
		leg.oval(Vector3(0, -0.36, 0.09), Vector3(0.22, 0.17, 0.34), bonecloth)
		_part(parts, _side("leg", side), Vector3(side * 0.165, 0.48, 0), leg)
	return parts

## Two horns, clawed gauntlets, and a rune stone hovering above the right hand.
static func warlock() -> Dictionary:
	var parts := {}
	var crimson := Color("#53202a")
	var black := Color("#211a20")
	var ember := Color("#d4672a")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.66, 0), 0.40, 0.26, 0.80, black, 9)
	body.taper(Vector3(0, 0.30, 0), 0.40, 0.38, 0.08, crimson, 9)
	body.taper(Vector3(0, 1.15, 0), 0.27, 0.36, 0.42, crimson)
	body.taper(Vector3(0, 1.02, 0), 0.30, 0.305, 0.10, ember)
	body.box(Vector3(0, 1.04, 0.30), Vector3(0.15, 0.11, 0.05), ember)
	body.oval(Vector3(0, 1.36, 0.01), Vector3(0.62, 0.19, 0.48), black)
	# Ragged shoulder cape in two ember-tipped flaps.
	_double_face(body, Vector3(-0.30, 1.30, -0.16), Vector3(0.0, 1.34, -0.20), Vector3(-0.36, 0.72, -0.38), crimson)
	_double_face(body, Vector3(0.0, 1.34, -0.20), Vector3(0.32, 1.30, -0.16), Vector3(0.34, 0.76, -0.34), Color("#3d1820"))
	_part(parts, &"body", Vector3.ZERO, body)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.03, 0), Vector3(0.41, 0.43, 0.40), Color("#b8483c"))
	head.box(Vector3(0, -0.02, 0.185), Vector3(0.27, 0.05, 0.045), Color("#f2d27a"))
	head.box(Vector3(0, -0.09, 0.17), Vector3(0.19, 0.06, 0.05), black)
	head.oval(Vector3(0, 0.12, -0.01), Vector3(0.44, 0.34, 0.42), black)
	# Horns: two segments each, swept up and out, then back.
	for side: float in [-1.0, 1.0]:
		var a := Vector3(side * 0.20, 0.20, 0.0)
		var b := Vector3(side * 0.36, 0.42, -0.06)
		var c := Vector3(side * 0.40, 0.60, -0.20)
		head.segment(a, b, 0.085, 0.060, Color("#d8c4a0"), 6)
		head.segment(b, c, 0.060, 0.012, Color("#efe3c9"), 5)
	_part(parts, &"head", Vector3(0, 1.52, 0.01), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		arm.segment(Vector3.ZERO, Vector3(side * 0.11, -0.34, 0.08), 0.120, 0.096, black, 7)
		# Clawed gauntlet: three short claws past the knuckles.
		arm.oval(Vector3(side * 0.11, -0.38, 0.09), Vector3(0.15, 0.16, 0.15), crimson)
		for i in 3:
			var x := side * (0.06 + i * 0.05)
			arm.segment(Vector3(x, -0.42, 0.13), Vector3(x + side * 0.03, -0.56, 0.24), 0.026, 0.004, Color("#dcd0b6"), 4)
		_part(parts, _side("arm", side), Vector3(side * 0.31, 1.26, 0.01), arm)

		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(0, -0.31, 0.02), 0.118, 0.100, black, 7)
		leg.segment(Vector3(0, -0.31, 0.02), Vector3(0, -0.56, 0.01), 0.100, 0.090, crimson, 7)
		leg.oval(Vector3(0, -0.60, 0.08), Vector3(0.22, 0.18, 0.35), black)
		_part(parts, _side("leg", side), Vector3(side * 0.17, 0.28, 0), leg)

	# The rune stone: a slow-floating ember shard above the right hand.
	var rune := LowPolyMesh.new()
	rune.box(Vector3.ZERO, Vector3(0.14, 0.22, 0.10), ember, Vector3(0, 0, PI / 4.0))
	rune.box(Vector3.ZERO, Vector3(0.20, 0.08, 0.13), Color("#f0a05a"), Vector3(0, 0, PI / 4.0))
	_part(parts, &"rune", Vector3(0.46, 1.60, 0.16), rune)
	return parts

## A traveling flautist in a teal doublet, plum cap, and gold piping.
static func bard() -> Dictionary:
	var parts := {}
	var teal := Color("#338c85")
	var plum := Color("#753e69")
	var pale := Color("#b9eee0")
	var leather := Color("#563b31")
	var body := LowPolyMesh.new()
	body.taper(Vector3(0, 0.93, 0), 0.25, 0.34, 0.47, teal, 9)
	body.taper(Vector3(0, 0.63, 0), 0.36, 0.25, 0.38, plum, 10)
	body.taper(Vector3(0, 0.39, 0), 0.36, 0.344, 0.055, GOLD, 10)
	body.taper(Vector3(0, 0.82, 0), 0.31, 0.30, 0.095, leather, 9)
	body.box(Vector3(0, 0.82, 0.29), Vector3(0.12, 0.092, 0.035), GOLD)
	body.taper(Vector3(0, 1.30, 0), 0.25, 0.16, 0.10, pale, 8)
	for side: float in [-1.0, 1.0]:
		body.segment(Vector3(side * 0.24, 1.30, 0.16), Vector3(side * 0.09, 0.94, 0.26), 0.029, 0.023, GOLD, 5)
		_double_face(body, Vector3(0, 1.32, -0.23), Vector3(side * 0.29, 1.31, -0.17),
				Vector3(side * 0.35, 0.60, -0.43), plum)
	_part(parts, &"body", Vector3.ZERO, body)

	var head := LowPolyMesh.new()
	head.oval(Vector3(0, 0.01, 0.0), Vector3(0.42, 0.48, 0.40), SKIN)
	head.oval(Vector3(0, 0.11, -0.065), Vector3(0.45, 0.36, 0.39), leather)
	head.box(Vector3(0, -0.04, 0.19), Vector3(0.09, 0.08, 0.085), SKIN)
	head.taper(Vector3(0, 0.19, 0), 0.35, 0.35, 0.048, plum, 12)
	head.taper(Vector3(-0.04, 0.25, 0), 0.26, 0.20, 0.19, plum, 9, Vector3(0.03, 0, -0.17))
	head.taper(Vector3(-0.02, 0.235, 0), 0.272, 0.255, 0.051, GOLD, 10)
	head.segment(Vector3(-0.21, 0.24, 0), Vector3(-0.50, 0.66, -0.05), 0.023, 0.006, GOLD, 5)
	_double_face(head, Vector3(-0.24, 0.26, 0), Vector3(-0.59, 0.52, -0.01), Vector3(-0.50, 0.68, -0.05), pale)
	_double_face(head, Vector3(-0.26, 0.31, -0.01), Vector3(-0.43, 0.56, -0.11), Vector3(-0.50, 0.68, -0.05), teal)
	_part(parts, &"head", Vector3(0, 1.57, 0), head)

	for side: float in [-1.0, 1.0]:
		var arm := LowPolyMesh.new()
		var elbow := Vector3(side * 0.14, -0.20, 0.17)
		var hand := Vector3(0.13 if side > 0.0 else 0.38, 0.14, 0.41)
		arm.segment(Vector3.ZERO, elbow, 0.13, 0.12, teal, 8)
		arm.segment(elbow, hand, 0.099, 0.075, plum, 8)
		arm.segment(hand.lerp(elbow, 0.22), hand, 0.093, 0.082, pale, 7)
		arm.oval(hand, Vector3(0.15, 0.14, 0.17), SKIN)
		if side > 0.0:
			arm.segment(Vector3(-0.37, 0.16, 0.38), Vector3(0.50, 0.16, 0.39), 0.043, 0.037, GOLD, 8)
			for hole in range(5):
				arm.oval(Vector3(-0.21 + 0.12 * hole, 0.20, 0.386), Vector3(0.036, 0.012, 0.033), INK)
			arm.segment(Vector3(0.47, 0.16, 0.39), Vector3(0.51, 0.16, 0.39), 0.051, 0.051, pale, 8)
		_part(parts, _side("arm", side), Vector3(side * 0.29, 1.30, 0.0), arm)

		var leg := LowPolyMesh.new()
		leg.segment(Vector3.ZERO, Vector3(0, -0.24, 0), 0.125, 0.095, INK, 7)
		leg.segment(Vector3(0, -0.17, 0), Vector3(0, -0.42, 0), 0.107, 0.092, leather, 7)
		leg.oval(Vector3(0, -0.40, 0.065), Vector3(0.23, 0.18, 0.32), leather)
		_part(parts, _side("leg", side), Vector3(side * 0.15, 0.50, 0), leg)
	return parts
