extends RefCounted
class_name GemField

## Experience on the ground. A gem states its own worth by colour, is pulled in
## from the edge of the pickup radius, and never expires - leaving one behind is
## a choice the player makes, not a timer they lose to.

const TIER_PLAIN := 1.0
const TIER_ELITE := 5.0
const TIER_MINIBOSS := 20.0

const COLOUR_PLAIN := Color(0.42, 0.88, 0.36)
const COLOUR_ELITE := Color(0.34, 0.66, 1.0)
const COLOUR_MINIBOSS := Color(0.72, 0.38, 0.92)

const CONTACT := 0.6
const PULL_SPEED := 9.0

## Every gem on the ground, in drop order: `{"position": Vector3, "value": float}`.
var gems: Array = []

static func tier_of(value: float) -> float:
	if value >= TIER_MINIBOSS:
		return TIER_MINIBOSS
	if value >= TIER_ELITE:
		return TIER_ELITE
	return TIER_PLAIN

static func colour_for(value: float) -> Color:
	match tier_of(value):
		TIER_MINIBOSS:
			return COLOUR_MINIBOSS
		TIER_ELITE:
			return COLOUR_ELITE
		_:
			return COLOUR_PLAIN

func drop(at: Vector3, value: float) -> void:
	if value <= 0.0:
		return
	gems.append({"position": Vector3(at.x, 0.0, at.z), "value": value})

## The wire form: one `[x, z, value]` triple per gem, in drop order.
func snapshot() -> Array:
	var rows: Array = []
	for gem in gems:
		var at: Vector3 = gem["position"]
		rows.append([at.x, at.z, float(gem["value"])])
	return rows

## A living hero's catch radius for this frame. The run computes it from
## that hero's own build before passing the party's collectors here.
class Collector:
	var position: Vector3
	var radius: float

	func _init(at: Vector3, reach: float) -> void:
		position = at
		radius = reach

## The single-hero path uses the same resolution as the party path.
func tick(delta: float, player_position: Vector3, radius: float, arena_span := 0.0) -> float:
	if radius <= 0.0:
		return 0.0
	return tick_collectors(delta, [Collector.new(player_position, radius)], arena_span)

## Each gem moves once toward the nearest hero within their pickup range.
## A tie keeps the first collector, and touching multiple heroes still banks once.
func tick_collectors(delta: float, collectors: Array[Collector], arena_span := 0.0) -> float:
	if gems.is_empty() or collectors.is_empty():
		return 0.0
	var gained := 0.0
	var kept: Array = []
	for gem in gems:
		var at: Vector3 = gem["position"]
		if arena_span > 0.0:
			at = Torus.near(at, collectors[0].position, arena_span)
			gem["position"] = at
		var nearest := INF
		var pull := Vector3.ZERO
		for collector in collectors:
			if collector.radius <= 0.0:
				continue
			var offset := collector.position - at
			offset.y = 0.0
			if arena_span > 0.0:
				offset = Torus.wrap_point(offset, arena_span)
			var squared := offset.length_squared()
			if squared < nearest and squared <= collector.radius * collector.radius:
				nearest = squared
				pull = offset
		if nearest <= CONTACT * CONTACT:
			gained += float(gem["value"])
			continue
		if is_finite(nearest):
			var distance := sqrt(nearest)
			var step := minf(PULL_SPEED * delta, distance - CONTACT * 0.5)
			var moved := at + pull * (step / distance)
			gem["position"] = Vector3(moved.x, 0.0, moved.z)
		kept.append(gem)
	gems = kept
	return gained
